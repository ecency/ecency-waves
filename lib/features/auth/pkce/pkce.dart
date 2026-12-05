import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// A PKCE pair (RFC 7636): the verifier stays on this device, the challenge goes into the request.
class PkcePair {
  final String verifier;
  final String challenge;

  const PkcePair(this.verifier, this.challenge);

  /// 48 random bytes, base64url without padding: a 64 character verifier.
  static PkcePair generate(Random random) {
    final List<int> bytes = List<int>.generate(48, (_) => random.nextInt(256));
    final String verifier = base64Url.encode(bytes).replaceAll('=', '');
    return PkcePair(verifier, challengeOf(verifier));
  }

  /// S256: base64url of the verifier's SHA-256, without padding.
  static String challengeOf(String verifier) =>
      base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
}
