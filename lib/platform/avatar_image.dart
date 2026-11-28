import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';

/// Picking, scaling and checking avatar pictures — design.md §4.3.
///
/// This is the half of avatar validation that needs a decoder. `core/` checks
/// what it can without one — length and the PNG/JPEG signature — and this
/// checks the number that actually matters: how many pixels the bytes describe.
/// A 200 KB PNG can describe 20000×20000, and decoding that is several gigabytes
/// of pixels from one small packet.
///
/// An object rather than statics, for the same reason [FileChooser] is one: a
/// widget test can answer for a dialog without one.
class AvatarImage {
  const AvatarImage();

  /// Asks for a picture and returns it as a PNG with its **longer** side at
  /// [kAvatarSide], so neither dimension exceeds it.
  ///
  /// Null means the user cancelled, the file could not be read, or what they
  /// picked was not a picture this can decode — all of which are the same
  /// answer to the caller: nothing changed.
  Future<Uint8List?> pick() async {
    final FilePickerResult? result = await FilePicker.pickFiles(
      type: FileType.image,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }
    final String? path = result.files.first.path;
    if (path == null) {
      return null;
    }
    try {
      return await scale(await File(path).readAsBytes());
    } on FileSystemException catch (error) {
      debugPrint('[avatar] could not read the picked file: $error');
      return null;
    }
  }

  /// Whether bytes that arrived over the network are safe to decode.
  ///
  /// Reads the size out of the image header — no pixels are decoded — and
  /// refuses anything above [kMaxAvatarDimension]. False for bytes that are not
  /// an image at all, which `core/` should already have rejected.
  Future<bool> isRenderable(Uint8List bytes) async {
    final ui.ImageDescriptor? descriptor = await _describe(bytes);
    if (descriptor == null) {
      return false;
    }
    final bool fits = descriptor.width <= kMaxAvatarDimension &&
        descriptor.height <= kMaxAvatarDimension;
    descriptor.dispose();
    return fits;
  }

  /// Re-encodes [bytes] as a PNG no larger than [kAvatarSide] in either
  /// dimension.
  ///
  /// The longer side is the one that gets scaled, so both fit — an avatar is
  /// drawn in a circle and the frame crops it anyway, which makes the short
  /// side's exact length a quality detail rather than a correctness one. What
  /// matters is that nothing stored, sent or decoded is bigger than a
  /// thumbnail: this is the one place a phone photo of several megabytes stops
  /// being one.
  Future<Uint8List?> scale(Uint8List bytes) async {
    final ui.ImageDescriptor? descriptor = await _describe(bytes);
    if (descriptor == null) {
      return null;
    }
    try {
      if (descriptor.width > kMaxAvatarDimension ||
          descriptor.height > kMaxAvatarDimension) {
        debugPrint('[avatar] refusing ${descriptor.width}×'
            '${descriptor.height}: above $kMaxAvatarDimension');
        return null;
      }
      final bool wider = descriptor.width >= descriptor.height;
      final ui.Codec codec = await descriptor.instantiateCodec(
        // Scaling the longer side leaves the other one shorter than the bound,
        // so both dimensions end up no larger than [kAvatarSide].
        targetWidth: wider ? kAvatarSide : null,
        targetHeight: wider ? null : kAvatarSide,
      );
      final ui.FrameInfo frame = await codec.getNextFrame();
      final ByteData? png =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return png?.buffer.asUint8List();
    } on Object catch (error) {
      // A truncated file, a format the engine will not take, a picture that is
      // valid enough to describe itself and not valid enough to decode. The
      // caller treats all of them as "no picture".
      debugPrint('[avatar] could not scale the picture: $error');
      return null;
    } finally {
      descriptor.dispose();
    }
  }

  /// The header of [bytes], or null when it is not a decodable image.
  Future<ui.ImageDescriptor?> _describe(Uint8List bytes) async {
    try {
      final ui.ImmutableBuffer buffer =
          await ui.ImmutableBuffer.fromUint8List(bytes);
      // Takes ownership of the buffer: disposing the descriptor disposes it.
      return await ui.ImageDescriptor.encoded(buffer);
    } on Object catch (error) {
      debugPrint('[avatar] not a decodable image: $error');
      return null;
    }
  }
}
