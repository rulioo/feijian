import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/discovery/peer_source.dart';
import '../core/models/peer.dart';
import '../core/protocol/frame_codec.dart';
import '../core/protocol/payloads.dart';
import '../core/transport/connection_manager.dart';
import '../data/repository/peer_repository.dart';

/// This device's own picture, as the settings screen left it.
///
/// The token and the bytes are one value on purpose: they are only ever read
/// together, and a pair that could disagree is a picture served under a version
/// it is not.
class SelfAvatar {
  const SelfAvatar({required this.token, required this.bytes});

  final String token;
  final Uint8List bytes;
}

/// Moves avatars between devices and the database — design.md §4.3.
///
/// Three jobs, and nothing else knows about any of them:
///
///  * **Ask.** An announce carries a token, not a picture. When a peer's token
///    is one this run has not resolved, and there is a control connection to ask
///    on, send `avatar_get`.
///  * **Answer.** A peer that asks for the token this device is currently
///    announcing gets the bytes, one frame, rate-limited.
///  * **Guard.** Everything that arrives is bounded by size and signature in
///    `core/`, and by pixel dimensions here before it is stored. A picture is
///    stored only after it has been decided it can be decoded.
///
/// **It never dials.** An avatar is not worth opening a connection for, so a
/// peer this device has not connected to keeps its icon in the list. The fetch
/// happens the first time something else connects, which is also the first time
/// the picture is likely to be looked at.
///
/// **Tokens are remembered in memory, not in the database.** That is the
/// lightweight trade: after a restart every peer with an avatar is asked once
/// more. It costs one small frame per peer per launch and avoids a schema
/// migration for a column whose only job would be to save that frame.
class AvatarService {
  AvatarService({
    required ConnectionManager manager,
    required PeerSource discovery,
    required PeerRepository peers,
    required SelfAvatar? Function() selfAvatar,
    required Future<bool> Function(Uint8List bytes) canRender,
    void Function(String message)? onLog,
  })  : _manager = manager,
        _discovery = discovery,
        _peers = peers,
        _selfAvatar = selfAvatar,
        _canRender = canRender,
        _onLog = onLog {
    // What was stored by a previous run, read once. After this the cache is the
    // truth: this service is the only writer, so it knows every change as it
    // makes it and does not have to watch the table.
    unawaited(_load());
    _subscriptions.addAll(<StreamSubscription<Object?>>[
      _manager.avatarFrames.listen(
        (IncomingAvatarFrame incoming) => unawaited(_onFrame(incoming)),
      ),
      // The first moment a fetch becomes possible. Everything before this is
      // announced but unreachable, and asking would be a frame into a socket
      // that does not exist.
      _manager.peerConnected.listen(_onPeerConnected),
      // A token can change without anything else about the peer changing —
      // which is exactly what this table now reports as a visible change.
      _discovery.changes.listen((_) => _onPeersChanged()),
    ]);
  }

  final ConnectionManager _manager;
  final PeerSource _discovery;
  final PeerRepository _peers;
  final SelfAvatar? Function() _selfAvatar;
  final Future<bool> Function(Uint8List bytes) _canRender;
  final void Function(String message)? _onLog;

  final List<StreamSubscription<Object?>> _subscriptions = [];

  /// Every avatar this device holds, in memory.
  ///
  /// The widget tree reads [avatars] rather than a drift stream: the service
  /// is the only thing that writes this table, a picture is at most 50 KB, and
  /// a watched query would keep a store open for the life of the tree.
  final Map<String, Uint8List> _cache = <String, Uint8List>{};

  final StreamController<Map<String, Uint8List>> _avatars =
      StreamController<Map<String, Uint8List>>.broadcast();

  /// The stored pictures, re-emitted whenever one arrives or is removed.
  Stream<Map<String, Uint8List>> get avatars => _avatars.stream;

  /// The token this run has already resolved for a peer — fetched, answered
  /// empty, or cleared. Peers not in here have a picture to fetch.
  final Map<String, String> _tokenByPeer = <String, String>{};

  /// Peers with a request outstanding, and which token it asked for.
  final Map<String, _Fetch> _inFlight = <String, _Fetch>{};

  /// `peerId:token` values that failed, and when they become worth trying
  /// again. Per token rather than per peer so a peer that fixes its picture is
  /// not locked out by the previous one.
  final Map<String, DateTime> _blocked = <String, DateTime>{};

  final Map<String, DateTime> _lastAskedAt = <String, DateTime>{};
  final Map<String, DateTime> _lastServedAt = <String, DateTime>{};

  /// Peers whose missing avatar this run has already cleared, so a peer that
  /// never has one is not rewritten on every table change.
  final Set<String> _clearedMissing = <String>{};

  bool _disposed = false;

  /// No more than this many requests in flight at once. An avatar is a nicety;
  /// it does not get to crowd out the transfers the app exists for.
  static const int _maxInFlight = 3;

  /// Floor between two requests to the same peer. A peer that changes its token
  /// in a loop is answered by not chasing it.
  static const Duration _minGap = Duration(seconds: 5);

  static const Duration _timeout = Duration(seconds: 10);

  /// How long a token that failed is left alone.
  static const Duration _blockFor = Duration(minutes: 10);

  /// At most one answer per second per peer: a request is ~100 bytes and a
  /// picture is up to 256 KB, so answering freely would make this an amplifier.
  static const Duration _serveGap = Duration(seconds: 1);

  // --- Asking ---------------------------------------------------------------

  void _onPeersChanged() {
    for (final Peer peer in _discovery.peers) {
      _consider(peer);
    }
  }

  void _onPeerConnected(String peerId) {
    for (final Peer peer in _discovery.peers) {
      if (peer.id == peerId) {
        _consider(peer);
        return;
      }
    }
  }

  /// Whether [peer]'s picture is one to ask for, and asking for it now.
  void _consider(Peer peer) {
    final String? token = peer.avatarToken;
    if (token == null) {
      _clearStale(peer);
      return;
    }
    _clearedMissing.remove(peer.id);
    if (_tokenByPeer[peer.id] == token) {
      return;
    }
    if (_blocked.containsKey(_key(peer.id, token))) {
      return;
    }
    // An answer that never came is given up on here rather than by a timer:
    // a timer outlives a disposed widget tree in tests, and this service has
    // nothing it needs to do in the meantime.
    _expireInFlight(peer.id);
    if (_inFlight.containsKey(peer.id) || _inFlight.length >= _maxInFlight) {
      return;
    }
    final DateTime now = DateTime.now();
    final DateTime? last = _lastAskedAt[peer.id];
    if (last != null && now.difference(last) < _minGap) {
      return;
    }
    final bool sent = _manager.sendTransfer(
      peer.id,
      AvatarRequestPayload(token: token).toFrame(),
    );
    if (!sent) {
      // Nobody to ask yet. `peerConnected` is the event that changes that.
      return;
    }
    _lastAskedAt[peer.id] = now;
    _inFlight[peer.id] = _Fetch(token: token, askedAt: now);
  }

  /// Forgets a request that has been outstanding for too long, and stops
  /// asking for that token for a while.
  void _expireInFlight(String peerId) {
    final _Fetch? fetch = _inFlight[peerId];
    if (fetch == null) {
      return;
    }
    if (DateTime.now().difference(fetch.askedAt) < _timeout) {
      return;
    }
    _inFlight.remove(peerId);
    _block(peerId, fetch.token);
    _log('$peerId: no answer for avatar ${fetch.token}');
  }

  Future<void> _load() async {
    try {
      final Map<String, Uint8List> stored = await _peers.allAvatars();
      if (_disposed) {
        return;
      }
      _cache
        ..clear()
        ..addAll(stored);
      _emit();
    } on Object catch (error) {
      _log('could not read the avatars on file: $error');
    }
  }

  void _emit() {
    if (!_avatars.isClosed) {
      _avatars.add(Map<String, Uint8List>.unmodifiable(_cache));
    }
  }

  /// A peer that announces no avatar has none — including one that used to.
  ///
  /// Skipped for hand-entered peers: they never announce, so "no token" says
  /// nothing about whether they have a picture, and clearing on that basis
  /// would erase a real one every time the app starts.
  void _clearStale(Peer peer) {
    if (_discovery.isManual(peer.id)) {
      return;
    }
    if (!_clearedMissing.add(peer.id)) {
      return;
    }
    // First sighting this run, or a picture that has just been removed: either
    // way whatever blob is on file is from before, and a stale picture is the
    // one outcome that looks like a bug when it is not.
    _tokenByPeer.remove(peer.id);
    _cache.remove(peer.id);
    _emit();
    unawaited(_peers.recordAvatar(peer.id, null).catchError((Object error) {
      _log('${peer.id}: could not clear the old avatar: $error');
      return 0;
    }));
  }

  // --- Answering and receiving ---------------------------------------------

  Future<void> _onFrame(IncomingAvatarFrame incoming) async {
    if (incoming.frame.type == FrameType.avatarGet) {
      _serve(incoming);
      return;
    }
    final PayloadDecode<AvatarDataPayload> decoded =
        AvatarDataPayload.from(incoming.frame);
    if (!decoded.isSuccess) {
      _log('bad avatar_data from ${incoming.peerId}: ${decoded.reason}');
      _abandon(incoming.peerId);
      return;
    }
    final AvatarDataPayload data = decoded.value!;
    final _Fetch? fetch = _inFlight[incoming.peerId];
    if (fetch == null || fetch.token != data.token) {
      // Not an answer to anything this service asked. Ignored rather than
      // stored: accepting it would let any peer write a picture under a token
      // it never announced.
      _log('${incoming.peerId}: unsolicited avatar_data for ${data.token}');
      return;
    }
    _inFlight.remove(incoming.peerId);

    if (!data.isPresent) {
      // "I do not have that version." Recorded so this run stops asking.
      await _store(incoming.peerId, data.token, null);
      return;
    }
    if (!await _canRender(data.bytes)) {
      _block(incoming.peerId, data.token);
      _log('${incoming.peerId}: avatar ${data.bytes.length} bytes is not '
          'renderable; not stored');
      return;
    }
    await _store(incoming.peerId, data.token, data.bytes);
  }

  void _serve(IncomingAvatarFrame incoming) {
    final PayloadDecode<AvatarRequestPayload> decoded =
        AvatarRequestPayload.from(incoming.frame);
    if (!decoded.isSuccess) {
      _log('bad avatar_get from ${incoming.peerId}: ${decoded.reason}');
      return;
    }
    final DateTime now = DateTime.now();
    final DateTime? last = _lastServedAt[incoming.peerId];
    if (last != null && now.difference(last) < _serveGap) {
      return;
    }
    _lastServedAt[incoming.peerId] = now;

    final SelfAvatar? self = _selfAvatar();
    final String requested = decoded.value!.token;
    if (self == null || self.token != requested) {
      // Either there is nothing to send, or what this device announces is no
      // longer that version. An empty answer says so without a second frame
      // type; the requester will ask again when the announce changes.
      _manager.sendTransfer(
        incoming.peerId,
        AvatarDataPayload(token: requested, bytes: Uint8List(0)).toFrame(),
      );
      return;
    }
    _manager.sendTransfer(
      incoming.peerId,
      AvatarDataPayload(token: self.token, bytes: self.bytes).toFrame(),
    );
  }

  Future<void> _store(String peerId, String token, Uint8List? bytes) async {
    try {
      final int written = await _peers.recordAvatar(peerId, bytes);
      if (bytes == null) {
        _cache.remove(peerId);
      } else {
        _cache[peerId] = bytes;
      }
      _emit();
      if (written == 0 && bytes != null) {
        // The peer row is written by the announce that prompted this fetch, and
        // it may not be there yet. The picture is shown from the cache but not
        // recorded as resolved, so a later event stores it properly.
        _log('$peerId: no peer row yet; the avatar is in memory only');
        return;
      }
      _tokenByPeer[peerId] = token;
      _log(bytes == null
          ? '$peerId: no avatar for $token'
          : '$peerId: avatar $token stored (${bytes.length} bytes)');
    } on Object catch (error) {
      _block(peerId, token);
      _log('$peerId: could not store the avatar: $error');
    }
  }

  // --- Housekeeping ---------------------------------------------------------

  void _abandon(String peerId) {
    final _Fetch? fetch = _inFlight.remove(peerId);
    if (fetch != null) {
      _block(peerId, fetch.token);
    }
  }

  void _block(String peerId, String token) {
    _blocked[_key(peerId, token)] = DateTime.now().add(_blockFor);
  }

  static String _key(String peerId, String token) => '$peerId:$token';

  void _log(String message) => _onLog?.call(message);

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _inFlight.clear();
    await _avatars.close();
    for (final StreamSubscription<Object?> subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
  }
}

class _Fetch {
  _Fetch({required this.token, required this.askedAt});

  final String token;
  final DateTime askedAt;
}
