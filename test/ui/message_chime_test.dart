import 'dart:async';
import 'dart:io';

import 'package:feijian/core/discovery/peer_source.dart';
import 'package:feijian/core/models/peer.dart';
import 'package:feijian/core/models/transfer.dart';
import 'package:feijian/core/protocol/payloads.dart';
import 'package:feijian/core/transport/connection_manager.dart';
import 'package:feijian/data/database.dart';
import 'package:feijian/data/repository/chat_repository.dart';
import 'package:feijian/data/repository/peer_repository.dart';
import 'package:feijian/data/repository/transfer_repository.dart';
import 'package:feijian/platform/app_notifications.dart';
import 'package:feijian/state/chat_provider.dart';
import 'package:feijian/state/data_providers.dart';
import 'package:feijian/state/lan_provider.dart';
import 'package:feijian/state/providers.dart';
import 'package:feijian/state/lan_service.dart';
import 'package:feijian/state/settings_provider.dart';
import 'package:feijian/state/transfer_provider.dart';
import 'package:feijian/state/transfer_service.dart';
import 'package:feijian/ui/widgets/message_chime.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sound a new message makes — design.md §6.5.
///
/// Asserted at the platform channel, which is the last thing under this app's
/// control and the first thing that differs between Windows and Android: on the
/// host the chime goes out as `SystemSound.play` on `flutter/platform`, which is
/// exactly what the Windows embedder plays and exactly what Android *ignores* —
/// the reason `MainActivity.kt` has a handler of its own. That Android branch is
/// not covered here and cannot be: it needs a device.
/// The peer the tests' messages come from, as the device list shows it.
const Peer _peerBob = Peer(
  id: 'peer-bob',
  name: 'Bob',
  deviceType: DeviceType.windows,
  icon: DeviceIcon.desktop,
);

/// A device that has left the network: its conversation is still in the
/// database, but the discovery table no longer lists it.
const Peer _peerGone = Peer(
  id: 'peer-gone',
  name: 'Gone',
  deviceType: DeviceType.windows,
  icon: DeviceIcon.desktop,
);

void main() {
  late AppDatabase db;
  late ConnectionManager manager;
  late _FakeLan lan;
  late _FakeTransfers transfers;

  /// Every platform call the app made, in order.
  late List<MethodCall> platform;

  /// How many of them were the alert.
  int rings() => platform
      .where((MethodCall c) => c.method == 'SystemSound.play')
      .length;

  setUp(() {
    db = AppDatabase.memory();
    manager = ConnectionManager(
      port: 0,
      selfHello: const HelloPayload(
        role: ConnectionRole.control,
        deviceId: 'test-self',
        name: 'Test-Box',
        deviceType: DeviceType.windows,
        icon: DeviceIcon.desktop,
        port: 0,
        version: 1,
      ),
    );
    lan = _FakeLan(
      manager: manager,
      discovery: _NoPeers(),
      chat: ChatRepository(db),
      peers: PeerRepository(db),
    );
    transfers = _FakeTransfers(
      manager: manager,
      transfers: TransferRepository(db),
      downloadDirectory: () async => Directory.systemTemp,
    );
    platform = <MethodCall>[];
  });

  tearDown(() async {
    await transfers.dispose();
    await lan.dispose();
    await db.close();
  });

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    AppNotifications? notifications,
    List<Peer> listedPeers = const <Peer>[_peerBob],
    Stream<List<Peer>>? peerStream,
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        platform.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        databaseProvider.overrideWithValue(db),
        // What the device list shows. The badge counts only these, so the list
        // has to be under the test's control — and overriding it also keeps a
        // real UDP discovery service out of the test.
        discoveredPeersProvider.overrideWith(
          (Ref ref) => peerStream ?? Stream<List<Peer>>.value(listedPeers),
        ),
        lanServiceProvider.overrideWith((Ref ref) => lan),
        transferServiceProvider.overrideWith(
          (Ref ref) => Future<TransferService>.value(transfers),
        ),
        appNotificationsProvider.overrideWithValue(
          notifications ?? _FakeNotifications(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: MessageChime(child: Scaffold(body: SizedBox.shrink())),
        ),
      ),
    );
    // Two frames: the first build sees both services still loading, the second
    // the resolved pair it subscribes to.
    await tester.pump();
    await tester.pump();
    return container;
  }

  /// Lets the platform call an unawaited `play` leaves behind come back.
  ///
  /// A notification also waits on two database reads, so the tests that post
  /// one ask for more turns than the ones that only ring.
  Future<void> settle(WidgetTester tester, {int rounds = 2}) async {
    for (int i = 0; i < rounds; i++) {
      await tester.pump();
    }
  }

  testWidgets('a message from a peer rings once', (WidgetTester tester) async {
    await pump(tester);
    expect(rings(), 0, reason: 'nothing has arrived yet');

    lan.arrive();
    await settle(tester);

    expect(rings(), 1);
    expect(
      platform.last.arguments,
      'SystemSoundType.alert',
      reason: 'the desktop alert, which is the sound Windows plays for one',
    );
  });

  testWidgets('the notifications switch silences it', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await pump(tester);
    container.read(settingsProvider.notifier).update(
          (AppSettings s) => s.copyWith(notificationsEnabled: false),
        );

    lan.arrive();
    await settle(tester);

    expect(
      rings(),
      0,
      reason: 'a user who turned notifications off is not to be told',
    );
  });

  testWidgets("a peer's backlog rings once, not once per message", (
    WidgetTester tester,
  ) async {
    // The case that makes the cooldown worth having: §5.2 makes a message owed
    // until it is delivered, so a device that was away hands over everything it
    // has the moment it reconnects. Thirty chimes in a second is not thirty
    // notifications — it is one unpleasant noise and a switch turned back off.
    await pump(tester);

    for (int i = 0; i < 5; i++) {
      lan.arrive();
    }
    await settle(tester);

    expect(rings(), 1, reason: 'five messages in one burst are one arrival');

    // Past the cooldown, the next one is heard again — this is a de-burster and
    // not a one-shot: a chime that never rang twice would pass the line above.
    await tester.pump(kChimeCooldown);
    lan.arrive();
    await settle(tester);

    expect(rings(), 2);
  });

  testWidgets('an arriving file rings too', (WidgetTester tester) async {
    // A file is not a lesser kind of message: §5.1 stores one as a message with
    // a transfer behind it, and its row is written by the transfer engine rather
    // than by the packet handler — so a chime hung off text alone would be
    // silent for the arrival a user is most likely to be away for.
    await pump(tester);

    transfers.offer(await TransferRepository(db).beginIncoming(
      xferId: 'xfer-1',
      peerId: 'peer-bob',
      fileName: 'holiday.png',
      totalSize: 2048,
      now: DateTime(2026, 1, 1, 9),
    ));
    await settle(tester);

    expect(rings(), 1);
  });

  testWidgets('in front the app rings and posts nothing', (
    WidgetTester tester,
  ) async {
    final _FakeNotifications notifications = _FakeNotifications();
    await pump(tester, notifications: notifications);

    lan.arrive();
    await settle(tester);

    expect(rings(), 1);
    expect(
      notifications.shown,
      isEmpty,
      reason: 'a notification over an app the user is looking at is noise',
    );
  });

  testWidgets('behind another app the message becomes a notification', (
    WidgetTester tester,
  ) async {
    final _FakeNotifications notifications = _FakeNotifications();
    await pump(tester, notifications: notifications);
    await ChatRepository(db).storeIncoming(
      msgId: 'm1',
      peerId: 'peer-bob',
      text: 'are you there?',
      now: DateTime(2026, 1, 1, 9),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    lan.arrive();
    await settle(tester, rounds: 6);

    expect(notifications.shown, isNotEmpty);
    expect(notifications.shown.last.body, contains('are you there?'));
    expect(
      notifications.shown.last.count,
      1,
      reason: 'the unread count is what becomes the launcher badge',
    );
    expect(
      rings(),
      0,
      reason: 'the notification is the announcement, so the tone is not also rung',
    );
  });

  testWidgets('the badge counts only conversations the list shows', (
    WidgetTester tester,
  ) async {
    // A conversation outlives its device: discovery drops a peer a minute after
    // its last announce, but the unread it left behind stays in the database.
    // Counting it made the badge one higher than any number on screen, with
    // nothing the user could open to clear it.
    final _FakeNotifications notifications = _FakeNotifications();
    final StreamController<List<Peer>> peers =
        StreamController<List<Peer>>();
    addTearDown(peers.close);
    final ProviderContainer container = await pump(
      tester,
      notifications: notifications,
      peerStream: peers.stream,
    );
    peers.add(const <Peer>[]);
    await settle(tester, rounds: 6);

    await ChatRepository(db).storeIncoming(
      msgId: 'm-old',
      peerId: _peerGone.id,
      text: 'still there?',
      now: DateTime(2026, 1, 1, 9),
    );
    container.read(chatEventsProvider).notify(_peerGone.id);
    await settle(tester, rounds: 6);

    expect(
      notifications.counts.where((int n) => n > 0),
      isEmpty,
      reason: 'a conversation the list does not show does not raise the badge',
    );

    // The device announces again: it is on the list, so its unread counts —
    // the database never lost it.
    peers.add(const <Peer>[_peerGone]);
    await settle(tester, rounds: 6);

    expect(notifications.counts, contains(1));
  });

  testWidgets('reading everything takes the notification away', (
    WidgetTester tester,
  ) async {
    final _FakeNotifications notifications = _FakeNotifications();
    final ProviderContainer container =
        await pump(tester, notifications: notifications);
    await ChatRepository(db).storeIncoming(
      msgId: 'm1',
      peerId: 'peer-bob',
      text: 'hello',
      now: DateTime(2026, 1, 1, 9),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    lan.arrive();
    await settle(tester, rounds: 6);

    await ChatRepository(db).markRead('peer-bob');
    container.read(chatEventsProvider).notify('peer-bob');
    await settle(tester, rounds: 6);

    expect(notifications.cleared, greaterThan(0));
  });

  testWidgets('the background service follows the setting', (
    WidgetTester tester,
  ) async {
    final _FakeNotifications notifications = _FakeNotifications();
    final ProviderContainer container =
        await pump(tester, notifications: notifications);
    await settle(tester, rounds: 6);

    expect(
      notifications.started,
      1,
      reason: 'the setting is on by default, and the app started in front',
    );

    container.read(settingsProvider.notifier).update(
          (AppSettings s) => s.copyWith(backgroundService: false),
        );
    await settle(tester, rounds: 6);

    expect(notifications.stopped, 1);
  });
}

/// A `LanService` whose arrivals the test sends.
class _FakeLan extends LanService {
  _FakeLan({
    required super.manager,
    required super.discovery,
    required super.chat,
    required super.peers,
  });

  final StreamController<String> _arrivals =
      StreamController<String>.broadcast();

  @override
  Stream<String> get messagesArrived => _arrivals.stream;

  void arrive() => _arrivals.add('peer-bob');

  @override
  Future<void> dispose() async {
    await _arrivals.close();
    await super.dispose();
  }
}

/// A `TransferService` whose offers the test sends.
class _FakeTransfers extends TransferService {
  _FakeTransfers({
    required super.manager,
    required super.transfers,
    required super.downloadDirectory,
  });

  final StreamController<Transfer> _offers =
      StreamController<Transfer>.broadcast();

  @override
  Stream<Transfer> get offers => _offers.stream;

  void offer(Transfer transfer) => _offers.add(transfer);
}

/// Discovery is not what this file is about, and binding a UDP port to say so
/// would be the only socket in it.
class _NoPeers implements PeerSource {
  @override
  Stream<void> get changes => const Stream<void>.empty();

  @override
  List<Peer> get peers => const <Peer>[];

  @override
  bool addManual(Peer peer) => false;

  @override
  bool isManual(String id) => false;

  @override
  bool setOnline(String id, {required bool isOnline}) => false;

  @override
  bool forget(String id) => false;
}

/// Stands in for the Android notifications, which cannot run on this machine.
class _FakeNotifications extends AppNotifications {
  _FakeNotifications();

  final List<({String body, int count})> shown =
      <({String body, int count})>[];
  final List<int> counts = <int>[];
  int cleared = 0;
  int started = 0;
  int stopped = 0;

  @override
  bool get isSupported => true;

  @override
  Future<void> show({
    required String title,
    required String body,
    required int count,
    bool alert = true,
  }) async {
    shown.add((body: body, count: count));
  }

  @override
  Future<void> setCount(int count) async {
    counts.add(count);
  }

  @override
  Future<void> clear() async {
    cleared++;
  }

  @override
  Future<void> startService({String? title, String? body}) async {
    started++;
  }

  @override
  Future<void> stopService() async {
    stopped++;
  }
}

