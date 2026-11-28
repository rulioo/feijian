import 'dart:math';

import '../constants.dart';

/// Version tokens for device avatars — design.md §4.1.
///
/// A token is **not a content hash**. The only question anyone asks of it is
/// "is this the same picture as last time?", and a random value answers that
/// exactly as well as SHA-256 would while costing no hashing on either side,
/// no extra dependency, and no column to store a digest in. What a hash would
/// add is proof that the bytes match the token — on a protocol that is
/// plaintext on a trusted LAN by design (§9.1) and validates what it receives
/// by size and format instead.
String newAvatarToken() {
  final Random random = Random.secure();
  final StringBuffer out = StringBuffer();
  // 8 bytes, 16 hex characters. Long enough that two pictures will not collide
  // by accident, short enough to leave the announce's 1400-byte budget alone.
  for (int i = 0; i < 8; i++) {
    out.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

/// Whether [value] could have come from [newAvatarToken].
///
/// Checked on the way in from the network, where the string is whatever a peer
/// sent: lowercase hex, and within the length the announce can afford. A peer
/// whose token does not look like one is treated as having no avatar at all —
/// the announce itself is still perfectly good, and refusing it over a display
/// detail would drop a device off the list.
bool isAvatarToken(String value) {
  if (value.length < 8 || value.length > kMaxAvatarTokenLength) {
    return false;
  }
  for (final int unit in value.codeUnits) {
    final bool hex = (unit >= 0x30 && unit <= 0x39) || // 0-9
        (unit >= 0x61 && unit <= 0x66); // a-f
    if (!hex) {
      return false;
    }
  }
  return true;
}
