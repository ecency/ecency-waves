import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:waves/features/auth/pkce/waves_sign_in.dart';

/// The waiting sign-in (its verifier above all) in the device's secure storage, so it survives the app being closed
/// while the user is in Ecency or on HiveSigner's page.
class SecurePendingSignInStore implements PendingSignInStore {
  static const String _key = 'pending_sign_in';
  final FlutterSecureStorage _storage;

  SecurePendingSignInStore(this._storage);

  @override
  Future<PendingSignIn?> read() async {
    try {
      final String? text = await _storage.read(key: _key);
      if (text == null) return null;
      final Object? json = jsonDecode(text);
      return json is Map<String, dynamic> ? PendingSignIn.fromJson(json) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(PendingSignIn pending) => _storage.write(key: _key, value: jsonEncode(pending.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
