import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Where received files land — design.md §7.1.
///
/// This is the one place that knows about platform storage differences, so the
/// transfer code in `core/` never has to.
///
/// Every file still lands here, including pictures. Pictures are *additionally*
/// published to the system gallery under `Pictures/Feijian` by
/// [GallerySaver] — as a copy, not a move, because `attachment.localPath` has
/// to stay a real filesystem path. See that class for why.
///
/// TODO(M4): everything that is not a picture is still invisible to a file
/// manager. Android's Downloads collection (`MediaStore.Downloads`) is where a
/// received document belongs, and it needs no permission from API 29 either —
/// but it is a different collection with different rules, and a picture has to
/// stay out of it or every received photo lands in Downloads as well.
abstract final class DownloadPath {
  static const String folderName = 'Feijian';

  /// The directory received files are written to, creating it if needed.
  ///
  /// Falls back to the app documents directory when the platform reports no
  /// Downloads folder (Android returns null for [getDownloadsDirectory]).
  static Future<Directory> resolve() async {
    final Directory base = await _base();

    final Directory dir = Directory(
      '${base.path}${Platform.pathSeparator}$folderName',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// The same path, without touching the filesystem — for display in settings.
  static Future<String> displayPath() async {
    final Directory base = await _base();
    return '${base.path}${Platform.pathSeparator}$folderName';
  }

  /// Where received files belong on this platform.
  ///
  /// iOS answers [getDownloadsDirectory] as well, and the answer is a trap: it
  /// is the app's own `Downloads` directory inside the sandbox, which nothing
  /// outside the app shows. The folder the Files app does show is `Documents`,
  /// and only because `ios/Runner/Info.plist` sets `UIFileSharingEnabled` — so
  /// a file sent to an iPhone has to land there or the receiver cannot reach
  /// it. Asked for by name rather than by dropping the Downloads lookup, which
  /// would change what Windows and Android do.
  static Future<Directory> _base() async {
    if (Platform.isIOS) {
      return getApplicationDocumentsDirectory();
    }
    try {
      return await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
    } on Exception {
      // No Downloads folder on this platform (Android answers null, and a
      // platform without the concept throws): the documents directory is the
      // answer that is always there.
      return getApplicationDocumentsDirectory();
    }
  }
}
