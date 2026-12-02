import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// System notifications, and the Android service that keeps this device
/// reachable while it is not on screen — design.md §6.6 and §7.1.
///
/// An object rather than statics, for the same reason [FileChooser] is one: the
/// Android branch cannot run on the machine this was written on, so a widget
/// test has to be able to stand in for it and look at what was asked for.
///
/// Android only for now. Windows has no system notification path in this app
/// yet; iOS has a real one but no build to put it in.
class AppNotifications {
  const AppNotifications();

  static const MethodChannel _channel =
      MethodChannel('com.feijian.lan/notifications');

  /// Whether this platform can post, and has a service to keep the process
  /// alive behind the notification.
  bool get isSupported => Platform.isAndroid;

  /// Posts the one summary notification, or replaces what it says.
  ///
  /// [alert] is false for an update that only moves the badge number: the user
  /// has seen this message, and re-alerting for a count change is the difference
  /// between a chat app and a pager.
  Future<void> show({
    required String title,
    required String body,
    required int count,
    bool alert = true,
  }) async {
    if (!isSupported) {
      return;
    }
    await _invoke('show', <String, Object?>{
      'title': title,
      'body': body,
      'count': count,
      'alert': alert,
    });
  }

  /// Moves the launcher badge number without touching the text, and without a
  /// sound. Ignored when nothing is showing.
  Future<void> setCount(int count) async {
    if (!isSupported) {
      return;
    }
    await _invoke('setCount', <String, Object?>{'count': count});
  }

  /// Takes the notification away — everything has been read.
  Future<void> clear() async {
    if (!isSupported) {
      return;
    }
    await _invoke('clear', const <String, Object?>{});
  }

  /// Starts the foreground service that keeps the sockets alive in the
  /// background (§7.1). Has to be called while the app is on screen: Android 8
  /// refuses a service started from the background.
  ///
  /// The title and body are passed rather than written in Kotlin because the
  /// ongoing notification is user-facing and this app is bilingual.
  Future<void> startService({String? title, String? body}) async {
    if (!isSupported) {
      return;
    }
    await _invoke('startService', <String, Object?>{
      if (title != null) 'title': title,
      if (body != null) 'body': body,
    });
  }

  Future<void> stopService() async {
    if (!isSupported) {
      return;
    }
    await _invoke('stopService', const <String, Object?>{});
  }

  Future<void> _invoke(String method, Map<String, Object?> arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on Object catch (error) {
      // A notification is a courtesy on top of a message that is already
      // stored. Nothing above this may fail because the system refused one.
      debugPrint('[notify] $method failed: $error');
    }
  }
}
