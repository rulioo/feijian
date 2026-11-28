import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/app_paths.dart';
import '../platform/avatar_image.dart';
import 'avatar_service.dart';
import 'data_providers.dart';
import 'lan_provider.dart';
import 'lan_service.dart';
import 'settings_provider.dart';

/// The picture picker, in a provider so a widget test can answer for it without
/// a file dialog — the same shape [fileChooserProvider] has.
final Provider<AvatarImage> avatarImageProvider =
    Provider<AvatarImage>((Ref ref) => const AvatarImage());

/// This device's own avatar, or null when it has none.
///
/// Watches the token, not the whole settings object: the file has to be re-read
/// when it is replaced, and not when an unrelated switch is flipped.
final FutureProvider<SelfAvatar?> selfAvatarProvider =
    FutureProvider<SelfAvatar?>((Ref ref) async {
  final String? token =
      ref.watch(settingsProvider.select((AppSettings s) => s.avatarToken));
  if (token == null || token.isEmpty) {
    return null;
  }
  final File file = await AppPaths.avatarFile();
  if (!await file.exists()) {
    return null;
  }
  try {
    return SelfAvatar(token: token, bytes: await file.readAsBytes());
  } on FileSystemException catch (error) {
    debugPrint('[avatar] could not read this device\'s picture: $error');
    return null;
  }
});

/// The avatar exchange — design.md §4.3.
///
/// Built on the LAN service's manager for the same reason [transferServiceProvider]
/// is: the frames travel on the control connection that service owns, and a
/// second manager would be a second listener on the same port.
///
/// Read through `valueOrNull` by everything except [AvatarLifecycle]; the
/// service is a background listener rather than something a page waits for.
final FutureProvider<AvatarService> avatarServiceProvider =
    FutureProvider<AvatarService>((Ref ref) async {
  final LanService lan = await ref.watch(lanServiceProvider.future);
  final AvatarService service = AvatarService(
    manager: lan.manager,
    discovery: lan.discovery,
    peers: ref.watch(peerRepositoryProvider),
    // Read on each request rather than captured: a picture picked while the app
    // is running is served from the next ask, without rebuilding the service
    // and the subscriptions it holds.
    selfAvatar: () => ref.read(selfAvatarProvider).valueOrNull,
    canRender: ref.watch(avatarImageProvider).isRenderable,
    onLog: (String message) => debugPrint('[avatar] $message'),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// Every stored avatar, keyed by device id.
///
/// A provider of its own, rather than bytes on [Peer], so the device list does
/// not drag a picture through every announce the way it drags a name. The stream
/// belongs to [AvatarService], which is the only thing that ever writes a
/// picture — a drift query stream would keep a store open for the life of the
/// widget tree and schedule a timer at teardown, which a widget test treats as
/// a leak.
final StreamProvider<Map<String, Uint8List>> peerAvatarsProvider =
    StreamProvider<Map<String, Uint8List>>((Ref ref) {
  final AvatarService? service =
      ref.watch(avatarServiceProvider).valueOrNull;
  return service?.avatars ?? const Stream<Map<String, Uint8List>>.empty();
});
