import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/models/peer.dart';
import '../../core/utils/avatar_token.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/app_paths.dart';
import '../../state/avatar_provider.dart';
import '../../state/avatar_service.dart';
import '../../state/providers.dart';
import '../../state/settings_provider.dart';
import '../theme/device_icons.dart';

/// Settings — design.md §6.4.
///
/// Every control is wired to [settingsProvider] so the shape of the state is
/// settled. Persistence lands in M2 (the `setting` table) and the platform
/// behaviours behind the System toggles land in M5.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppSettings settings = ref.watch(settingsProvider);
    final SettingsNotifier notifier = ref.read(settingsProvider.notifier);
    final AsyncValue<String> downloadPath = ref.watch(downloadPathProvider);
    final AsyncValue<Peer> self = ref.watch(selfDeviceProvider);
    final AsyncValue<SelfAvatar?> selfAvatar = ref.watch(selfAvatarProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: <Widget>[
          _Section(
            title: l10n.settingsSectionProfile,
            children: <Widget>[
              ListTile(
                title: Text(l10n.settingsDisplayName),
                subtitle: Text(
                  settings.displayName ?? self.valueOrNull?.name ?? '—',
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () => _editDisplayName(context, ref, settings),
              ),
              ListTile(
                title: Text(l10n.settingsDeviceIcon),
                subtitle: Text(
                  _iconLabel(
                    l10n,
                    settings.deviceIcon ??
                        self.valueOrNull?.icon ??
                        DeviceIcon.desktop,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () => _pickDeviceIcon(context, notifier, settings),
              ),
              ListTile(
                title: Text(l10n.settingsAvatar),
                subtitle: Text(l10n.settingsAvatarHint),
                leading: _AvatarThumb(bytes: selfAvatar.valueOrNull?.bytes),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (selfAvatar.valueOrNull != null)
                      IconButton(
                        tooltip: l10n.avatarRemove,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => _removeAvatar(ref, notifier),
                      ),
                    const Icon(Icons.chevron_right, size: 20),
                  ],
                ),
                onTap: () => _pickAvatar(ref, notifier),
              ),
            ],
          ),
          _Section(
            title: l10n.settingsSectionFiles,
            children: <Widget>[
              ListTile(
                title: Text(l10n.settingsDownloadFolder),
                subtitle: Text(
                  settings.downloadFolder ??
                      downloadPath.valueOrNull ??
                      'Downloads/${l10n.appName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _notImplemented(context),
              ),
              SwitchListTile(
                title: Text(l10n.settingsConfirmReceiving),
                subtitle: Text(l10n.settingsConfirmReceivingHint),
                value: settings.confirmBeforeReceiving,
                onChanged: (bool v) => notifier.update(
                  (AppSettings s) => s.copyWith(confirmBeforeReceiving: v),
                ),
              ),
            ],
          ),
          _Section(
            title: l10n.settingsSectionNetwork,
            children: <Widget>[
              ListTile(
                title: Text(l10n.settingsListenPort),
                subtitle: Text('${settings.listenPort}'),
                onTap: () => _notImplemented(context),
              ),
              ListTile(
                title: Text(l10n.settingsMulticastAddress),
                subtitle: Text(settings.multicastAddress),
                onTap: () => _notImplemented(context),
              ),
              ListTile(
                title: Text(l10n.settingsEnabledInterfaces),
                subtitle: Text(l10n.settingsEnabledInterfacesHint),
                onTap: () => _notImplemented(context),
              ),
            ],
          ),
          _Section(
            title: l10n.settingsSectionNotifications,
            children: <Widget>[
              SwitchListTile(
                title: Text(l10n.settingsNotifications),
                value: settings.notificationsEnabled,
                onChanged: (bool v) =>
                    notifier.update((AppSettings s) => s.copyWith(
                      notificationsEnabled: v,
                    )),
              ),
            ],
          ),
          _Section(
            title: l10n.settingsSectionSystem,
            children: <Widget>[
              SwitchListTile(
                title: Text(l10n.settingsMinimizeToTray),
                value: settings.minimizeToTray,
                onChanged: (bool v) => notifier.update(
                  (AppSettings s) => s.copyWith(minimizeToTray: v),
                ),
              ),
              SwitchListTile(
                title: Text(l10n.settingsLaunchAtStartup),
                value: settings.launchAtStartup,
                onChanged: (bool v) => notifier.update(
                  (AppSettings s) => s.copyWith(launchAtStartup: v),
                ),
              ),
              SwitchListTile(
                title: Text(l10n.settingsBackgroundService),
                subtitle: Text(l10n.settingsBackgroundServiceHint),
                value: settings.backgroundService,
                onChanged: (bool v) => notifier.update(
                  (AppSettings s) => s.copyWith(backgroundService: v),
                ),
              ),
            ],
          ),
          _Section(
            title: l10n.settingsSectionLanguage,
            children: <Widget>[
              ListTile(
                title: Text(l10n.settingsLanguage),
                subtitle: Text(_languageLabel(l10n, settings.languageCode)),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () =>
                    _pickLanguage(context, notifier, settings.languageCode),
              ),
            ],
          ),
          _Section(
            title: l10n.settingsSectionAbout,
            children: <Widget>[
              ListTile(
                title: Text(l10n.settingsVersion),
                trailing: const Text(kAppVersion),
                onTap: () => _notImplemented(context),
              ),
              ListTile(
                title: Text(l10n.settingsProtocolVersion),
                trailing: Text('$kProtocolVersion'),
                onTap: () => _notImplemented(context),
              ),
              ListTile(
                title: Text(l10n.settingsLicenses),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l10n.appName,
                  applicationVersion: kAppVersion,
                ),
              ),
              // Not a control: nothing to tap, nothing to change. It sits with
              // the version numbers because it belongs to the same question --
              // which build is this, and who made it.
              ListTile(
                title: Text(
                  l10n.settingsCopyright,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Card(child: Column(children: children)),
        ],
      ),
    );
  }
}

String _iconLabel(AppLocalizations l10n, DeviceIcon icon) {
  return switch (icon) {
    DeviceIcon.desktop => l10n.deviceIconDesktop,
    DeviceIcon.laptop => l10n.deviceIconLaptop,
    DeviceIcon.phone => l10n.deviceIconPhone,
    DeviceIcon.tablet => l10n.deviceIconTablet,
  };
}

Future<void> _editDisplayName(
  BuildContext context,
  WidgetRef ref,
  AppSettings settings,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final TextEditingController controller = TextEditingController(
    text: settings.displayName ?? '',
  );

  final String? name = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(l10n.settingsDisplayName),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: l10n.settingsDisplayName),
        onSubmitted: (String v) => Navigator.of(dialogContext).pop(v.trim()),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(controller.text.trim()),
          child: Text(l10n.actionAdd),
        ),
      ],
    ),
  );

  controller.dispose();

  // Empty input clears the override and falls back to the system hostname.
  if (name != null) {
    ref.read(settingsProvider.notifier).update(
          (AppSettings s) => s.copyWith(displayName: name.isEmpty ? null : name),
        );
  }
}

/// The picture that will be announced, or a neutral mark when there is none.
class _AvatarThumb extends StatelessWidget {
  const _AvatarThumb({required this.bytes});

  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Uint8List? picture = bytes;
    return Container(
      width: 40,
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: picture == null
          ? Icon(Icons.person_outline, size: 20, color: scheme.onSurfaceVariant)
          : Image.memory(
              picture,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              cacheWidth: 128,
              gaplessPlayback: true,
            ),
    );
  }
}

/// Picks a picture, scales it, stores it, and gives it a token.
///
/// Order matters: the file is written before the token changes, because the
/// provider watches the token and re-reads the file when it moves. The reverse
/// would publish a token pointing at the old bytes.
Future<void> _pickAvatar(WidgetRef ref, SettingsNotifier notifier) async {
  final Uint8List? bytes = await ref.read(avatarImageProvider).pick();
  if (bytes == null) {
    return;
  }
  try {
    final File file = await AppPaths.avatarFile();
    await file.writeAsBytes(bytes, flush: true);
  } on FileSystemException catch (error) {
    // Nothing changed and nothing is announced — the old picture, if any, is
    // still the one peers see.
    debugPrint("[avatar] could not save this device's picture: $error");
    return;
  }
  notifier.update(
    (AppSettings s) => s.copyWith(avatarToken: newAvatarToken()),
  );
}

/// Stops announcing a picture and deletes it.
///
/// The token goes first: if the file cannot be deleted, an orphan on disk is
/// harmless, while a file that is still announced after the user removed it is
/// not.
Future<void> _removeAvatar(WidgetRef ref, SettingsNotifier notifier) async {
  notifier.update((AppSettings s) => s.copyWith(clearAvatar: true));
  try {
    final File file = await AppPaths.avatarFile();
    if (await file.exists()) {
      await file.delete();
    }
  } on FileSystemException catch (error) {
    debugPrint("[avatar] could not delete this device's picture: $error");
  }
}

/// What the language row says under its title.
String _languageLabel(AppLocalizations l10n, String? code) {
  return switch (code) {
    null => l10n.languageSystem,
    'en' => l10n.languageEnglish,
    'zh' => l10n.languageSimplifiedChinese,
    _ => code,
  };
}

/// Picks the UI language, or gives the choice back to the system.
///
/// Null is a real option here, not the absence of one: following the system is
/// what the app did before this row existed, and a user who picks a language
/// has to be able to undo that. `clearLanguage` exists because `copyWith`'s
/// `??` cannot express "set this back to null".
Future<void> _pickLanguage(
  BuildContext context,
  SettingsNotifier notifier,
  String? current,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final List<(String?, String)> options = <(String?, String)>[
    (null, l10n.languageSystem),
    ('en', l10n.languageEnglish),
    ('zh', l10n.languageSimplifiedChinese),
  ];
  final (String?, String)? picked = await showDialog<(String?, String)>(
    context: context,
    builder: (BuildContext dialogContext) => SimpleDialog(
      title: Text(l10n.settingsLanguage),
      children: <Widget>[
        for (final (String?, String) option in options)
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop(option),
            child: Row(
              children: <Widget>[
                Icon(
                  option.$1 == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Text(option.$2),
              ],
            ),
          ),
      ],
    ),
  );

  if (picked == null) {
    // The dialog was dismissed: no choice, nothing to store.
    return;
  }
  final String? code = picked.$1;
  notifier.update(
    (AppSettings s) => s.copyWith(
      languageCode: code,
      clearLanguage: code == null,
    ),
  );
}

Future<void> _pickDeviceIcon(
  BuildContext context,
  SettingsNotifier notifier,
  AppSettings settings,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final DeviceIcon? picked = await showDialog<DeviceIcon>(
    context: context,
    builder: (BuildContext dialogContext) => SimpleDialog(
      title: Text(l10n.settingsDeviceIcon),
      children: <Widget>[
        for (final DeviceIcon icon in DeviceIcon.values)
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop(icon),
            child: Row(
              children: <Widget>[
                Icon(icon.filledGlyph, size: 20),
                const SizedBox(width: 12),
                Text(_iconLabel(l10n, icon)),
              ],
            ),
          ),
      ],
    ),
  );

  if (picked != null) {
    notifier.update((AppSettings s) => s.copyWith(deviceIcon: picked));
  }
}

void _notImplemented(BuildContext context) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('${l10n.notImplementedTitle} — ${l10n.notImplementedBody}'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ),
  );
}
