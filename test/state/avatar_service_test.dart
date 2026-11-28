import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:feijian/core/discovery/peer_source.dart';
import 'package:feijian/core/models/peer.dart';
import 'package:feijian/core/transport/connection_manager.dart';
import 'package:feijian/data/database.dart';
import 'package:feijian/data/repository/peer_repository.dart';
import 'package:feijian/state/avatar_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/transport_harness.dart';

const String _a = 'device-a';
const String _b = 'device-b';
const String _token = '3f9a1c0d77b2e4a8';

/// A picture, as far as this layer is concerned: the signature is what `core/`
/// checks, and the dimension check is injected (it needs `dart:ui`).
final Uint8List _picture = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  1, 2, 3, 4, 5, 6, 7, 8,
]);

/// The peers this device has heard from, without a discovery service.
class _Discovery implements PeerSource {
  final List<Peer> _peers = <Peer>[];
  final StreamController<void> _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  @override
  List<Peer> get peers => List<Peer>.unmodifiable(_peers);

  @override
  bool addManual(Peer peer) {
    _peers.add(peer);
    _changes.add(null);
    return true;
  }

  @override
  bool isManual(String id) => false;

  @override
  bool setOnline(String id, {required bool isOnline}) => false;

  @override
  bool forget(String id) {
    _peers.removeWhere((Peer peer) => peer.id == id);
    _changes.add(null);
    return true;
  }

  void announce(Peer? peer) {
    _peers.clear();
    if (peer != null) {
      _peers.add(peer);
    }
    _changes.add(null);
  }

  Future<void> close() => _changes.close();
}

Peer _peerOf(String id, {String? token}) => Peer(
      id: id,
      name: id,
      deviceType: DeviceType.windows,
      icon: DeviceIcon.desktop,
      isOnline: true,
      avatarToken: token,
    );

Future<ConnectionManager> _managerFor(String id) async {
  final int port = await freePort();
  final ConnectionManager manager = ConnectionManager(
    selfHello: helloFor(id, port: port),
    port: port,
    tuning: testTuning,
    onLog: (String _) {},
  );
  await manager.start();
  addTearDown(manager.dispose);
  return manager;
}

void main() {
  late ConnectionManager a;
  late ConnectionManager b;
  late AppDatabase dbA;
  late _Discovery discoveryA;
  late _Discovery discoveryB;
  late AvatarService avatarA;
  late AvatarService avatarB;

  setUp(() async {
    a = await _managerFor(_a);
    b = await _managerFor(_b);
    dbA = AppDatabase.memory();
    addTearDown(dbA.close);
    // A peer only gets an avatar row after it has announced; the service's
    // update-by-id would otherwise have nothing to write to.
    await PeerRepository(dbA).recordAnnounce(
      _peerOf(_b),
      at: DateTime(2026, 11, 28, 12),
    );
    discoveryA = _Discovery();
    discoveryB = _Discovery();
    addTearDown(discoveryA.close);
    addTearDown(discoveryB.close);

    a.requireConnection(_b,
        address: InternetAddress.loopbackIPv4, port: b.boundPort!);
    await waitUntil(() => a.isConnected(_b) && b.isConnected(_a),
        describe: 'both managers to see each other');
  });

  tearDown(() async {
    await avatarA.dispose();
    await avatarB.dispose();
  });

  AvatarService avatarOn(
    ConnectionManager manager,
    _Discovery discovery, {
    SelfAvatar? self,
    bool renderable = true,
  }) {
    return AvatarService(
      manager: manager,
      discovery: discovery,
      peers: PeerRepository(dbA),
      selfAvatar: () => self,
      canRender: (Uint8List _) async => renderable,
      onLog: (String _) {},
    );
  }

  test('a peer with a token is asked for its picture, and it is stored',
      () async {
    avatarA = avatarOn(a, discoveryA);
    avatarB = avatarOn(
      b,
      discoveryB,
      self: SelfAvatar(token: _token, bytes: _picture),
    );

    final Future<Map<String, Uint8List>> arrival = avatarA.avatars
        .firstWhere((Map<String, Uint8List> m) => m.containsKey(_b));
    discoveryA.announce(_peerOf(_b, token: _token));

    final Map<String, Uint8List> avatars =
        await arrival.timeout(const Duration(seconds: 5));
    expect(avatars[_b], _picture,
        reason: 'the bytes travel one frame, on the control connection');

    final Map<String, Uint8List> stored =
        await PeerRepository(dbA).allAvatars();
    expect(stored[_b], _picture);
  });

  test('a picture the platform will not decode is never stored', () async {
    avatarA = avatarOn(a, discoveryA, renderable: false);
    avatarB = avatarOn(
      b,
      discoveryB,
      self: SelfAvatar(token: _token, bytes: _picture),
    );

    final Future<void> first = avatarA.avatars.first;
    discoveryA.announce(_peerOf(_b, token: _token));
    await first.timeout(const Duration(seconds: 5));

    // Give the exchange its moment, then check that nothing was written and no
    // second request went out for a token that already failed.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(await PeerRepository(dbA).allAvatars(), isEmpty);
  });

  test('a peer that announces no avatar has what was stored cleared', () async {
    await PeerRepository(dbA).recordAvatar(_b, _picture);
    avatarA = avatarOn(a, discoveryA);
    avatarB = avatarOn(b, discoveryB);

    // The service reads what a previous run stored before it starts deciding.
    final Map<String, Uint8List> loaded =
        await avatarA.avatars.first.timeout(const Duration(seconds: 5));
    expect(loaded[_b], _picture);

    final Future<Map<String, Uint8List>> cleared = avatarA.avatars
        .firstWhere((Map<String, Uint8List> m) => !m.containsKey(_b));
    discoveryA.announce(_peerOf(_b));

    await cleared.timeout(const Duration(seconds: 5));
    expect(await PeerRepository(dbA).allAvatars(), isEmpty);
  });
}
