import 'dart:async';
import 'package:waves/core/dependency_injection/dependency_injection.dart';
import 'package:waves/core/utilities/enum.dart';
import 'package:waves/features/auth/models/hive_signer_auth_model.dart';
import 'package:waves/features/auth/models/user_auth_model.dart';
import 'package:waves/features/user/mixins/multi_account_mixin.dart';
import 'package:waves/features/user/repository/user_local_repository.dart';

class HiveSignerController {
  final UserLocalRepository _userLocalRepository = getIt<UserLocalRepository>();
  final StreamController<UserAuthModel?> _userStreamController =
      getIt<StreamController<UserAuthModel?>>();

  /// Signs [accountName] in with a HiveSigner access [token] (#143: from the PKCE exchange); false for a deleted account.
  Future<bool> saveLogin(String accountName, String token) async {
    if (_userLocalRepository.isAccountDeleted(accountName.toLowerCase())) return false;
    await _saveToLocal(accountName, token);
    return true;
  }

  Future<void> _saveToLocal(String accountName, String token) async {
    UserAuthModel<HiveSignerAuthModel> data = UserAuthModel(
        accountName: accountName.toLowerCase(),
        authType: AuthType.hiveSign,
        imageUploadToken: token,
        auth: HiveSignerAuthModel(token: token));
    await Future.wait([
      _userLocalRepository.writeCurrentUser(data),
      MultiAccountProvider().addUserAccount(data)
    ]);
    _userStreamController.add(data);
  }
}
