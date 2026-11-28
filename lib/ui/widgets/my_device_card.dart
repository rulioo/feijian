import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/avatar_provider.dart';
import '../../core/models/peer.dart';
import '../../l10n/app_localizations.dart';
import '../../state/providers.dart';
import '../theme/device_icons.dart';

/// "This device" card at the top of the list — design.md §6.2.
///
/// Making the local device visible is deliberate: it is how a user confirms
/// which name and address their peers will see, which is the first thing to
/// check when something cannot be found on the network.
class MyDeviceCard extends ConsumerWidget {
  const MyDeviceCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<Peer> self = ref.watch(selfDeviceProvider);
    // This device's own picture, which is a file rather than a `peer` row: the
    // card is where a user confirms what peers are looking at.
    final Uint8List? selfPicture =
        ref.watch(selfAvatarProvider).valueOrNull?.bytes;
    final ThemeData theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: self.when(
          loading: () => const SizedBox(
            height: 48,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          error: (Object error, StackTrace _) => Text(
            '$error',
            style: theme.textTheme.bodySmall,
          ),
          data: (Peer peer) => Row(
            children: <Widget>[
              selfPicture == null
                  ? _Avatar(peer: peer, online: true, size: 44)
                  : _ImageAvatar(bytes: selfPicture, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            peer.name,
                            style: theme.textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '(${l10n.youLabel})',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      <String?>[
                        peer.lastIp,
                        peer.os,
                      ].whereType<String>().join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Circular device-icon avatar, shared with the peer tiles.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.peer, required this.online, required this.size});

  final Peer peer;
  final bool online;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: online
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: Icon(
        peer.icon.filledGlyph,
        size: size / 2,
        color: online ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
      ),
    );
  }
}

/// Exposed so [DeviceTile] renders an identical avatar without duplicating the
/// sizing rules.
///
/// The picture comes from a provider of its own rather than from [Peer]: the
/// rows are rebuilt by every announce, and a `Peer` carrying half a megabyte of
/// image would be rebuilt with them. When there is no picture — nobody has sent
/// one, or it has not arrived yet — the icon is what is drawn, which is why
/// this is a fallback rather than a placeholder.
class PeerAvatar extends ConsumerWidget {
  const PeerAvatar({
    required this.peer,
    required this.online,
    this.size = 44,
    super.key,
  });

  final Peer peer;
  final bool online;

  /// Diameter. The list uses the default; the conversation header asks for a
  /// smaller one, which is the only difference between them.
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Uint8List? bytes =
        ref.watch(peerAvatarsProvider).valueOrNull?[peer.id];
    if (bytes == null) {
      return _Avatar(peer: peer, online: online, size: size);
    }
    return _ImageAvatar(bytes: bytes, size: size);
  }
}

/// The same circle, with the picture the peer announced in it.
class _ImageAvatar extends StatelessWidget {
  const _ImageAvatar({required this.bytes, required this.size});

  final Uint8List bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        // Decode at display size. The stored picture is at most 256 on its
        // longer side, so this is at most 128×128 — 64 KB per peer rather than
        // a quarter of a megabyte each.
        cacheWidth: 128,
        gaplessPlayback: true,
        // Nothing should get this far — the bytes were checked against the
        // image header before they were stored — but a peer that sends
        // something this build cannot draw loses its picture, not its row.
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
            Icon(
          Icons.person_outline,
          size: size / 2,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
