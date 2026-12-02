import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/message.dart';
import '../../core/models/peer.dart';
import '../../core/models/transfer.dart';
import '../../data/repository/chat_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/app_notifications.dart';
import '../../platform/notification_sound.dart';
import '../../state/chat_provider.dart';
import '../../state/data_providers.dart';
import '../../state/lan_provider.dart';
import '../../state/lan_service.dart';
import '../../state/providers.dart';
import '../../state/settings_provider.dart';
import '../../state/transfer_provider.dart';
import '../../state/transfer_service.dart';

/// How long one announcement keeps the next one quiet — design.md §6.6.
///
/// A peer's backlog arrives in a burst, not a trickle: §5.2 makes a message owed
/// until it is delivered, so a device that was away for an hour hands over
/// everything it has the moment it reconnects, and thirty messages land in the
/// same second. Thirty chimes is not thirty times the notification — it is a
/// single unpleasant noise followed by a user who turns the feature off.
///
/// Short enough that two messages typed a breath apart still sound like two:
/// this is a de-burster, not a digest. And it is deliberately *not* a summary
/// ("3 new messages") — that would need a UI for something the conversation
/// already shows.
///
/// The same window governs whether a background notification is allowed to
/// alert: the summary text still updates for every message, but the sound rings
/// once per burst.
const Duration kChimeCooldown = Duration(seconds: 2);

/// Announces a message that arrived — design.md §6.6, and §7.1 on Android.
///
/// Two sources, one sink, and the sink is why the two can share it: this widget
/// only ever *consumes* events, so the loop that makes a single bus dangerous
/// elsewhere (a read announcing itself to the thing that asked for it) cannot
/// happen here. The two are the two ways a message can arrive:
///
///  * text, through [`LanService.messagesArrived`] — a packet that carried words;
///  * a file or a folder, through [`TransferService.offers`] — a packet that
///    carried an offer, whose message row the transfer engine writes itself.
///
/// A file is not a lesser kind of message here. §5.1 stores one as a message
/// with a transfer behind it and the conversation reads them the same way, so a
/// chime that only honoured text would be silent for exactly the arrival a user
/// is most likely to be away for.
///
/// **Two ways to be told, by how visible the app is.** In front of the user it
/// rings — the phone's or the desktop's own tone, and nothing else, because a
/// notification over an app the user is looking at is noise. Behind another app
/// (or the lock screen) on Android it posts a system notification instead: the
/// message text, and the unread count as the launcher badge. The notification
/// is also what makes the badge possible at all — Android has no badge API
/// independent of a notification.
///
/// It also owns the Android foreground service (§7.1): the setting says whether
/// the app keeps receiving while it is not on screen, and starting that service
/// has to happen from the foreground, which is where this widget is when the app
/// launches.
class MessageChime extends ConsumerStatefulWidget {
  const MessageChime({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<MessageChime> createState() => _MessageChimeState();
}

class _MessageChimeState extends ConsumerState<MessageChime>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _arrived;
  StreamSubscription<Transfer>? _offers;

  /// The services the two subscriptions belong to, so a rebuilt one is noticed.
  LanService? _watchedLan;
  TransferService? _watchedTransfers;

  /// Runs while the last announcement is still recent. Null when nothing rang.
  Timer? _cooldown;

  /// The last unread map the database handed over, so the badge can be
  /// recomputed when the device list changes without reading the database
  /// again.
  Map<String, int> _unread = const <String, int>{};

  /// The number the badge currently shows, or -1 before the first sync.
  int _badge = -1;

  /// Whether [_unread] holds a real reading. Before the first database read the
  /// map is empty, and treating that as "nothing is unread" would clear a
  /// notification that a restart had left in place.
  bool _unreadKnown = false;

  /// Whether the app is in front. Android's notification is for the case where
  /// it is not; in front, the app's own tone is the whole announcement.
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // While the app is on screen, which is the only moment Android allows a
    // service to be started.
    unawaited(_syncService(ref.read(settingsProvider).backgroundService));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_arrived?.cancel());
    unawaited(_offers?.cancel());
    _cooldown?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
  }

  /// Follows the messaging service for arrived text.
  ///
  /// Watched rather than read, for the same reason every other follower in this
  /// app watches: a new listen port builds a new service, and a subscription
  /// left on the old one listens to a stream nothing will ever write to again.
  void _followLan(LanService? service) {
    if (identical(service, _watchedLan)) {
      return;
    }
    _watchedLan = service;
    unawaited(_arrived?.cancel());
    _arrived = service?.messagesArrived.listen(
      (String peerId) => unawaited(_announce(peerId)),
    );
  }

  /// Follows the transfer engine for arrived files and folders.
  void _followTransfers(TransferService? service) {
    if (identical(service, _watchedTransfers)) {
      return;
    }
    _watchedTransfers = service;
    unawaited(_offers?.cancel());
    _offers = service?.offers.listen(
      (Transfer offer) => unawaited(_announce(offer.peerId)),
    );
  }

  /// Says a message arrived, in the way the platform can hear it.
  ///
  /// The setting is read here rather than watched, so it governs the *next*
  /// message: a switch flipped while a message is being announced should not
  /// retroactively cancel the announcement already under way.
  Future<void> _announce(String peerId) async {
    if (!ref.read(settingsProvider).notificationsEnabled) {
      return;
    }
    final AppNotifications notifications = ref.read(appNotificationsProvider);
    if (notifications.isSupported && _lifecycle != AppLifecycleState.resumed) {
      await _postNotification(notifications, peerId);
      return;
    }
    _ring();
  }

  /// Rings once, unless the last one was just now.
  void _ring() {
    if (_cooldown?.isActive ?? false) {
      return;
    }
    _cooldown = Timer(kChimeCooldown, () {});
    unawaited(NotificationSound.play());
  }

  /// Posts or refreshes the summary notification for a message read while the
  /// app was not in front.
  Future<void> _postNotification(
    AppNotifications notifications,
    String peerId,
  ) async {
    try {
      final ChatRepository chat = ref.read(chatRepositoryProvider);
      final Message? last = await chat.lastMessage(peerId);
      final Map<String, int> unread = await chat.unreadByPeer();
      _unread = unread;
      _unreadKnown = true;
      final int total = _badgeTotal(unread);
      _badge = total;

      // The same burst rule as the chime: the text follows every message, the
      // sound only the first.
      final bool alert = !(_cooldown?.isActive ?? false);
      if (alert) {
        _cooldown = Timer(kChimeCooldown, () {});
      }

      final AppLocalizations l10n = await _localizations();
      final String name = _peerName(peerId);
      final String text = (last?.text ?? '').trim();
      await notifications.show(
        title: l10n.appName,
        body: text.isEmpty ? name : '$name: ${_clip(text)}',
        count: total,
        alert: alert,
      );
    } on Object catch (error) {
      // The message is stored and the chat shows it; a notification that could
      // not be posted is a missed courtesy, not a lost message.
      debugPrint('[chime] could not post a notification: $error');
    }
  }

  /// The unread number on the badge follows the database, not the packets: a
  /// message raises it, opening the conversation lowers it, and zero takes the
  /// notification away.
  Future<void> _onUnreadChanged(Map<String, int> unread) async {
    _unread = unread;
    _unreadKnown = true;
    await _syncBadge();
  }

  /// Moves the badge to the visible unread total, if it changed.
  Future<void> _syncBadge() async {
    if (!_unreadKnown) {
      return;
    }
    final int total = _badgeTotal(_unread);
    if (total == _badge) {
      return;
    }
    _badge = total;
    final AppNotifications notifications = ref.read(appNotificationsProvider);
    if (!notifications.isSupported) {
      return;
    }
    if (total == 0) {
      await notifications.clear();
    } else {
      await notifications.setCount(total);
    }
  }

  /// Unread messages the user can actually see.
  ///
  /// A conversation outlives the device. Discovery drops a peer a minute after
  /// its last announce, but its messages — and its unread count — stay in the
  /// database, so a conversation can carry unread that no row on the device
  /// list is showing and nothing the user can open would clear. Summing every
  /// conversation made the badge exactly that much higher than the numbers on
  /// screen: one message, a badge of two.
  ///
  /// So the badge counts the conversations the list shows, which makes it equal
  /// to the row badges the user can add up. The hidden unread is not lost: it
  /// is still in the database, and it counts again the moment that device
  /// announces and reappears in the list.
  int _badgeTotal(Map<String, int> unread) {
    final Set<String> listed = <String>{
      for (final Peer peer in ref.read(peersProvider)) peer.id,
    };
    int total = 0;
    for (final MapEntry<String, int> entry in unread.entries) {
      if (listed.contains(entry.key)) {
        total += entry.value;
      }
    }
    return total;
  }

  /// Starts or stops the foreground service the setting is about — §7.1.
  Future<void> _syncService(bool enabled) async {
    final AppNotifications notifications = ref.read(appNotificationsProvider);
    if (!notifications.isSupported) {
      return;
    }
    if (!enabled) {
      await notifications.stopService();
      return;
    }
    final AppLocalizations l10n = await _localizations();
    await notifications.startService(
      title: l10n.appName,
      body: l10n.notificationServiceBody,
    );
  }

  String _peerName(String peerId) {
    for (final Peer peer in ref.read(peersProvider)) {
      if (peer.id == peerId) {
        return peer.name;
      }
    }
    return peerId;
  }

  /// The app's strings, for a widget that sits above `MaterialApp` and so has
  /// no `Localizations` scope to read them from.
  Future<AppLocalizations> _localizations() {
    final String? code = ref.read(settingsProvider).languageCode;
    final Locale locale = code == null
        ? WidgetsBinding.instance.platformDispatcher.locale
        : Locale(code);
    // `lookupAppLocalizations` throws for a locale this build does not ship, and
    // a phone set to Japanese would take the whole notification path down with
    // it. English is the language the app was written in; it is the honest
    // fallback.
    if (!AppLocalizations.delegate.isSupported(locale)) {
      return AppLocalizations.delegate.load(const Locale('en'));
    }
    return AppLocalizations.delegate.load(locale);
  }

  static String _clip(String text) {
    const int limit = 120;
    return text.length <= limit ? text : '${text.substring(0, limit)}…';
  }

  @override
  Widget build(BuildContext context) {
    _followLan(ref.watch(lanServiceProvider).valueOrNull);
    _followTransfers(ref.watch(transferServiceProvider).valueOrNull);

    ref.listen<AsyncValue<Map<String, int>>>(
      unreadByPeerProvider,
      (AsyncValue<Map<String, int>>? _, AsyncValue<Map<String, int>> next) {
        final Map<String, int>? unread = next.valueOrNull;
        if (unread != null) {
          unawaited(_onUnreadChanged(unread));
        }
      },
    );

    // A device joining or leaving changes which conversations are visible, and
    // therefore the badge — without a message arriving. A peer that has been
    // gone a minute drops out of the list, and the unread it left behind must
    // stop being counted at that moment.
    ref.listen<List<Peer>>(
      peersProvider,
      (List<Peer>? _, List<Peer> __) => unawaited(_syncBadge()),
    );

    ref.listen<bool>(
      settingsProvider.select((AppSettings s) => s.backgroundService),
      (bool? _, bool enabled) => unawaited(_syncService(enabled)),
    );

    // The ongoing notification is user-facing text, so a language change has to
    // reach it. It also covers the settings restore landing after the first
    // frame: the service may have been started with the system language before
    // the user's choice was read from the database.
    ref.listen<String?>(
      settingsProvider.select((AppSettings s) => s.languageCode),
      (String? _, String? __) =>
          unawaited(_syncService(ref.read(settingsProvider).backgroundService)),
    );

    return widget.child;
  }
}
