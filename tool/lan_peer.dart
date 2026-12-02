// A headless Feijian peer. Not part of the app; run it by hand:
//
//   dart run tool/lan_peer.dart --name Study-PC
//   dart compile exe tool/lan_peer.dart -o dist/feijian_peer.exe && dist/feijian_peer.exe
//
// Why it exists: `flutter build windows` needs the MSVC toolchain, and this is
// the only Windows binary this project can produce without one. It is not the
// app — no window, no history, no database. What it *is* is a second real
// device on the LAN: it announces, it is discovered, it accepts a control
// connection, and it sends and acknowledges messages over the same `core/` code
// the app uses. That is enough to test M1 and M2 end to end between a phone
// running the app and a PC, which is otherwise blocked on a multi-gigabyte
// download.
//
// It is not a substitute for that download or for two real devices: nothing
// here exercises the UI, and running it beside the app on one host tests one
// network stack twice. `discovery_probe.dart` says the same thing at more
// length about what a same-host probe can and cannot prove.
//
// It also *receives*: every file and folder a peer offers is accepted without
// asking, and lands under `./<port>/` — one directory per listening port, so
// two peers on one host never write into each other's files. A folder is
// rebuilt with its structure (empty directories included) under that inbox.
// That is what makes it useful as the other end of a transfer test: the app
// sends a picture or a folder, and the file is on this machine's disk to
// compare hashes against.
//
// Commands, typed at the prompt:
//
//   list            peers, newest state, numbered
//   send <who> <text>   <who> is that number, or an id prefix, or part of a name
//   connect <who>   dial now instead of waiting for the next announce
//   help
//   quit
//
// Options:
//
//   --name <name>   device name shown to others (default: this host's name)
//   --port <port>   TCP listen port (default: 24250, same as the app)
//   --discovery-port <port>   UDP port to announce on (default: 24250)
//   --id <uuid>     stable device id, so a phone recognises it across runs
//   --inbox <dir>   where received files go (default: ./<port> next to this
//                   process's working directory)
//
// `--port` and `--discovery-port` are separate because they answer different
// questions. Two peers on one host need different TCP ports so both can listen,
// but the same UDP port so they can hear each other — which is how this tool is
// tested without a second machine.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:feijian/core/constants.dart';
import 'package:feijian/core/discovery/discovery_service.dart';
import 'package:feijian/core/models/manifest_entry.dart';
import 'package:feijian/core/models/peer.dart';
import 'package:feijian/core/protocol/frame_codec.dart';
import 'package:feijian/core/protocol/payloads.dart';
import 'package:feijian/core/transfer/folder_layout.dart';
import 'package:feijian/core/transfer/safe_name.dart';
import 'package:feijian/core/transfer/transfer_receiver.dart';
import 'package:feijian/core/transport/connection_manager.dart';
import 'package:feijian/core/transport/control_connection.dart';
import 'package:feijian/core/utils/id.dart';
import 'package:feijian/core/utils/message_dedupe.dart';

Future<void> main(List<String> args) async {
  final String name =
      _option(args, '--name') ?? '${Platform.localHostname} (peer)';
  final int port =
      int.tryParse(_option(args, '--port') ?? '') ?? kDiscoveryPort;
  final int discoveryPort =
      int.tryParse(_option(args, '--discovery-port') ?? '') ?? kDiscoveryPort;
  final String deviceId = _option(args, '--id') ?? newId();

  final HelloPayload hello = HelloPayload(
    role: ConnectionRole.control,
    deviceId: deviceId,
    name: name,
    // Claimed as a desktop and not `unknown`, so the phone renders the icon it
    // would render for the real app rather than the fallback.
    deviceType: DeviceType.windows,
    icon: DeviceIcon.desktop,
    // A concrete port rather than 0: this goes into every `hello` and is what
    // the peer dials back on, and it cannot be discovered from the socket after
    // the payload has already been built.
    port: port,
    version: kProtocolVersion,
  );

  final ConnectionManager manager = ConnectionManager(
    selfHello: hello,
    port: port,
    onLog: (String message) => _log('conn', message),
  );
  final DiscoveryService discovery = DiscoveryService(
    discoveryPort: discoveryPort,
    onLog: (String message) => _log('disc', message),
  );

  // One inbox per listening port, so two copies on this host do not mix their
  // files — and so what arrived where is obvious from the directory name.
  final Directory inbox = Directory(
    _option(args, '--inbox') ??
        '${Directory.current.path}${Platform.pathSeparator}$port',
  );
  await inbox.create(recursive: true);

  // Subscribed before the manager starts listening: a data connection that
  // arrives with no listener is refused by the pool, and the transfer that
  // opened it is then lost. Registration is cheap; the alternative is a race
  // against the first peer.
  final _Receiver receiver = _Receiver(
    manager: manager,
    discovery: discovery,
    inbox: inbox,
  );
  manager.transferFrames.listen(receiver.onControlFrame);
  manager.dataConnections.listen(receiver.onDataConnection);

  // The manager first: its bound port is what the announce has to carry, and a
  // peer that announces a port it is not listening on is discovered and then
  // unreachable, which is a worse failure than not being discovered at all.
  try {
    await manager.start();
  } on SocketException catch (error) {
    stderr.writeln(
      'Cannot listen on TCP $port: ${error.osError?.message ?? error.message}\n'
      'Another copy of Feijian is probably running. Start this one with '
      '--port <other> — but note that a peer on a different port is still '
      'discovered, since the announce carries it.',
    );
    exitCode = 1;
    return;
  }

  discovery.updateSelf(
    Peer(
      id: deviceId,
      name: name,
      deviceType: DeviceType.windows,
      icon: DeviceIcon.desktop,
      os: 'Windows (headless peer)',
      lastPort: port,
      isOnline: true,
    ),
  );
  await discovery.start();

  // --- Wire ---------------------------------------------------------------
  final MessageDedupe dedupe = MessageDedupe();

  manager.peerConnected.listen((String peerId) {
    _say('connected to ${_describe(peerId, discovery)}');
  });
  manager.peerLost.listen((PeerConnectionLost lost) {
    // The enum name, not a `wire` value: this reason never goes on the wire, it
    // is only ever the local side's own diagnosis.
    _say('lost ${_describe(lost.peerId, discovery)} (${lost.reason.name})');
  });
  manager.delivered.listen((MessageDelivered d) {
    _say('delivered ${d.msgId.substring(0, 8)} to ${_describe(d.peerId, discovery)}');
  });
  manager.deliveryFailed.listen((MessageDeliveryFailed f) {
    _say(
      'gave up on ${f.msgId.substring(0, 8)} to '
      '${_describe(f.peerId, discovery)} after ${f.attempts} attempts',
    );
  });

  manager.incoming.listen((IncomingMessage incoming) {
    final String from = _describe(incoming.peerId, discovery);
    final bool isNew = dedupe.isNew(incoming.payload.msgId);
    // The app writes the message here, and only acks once the write is durable
    // (§4.5: an ack means "I have this and it will survive a crash"). This tool
    // has nothing to lose, so it acks at once — but it still acks a duplicate,
    // because the sender is retrying precisely because it never saw the first
    // ack, and staying quiet would leave it retrying a message that arrived.
    final bool acked = manager.sendAck(incoming.peerId, incoming.payload.msgId);
    if (!acked) {
      _say('could not ack ${incoming.payload.msgId.substring(0, 8)}');
      return;
    }
    if (isNew) {
      _say('<$from> ${incoming.payload.text}');
    } else {
      _say('(duplicate from $from, acked again)');
    }
  });

  // Auto-connect, exactly as the app does: a device that is announcing is a
  // device worth holding a control connection to, and messages to a peer with
  // no connection are refused rather than queued for it.
  discovery.changes.listen((void _) {
    for (final Peer peer in discovery.table.peers) {
      if (!peer.isOnline || peer.lastIp == null) {
        continue;
      }
      manager.requireConnection(
        peer.id,
        address: InternetAddress.tryParse(peer.lastIp!)!,
        port: peer.lastPort,
      );
    }
  });

  stdout.writeln(
    '\n'
    'Feijian headless peer\n'
    '  name  $name\n'
    '  id    $deviceId\n'
    '  tcp   $port\n'
    '  udp   $discoveryPort  (multicast $kMulticastGroup)\n'
    '  inbox ${inbox.absolute.path}  (files and folders are accepted here)\n'
    '  type "help" for commands, "quit" to stop\n',
  );
  _printPeers(discovery);

  // Ctrl+C ends it the same way `quit` does, so a stopped peer sends its `bye`
  // rather than leaving the other side waiting out the idle timeout.
  final StreamSubscription<ProcessSignal>? interrupt = _watchInterrupt();

  await _repl(manager, discovery);
  await interrupt?.cancel();
  await discovery.dispose();
  await manager.dispose();
}

/// The prompt loop. Ends on `quit` or on end of input, which is what a piped
/// stdin does: `echo "list" | feijian_peer.exe` runs one command and stops.
Future<void> _repl(ConnectionManager manager, DiscoveryService discovery) async {
  await for (final String line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final String trimmed = line.trim();
    if (trimmed.isEmpty) {
      continue;
    }
    final List<String> parts = trimmed.split(RegExp(r'\s+'));
    final String command = parts.first.toLowerCase();

    switch (command) {
      case 'list':
      case 'l':
      case 'ls':
        _printPeers(discovery);
      case 'send':
      case 's':
        if (parts.length < 3) {
          stdout.writeln('usage: send <who> <text>');
          break;
        }
        final Peer? target = _resolve(parts[1], discovery);
        if (target == null) {
          break;
        }
        await _send(manager, target, parts.skip(2).join(' '));
      case 'rescan':
      case 'r':
        // What the app's refresh button does, and the reason to have it here:
        // this is the only way to drive the socket-rebuilding path from the PC
        // side, where a packet capture can see whether anything left the
        // machine. It returns at once — the rebuild and the announce burst
        // happen behind it — so the peers appear in a later print, not this one.
        discovery.rescan();
        stdout.writeln('rebuilding the sockets and re-announcing…');
      case 'connect':
      case 'c':
        if (parts.length < 2) {
          stdout.writeln('usage: connect <who>');
          break;
        }
        final Peer? target = _resolve(parts[1], discovery);
        if (target == null || target.lastIp == null) {
          break;
        }
        manager.requireConnection(
          target.id,
          address: InternetAddress.tryParse(target.lastIp!)!,
          port: target.lastPort,
        );
        stdout.writeln('dialling ${target.name} at ${target.lastIp}…');
      case 'help':
      case 'h':
      case '?':
        stdout.writeln(
          '  list                 peers, numbered\n'
          '  rescan               rebuild the sockets and re-announce\n'
          '  send <who> <text>    <who> is a number, an id prefix, or a name\n'
          '  connect <who>        dial now\n'
          '  help / quit',
        );
      case 'quit':
      case 'q':
      case 'exit':
        return;
      default:
        stdout.writeln('unknown command "$command" — try "help"');
    }
  }
}

/// Stores nothing and so owes nothing: the row is written before the send in
/// the app, and here the "row" is this line of output.
Future<void> _send(
  ConnectionManager manager,
  Peer target,
  String text,
) async {
  final String body = text.trim();
  if (body.isEmpty) {
    stdout.writeln('nothing to send');
    return;
  }
  final String msgId = newId();
  final bool sent = manager.sendMessage(
    target.id,
    MessagePayload(msgId: msgId, ts: DateTime.now(), text: body),
  );
  if (sent) {
    stdout.writeln('-> ${target.name}: $body');
    return;
  }
  // Refused rather than queued: this tool has no database, so a message it
  // cannot send now would be silently lost. Saying so is the honest version.
  stdout.writeln(
    'no connection to ${target.name} — run "connect ${target.name}" and '
    'wait for it to come up',
  );
}

/// Accepts every file and folder a peer offers, with no user in the loop.
///
/// The app's receive side is a database, a UI and a decision; this is the same
/// wire protocol with the decision removed. It mirrors the app's rules where
/// they protect the disk and drops the ones that only exist to ask a person:
///
/// * a folder's directories are created **before** the `file_accept` goes out,
///   because accepting is a promise to be able to write;
/// * every `relPath` is resolved through [FolderLayout], which treats the
///   peer's string as hostile;
/// * a folder's files share one `xferId`, so the file in flight is named by the
///   `relPath` on its frames, and its receipt carries that `relPath` back;
/// * a zero-byte file has no chunks, so its sender's `file_done` is the only
///   frame that names it.
///
/// What it does not do: resume, retry, publish to a gallery, or keep a history.
/// Nothing here outlives the process either, so a transfer interrupted by
/// `quit` is simply gone — its `.part` remains and the inbox shows it.
class _Receiver {
  _Receiver({
    required ConnectionManager manager,
    required DiscoveryService discovery,
    required Directory inbox,
  })  : _manager = manager,
        _discovery = discovery,
        _inbox = inbox;

  final ConnectionManager _manager;
  final DiscoveryService _discovery;
  final Directory _inbox;

  /// Transfers being received, by the sender's `xferId`.
  final Map<String, _Incoming> _live = <String, _Incoming>{};

  void onControlFrame(IncomingTransferFrame incoming) {
    unawaited(_onControlFrame(incoming));
  }

  Future<void> _onControlFrame(IncomingTransferFrame incoming) async {
    switch (incoming.frame.type) {
      case FrameType.fileOffer:
        await _onOffer(incoming);
      case FrameType.fileDone:
        await _onSenderDone(incoming);
      case FrameType.fileCancel:
        await _onSenderCancel(incoming);
      case FrameType.xferDone:
        // The sender stating that the task is over. Both ends count their own
        // files; this says nothing either end needed to hear.
        return;
      default:
        _log('recv', 'unhandled "${incoming.frame.type}"');
    }
  }

  Future<void> _onOffer(IncomingTransferFrame incoming) async {
    final PayloadDecode<FileOfferPayload> decoded =
        FileOfferPayload.from(incoming.frame);
    if (!decoded.isSuccess) {
      _log('recv', 'bad file_offer: ${decoded.reason}');
      return;
    }
    final FileOfferPayload offer = decoded.value!;
    if (_live.containsKey(offer.xferId)) {
      _log('recv', '${offer.xferId}: already receiving this offer');
      return;
    }

    final _Incoming entry;
    try {
      entry = await _prepare(incoming.peerId, offer);
    } on Object catch (error) {
      // Refused rather than half-received: the peer is still waiting for an
      // answer, and a folder that lands missing what cannot be created is
      // worse than one that did not land at all.
      _log('recv', '${offer.xferId}: cannot receive "${offer.name}": $error');
      _manager.sendTransfer(
        incoming.peerId,
        FileRejectPayload(
          xferId: offer.xferId,
          reason: RejectReason.notFound,
        ).toFrame(),
      );
      return;
    }

    _live[offer.xferId] = entry;
    final String what = offer.isDir
        ? 'folder "${offer.name}" (${entry.sizes.length} file(s))'
        : 'file "${offer.name}"';
    _say('receiving $what from '
        '${_describe(incoming.peerId, _discovery)} -> ${entry.root.path}');

    final bool sent = _manager.sendTransfer(
      incoming.peerId,
      FileAcceptPayload(xferId: offer.xferId).toFrame(),
    );
    if (!sent) {
      _log('recv', '${offer.xferId}: accepted, but the peer is gone');
      await _drop(entry, tellPeer: false);
      return;
    }

    // A folder of empty directories carries nothing else: the directories are
    // already on disk, and no data connection is coming.
    if (offer.isDir && entry.sizes.isEmpty) {
      await _finishFolder(entry);
    }
  }

  /// Makes a place for the offer, or throws.
  ///
  /// Everything that can fail locally happens here, before the acceptance goes
  /// out — the promise [FileAcceptPayload] makes is "I can write this", and the
  /// moment to discover otherwise is now.
  Future<_Incoming> _prepare(String peerId, FileOfferPayload offer) async {
    if (!offer.isDir) {
      final TransferReceiver receiver = await TransferReceiver.begin(
        directory: _inbox,
        xferId: offer.xferId,
        rawName: offer.name,
        totalSize: offer.totalSize,
      );
      final _Incoming entry = _Incoming(
        peerId: peerId,
        offer: offer,
        root: _inbox,
        sizes: <String, int>{},
      );
      entry.receiver = receiver;
      return entry;
    }

    // The folder merges into an existing directory of the same name, exactly
    // as the app does: a second `holiday` lands beside the first one's files,
    // never on top of them, because each file resolves to a free name of its
    // own when it is written.
    final Directory root = Directory(
      '${_inbox.path}${Platform.pathSeparator}${SafeName.fileName(offer.name)}',
    );
    root.createSync(recursive: true);

    final Map<String, int> sizes = <String, int>{};
    for (final ManifestEntry item in offer.files) {
      if (item.isDir) {
        if (FolderLayout.createDirectory(root, item.relPath) == null) {
          throw FileSystemException(
            'unusable directory in the manifest',
            item.relPath,
          );
        }
        continue;
      }
      if (FolderLayout.fileTarget(root, item.relPath) == null) {
        throw FileSystemException('unusable path in the manifest', item.relPath);
      }
      sizes[item.relPath] = item.size;
    }
    return _Incoming(
      peerId: peerId,
      offer: offer,
      root: root,
      sizes: sizes,
    );
  }

  /// The sender's `file_done`: a receipt request, and the only frame that ever
  /// names a file of zero bytes.
  Future<void> _onSenderDone(IncomingTransferFrame incoming) async {
    final PayloadDecode<TransferRefPayload> decoded =
        TransferRefPayload.from(incoming.frame);
    if (!decoded.isSuccess) {
      _log('recv', 'bad file_done: ${decoded.reason}');
      return;
    }
    final TransferRefPayload ref = decoded.value!;
    final _Incoming? entry = _live[ref.xferId];
    if (entry == null || entry.done) {
      return;
    }

    if (!entry.offer.isDir) {
      await _maybeFinish(entry);
      return;
    }

    if (entry.receiver != null) {
      if (ref.relPath != entry.relPath) {
        // A notice for a sibling while another file is in flight. The id
        // alone cannot tell them apart, which is why `relPath` is on it.
        _log('recv', '${ref.xferId}: file_done for '
            '"${ref.relPath ?? 'another file'}" while '
            '"${entry.relPath ?? 'none'}" is in flight');
        return;
      }
      await _maybeFinish(entry);
      return;
    }

    final String? relPath = ref.relPath;
    if (relPath == null || !entry.sizes.containsKey(relPath)) {
      // Nothing left to do: either its last chunk landed it, or it was written
      // off. The sender's word arrives after the fact in both cases.
      return;
    }
    if (await _fileFor(entry, relPath) == null) {
      return;
    }
    await _maybeFinish(entry);
  }

  /// A `file_cancel` from the sender — one file given up on, or the task.
  Future<void> _onSenderCancel(IncomingTransferFrame incoming) async {
    final PayloadDecode<TransferRefPayload> decoded =
        TransferRefPayload.from(incoming.frame);
    if (!decoded.isSuccess) {
      _log('recv', 'bad file_cancel: ${decoded.reason}');
      return;
    }
    final TransferRefPayload ref = decoded.value!;
    final _Incoming? entry = _live[ref.xferId];
    if (entry == null || entry.done) {
      return;
    }

    final String? relPath = ref.relPath;
    if (entry.offer.isDir && relPath != null) {
      if (!entry.sizes.containsKey(relPath)) {
        return;
      }
      if (entry.relPath == relPath) {
        await _abandonActive(entry);
      }
      entry.sizes.remove(relPath);
      entry.anyFailed = true;
      _log('recv', '${ref.xferId}: $relPath was given up on');
      if (entry.sizes.isEmpty) {
        await _finishFolder(entry);
      }
      return;
    }

    // The whole task is over at the sender's end.
    _log('recv', '${ref.xferId}: the sender cancelled');
    await _drop(entry, tellPeer: false);
  }

  /// Claims a `role: data` socket for the transfer that asked for it.
  void onDataConnection(DataConnection data) {
    final _Incoming? entry = _live[data.xferId];
    if (entry == null || entry.done || entry.data != null) {
      _log('recv', '${data.xferId}: refusing an unclaimed data connection');
      unawaited(data.connection.close());
      return;
    }
    entry.data = data.connection;
    // Frames on one socket are in order, and the receiver depends on it: a
    // chunk that lands is the one that started where the file had got to. The
    // chain keeps one handler running at a time even though `accept` awaits
    // the disk.
    data.connection.frames.listen((Frame frame) {
      entry.queue = entry.queue.then((_) async {
        try {
          await _onDataFrame(entry, frame);
        } on Object catch (error, stack) {
          _log('recv', '${entry.offer.xferId}: $error\n$stack');
          await _drop(entry, tellPeer: true);
        }
      });
    });
    data.connection.closed.listen((_) {
      unawaited(_onDataClosed(entry));
    });
  }

  Future<void> _onDataFrame(_Incoming entry, Frame frame) async {
    if (entry.done) {
      return;
    }
    if (frame.type != FrameType.fileData) {
      _log('recv', '${entry.offer.xferId}: "${frame.type}" on a data connection');
      await _drop(entry, tellPeer: true);
      return;
    }

    TransferReceiver? receiver = entry.receiver;
    if (receiver == null) {
      if (!entry.offer.isDir) {
        _log('recv', '${entry.offer.xferId}: a chunk arrived before the '
            'file was accepted');
        return;
      }
      // A folder's receiver is built from the first frame of each file: the
      // `relPath` on it is the only thing that says which file this socket
      // carries.
      receiver = await _fileFor(entry, frame.header['relPath'] as String?);
      if (receiver == null) {
        return;
      }
    }

    try {
      await receiver.accept(frame);
    } on FileReceiveException catch (error) {
      _log('recv', '${entry.offer.xferId}: ${error.message}');
      await _drop(entry, tellPeer: true);
      return;
    }
    await _maybeFinish(entry);
  }

  Future<void> _onDataClosed(_Incoming entry) async {
    if (entry.done || entry.receiver == null) {
      // Between files: the socket that just closed belongs to the one that
      // landed. A folder with nothing in flight is simply waiting for the
      // next one's connection.
      return;
    }
    _log('recv', '${entry.offer.xferId}: the data connection ended at '
        '${entry.receiver!.received} of ${entry.receiver!.totalSize}');
    await _drop(entry, tellPeer: true);
  }

  /// Starts writing one file of a folder, named by its first frame.
  ///
  /// Two frames can be first — a `file_data` on the data connection, or the
  /// sender's `file_done` for a file of no bytes on the control connection —
  /// and they race. Building one receiver takes several awaits, so a second
  /// caller waits for the first instead of creating a second `.part` over the
  /// same name.
  Future<TransferReceiver?> _fileFor(_Incoming entry, String? relPath) async {
    final Completer<TransferReceiver?>? pending = entry.starting;
    if (pending != null) {
      return pending.future;
    }
    final Completer<TransferReceiver?> claim = Completer<TransferReceiver?>();
    entry.starting = claim;
    TransferReceiver? receiver;
    try {
      receiver = await _beginFile(entry, relPath);
    } finally {
      entry.starting = null;
      claim.complete(receiver);
    }
    return receiver;
  }

  Future<TransferReceiver?> _beginFile(_Incoming entry, String? relPath) async {
    if (relPath == null || !entry.sizes.containsKey(relPath)) {
      _log('recv', '${entry.offer.xferId}: '
          '"${relPath ?? 'no name'}" is not a file of this folder');
      await _drop(entry, tellPeer: true);
      return null;
    }
    final FolderTarget? target = FolderLayout.fileTarget(entry.root, relPath);
    if (target == null) {
      _log('recv', '${entry.offer.xferId}: '
          '$relPath names nowhere writable any more');
      await _drop(entry, tellPeer: true);
      return null;
    }

    final TransferReceiver receiver;
    try {
      receiver = await TransferReceiver.begin(
        directory: target.directory,
        xferId: entry.offer.xferId,
        rawName: target.name,
        totalSize: entry.sizes[relPath]!,
        // The wire value: the receiver refuses a chunk whose `relPath` is not
        // this one, and the sender writes the name it offered on every chunk.
        relPath: relPath,
      );
    } on Object catch (error) {
      _log('recv', '${entry.offer.xferId}: cannot write $relPath: $error');
      await _drop(entry, tellPeer: true);
      return null;
    }
    entry.receiver = receiver;
    entry.relPath = relPath;
    return receiver;
  }

  /// Installs a file once its byte count says every byte is here.
  ///
  /// The byte count, not the sender's `file_done`: the chunk that completes the
  /// file usually arrives before the notice, they travel on different sockets,
  /// and a zero-byte file has no chunk at all.
  Future<void> _maybeFinish(_Incoming entry) async {
    final TransferReceiver? receiver = entry.receiver;
    if (receiver == null || entry.done || entry.finishing) {
      return;
    }
    if (receiver.received != receiver.totalSize) {
      return;
    }
    entry.finishing = true;

    final String path;
    try {
      path = await receiver.complete();
    } on Object catch (error) {
      _log('recv', '${entry.offer.xferId}: could not finish '
          '${entry.relPath ?? entry.offer.name}: $error');
      entry.finishing = false;
      await _drop(entry, tellPeer: true);
      return;
    }

    if (!entry.offer.isDir) {
      _manager.sendTransfer(
        entry.peerId,
        TransferRefPayload(xferId: entry.offer.xferId)
            .toFrame(FrameType.fileDone),
      );
      entry.done = true;
      _live.remove(entry.offer.xferId);
      entry.receiver = null;
      _say('received "${entry.offer.name}" -> $path');
      await _closeData(entry);
      return;
    }

    final String relPath = entry.relPath!;
    _manager.sendTransfer(
      entry.peerId,
      TransferRefPayload(xferId: entry.offer.xferId, relPath: relPath)
          .toFrame(FrameType.fileDone),
    );
    _say('received $relPath -> $path');
    entry.sizes.remove(relPath);
    entry.receiver = null;
    entry.relPath = null;
    entry.finishing = false;
    // The sender opens the next file's socket the moment the receipt reaches
    // it, so this one has to be out of the way first.
    await _closeData(entry);

    if (entry.sizes.isEmpty) {
      await _finishFolder(entry);
    }
  }

  /// Ends a folder whose every file has an outcome, landed or written off.
  Future<void> _finishFolder(_Incoming entry) async {
    if (entry.done) {
      return;
    }
    entry.done = true;
    _live.remove(entry.offer.xferId);
    _manager.sendTransfer(
      entry.peerId,
      TransferRefPayload(xferId: entry.offer.xferId)
          .toFrame(FrameType.xferDone),
    );
    final String name = entry.offer.name;
    if (entry.anyFailed) {
      _say('folder "$name" finished with some files missing -> ${entry.root.path}');
    } else {
      _say('received folder "$name" -> ${entry.root.path}');
    }
  }

  /// Drops a transfer: deletes the partial file, closes the socket, and — when
  /// this side is the one giving up — tells the sender to stop.
  Future<void> _drop(_Incoming entry, {required bool tellPeer}) async {
    if (entry.done) {
      return;
    }
    entry.done = true;
    _live.remove(entry.offer.xferId);
    if (tellPeer) {
      _manager.sendTransfer(
        entry.peerId,
        TransferRefPayload(xferId: entry.offer.xferId)
            .toFrame(FrameType.fileCancel),
      );
    }
    final TransferReceiver? receiver = entry.receiver;
    entry.receiver = null;
    if (receiver != null) {
      await receiver.cancel();
    }
    await _closeData(entry);
  }

  /// Stops the file in flight without ending the folder behind it.
  Future<void> _abandonActive(_Incoming entry) async {
    final TransferReceiver? receiver = entry.receiver;
    entry.receiver = null;
    entry.relPath = null;
    entry.finishing = false;
    if (receiver != null) {
      await receiver.cancel();
    }
    await _closeData(entry);
  }

  Future<void> _closeData(_Incoming entry) async {
    final ControlConnection? data = entry.data;
    entry.data = null;
    if (data != null) {
      await data.close();
    }
  }
}

/// One receive in progress. Fields are mutated as the transfer advances, which
/// is why this is a class and not a stream of immutable values: the sender's
/// frames for one transfer arrive on two sockets and have to land in the same
/// state.
class _Incoming {
  _Incoming({
    required this.peerId,
    required this.offer,
    required this.root,
    required this.sizes,
  });

  final String peerId;
  final FileOfferPayload offer;

  /// For a single file, the inbox itself; for a folder, its own directory.
  final Directory root;

  /// The folder's files still owing an outcome, by wire `relPath`, with the
  /// sizes the manifest declared. Empty for a single-file transfer.
  final Map<String, int> sizes;

  ControlConnection? data;
  TransferReceiver? receiver;

  /// The folder file `receiver` is writing, or null for a single file.
  String? relPath;

  /// The receiver being built, if one is — see [_Receiver._fileFor].
  Completer<TransferReceiver?>? starting;

  /// Data frames are handled in arrival order through this chain.
  Future<void> queue = Future<void>.value();

  /// True while [TransferReceiver.complete] is running, so the control path's
  /// `file_done` cannot start a second install over the same receiver.
  bool finishing = false;

  bool done = false;
  bool anyFailed = false;
}

void _printPeers(DiscoveryService discovery) {
  final List<Peer> peers = discovery.table.peers;
  if (peers.isEmpty) {
    stdout.writeln('  (no peers yet — another device announcing on this LAN '
        'should appear within a few seconds)');
    return;
  }
  stdout.writeln('  ${discovery.table.onlineCount}/${peers.length} online');
  for (int i = 0; i < peers.length; i++) {
    final Peer peer = peers[i];
    stdout.writeln(
      '  ${i + 1}) ${peer.name}'
      '${peer.isOnline ? '' : ' (offline)'}'
      '  ${peer.lastIp ?? '?'}:${peer.lastPort ?? '?'}'
      '  ${peer.deviceType.wire}'
      '${peer.os == null ? '' : '  ${peer.os}'}'
      '  ${peer.id.substring(0, 8)}',
    );
  }
}

/// A number, an id prefix, or part of a name — in that order.
///
/// The number is an index into the listing above, which the peer table keeps
/// ordered (online first, then by name), so it only moves when a device goes
/// offline or is renamed. The name fallback is why the resolved peer is echoed
/// back before anything is sent: a substring can match more than one device,
/// and sending a test message to the wrong one is confusing rather than
/// dangerous, but silent.
Peer? _resolve(String who, DiscoveryService discovery) {
  final List<Peer> peers = discovery.table.peers;
  final int? index = int.tryParse(who);
  if (index != null) {
    if (index < 1 || index > peers.length) {
      stdout.writeln('no peer $index — run "list"');
      return null;
    }
    return peers[index - 1];
  }

  final String needle = who.toLowerCase();
  final List<Peer> matches = peers
      .where((Peer p) =>
          p.id.startsWith(needle) || p.name.toLowerCase().contains(needle))
      .toList();
  if (matches.isEmpty) {
    stdout.writeln('no peer matching "$who" — run "list"');
    return null;
  }
  if (matches.length > 1) {
    stdout.writeln(
      '"$who" matches ${matches.length}: '
      '${matches.map((Peer p) => p.name).join(', ')} — use the number instead',
    );
    return null;
  }
  return matches.single;
}

String _describe(String peerId, DiscoveryService discovery) {
  final Peer? peer = discovery.table[peerId];
  // The table drops a peer a minute after it stops announcing, but a connection
  // to it can outlive that. The id is the fallback rather than "unknown",
  // because it is what the other side printed about itself.
  return peer == null ? peerId.substring(0, 8) : peer.name;
}

StreamSubscription<ProcessSignal>? _watchInterrupt() {
  try {
    return ProcessSignal.sigint.watch().listen((_) {
      stdout.writeln('\nstopping…');
      exit(0);
    });
  } on Object {
    // Not every console on every platform delivers SIGINT to a Dart process.
    // Ctrl+C still ends it either way; only the graceful goodbye is lost.
    return null;
  }
}

String? _option(List<String> args, String flag) {
  final int at = args.indexOf(flag);
  if (at < 0 || at + 1 >= args.length) {
    return null;
  }
  return args[at + 1];
}

void _say(String message) => stdout.writeln('${_clock()}  $message');

void _log(String tag, String message) =>
    stdout.writeln('${_clock()}  [$tag] $message');

String _clock() {
  final DateTime now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
}
