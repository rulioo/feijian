import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/avatar_provider.dart';

/// Keeps the avatar exchange running for as long as the app is — §4.3.
///
/// Invisible: it wraps the app and only watches. An avatar arrives on a control
/// connection that some *other* part of the app opened, so there is no page
/// whose build would be the natural first read; without something watching
/// [avatarServiceProvider] from the start, the service would be constructed on
/// demand and disposed between those moments, and every picture would be
/// fetched again.
///
/// A future that fails — no manager yet, a port that would not bind — is left
/// alone rather than surfaced: the app still works without avatars, and this
/// widget has nowhere to say anything about it.
class AvatarLifecycle extends ConsumerWidget {
  const AvatarLifecycle({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(avatarServiceProvider);
    return child;
  }
}
