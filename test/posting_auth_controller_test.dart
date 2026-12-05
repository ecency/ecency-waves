import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:waves/core/dependency_injection/dependency_injection.dart';
import 'package:waves/core/models/action_response.dart';
import 'package:waves/core/utilities/enum.dart';
import 'package:waves/features/auth/models/user_auth_model.dart';
import 'package:waves/features/auth/presentation/controller/posting_auth_controller.dart';
import 'package:waves/features/auth/repository/auth_repository.dart';
import 'package:waves/features/user/repository/user_local_repository.dart';

/// The key checks out, the image upload proof fails with its own reason.
class ProofFails implements AuthRepository {
  @override
  Future<ActionSingleDataResponse<String>> validatePostingKey(String accountName, String postingKey) async =>
      ActionSingleDataResponse(data: 'true', isSuccess: true, errorMessage: '', status: ResponseStatus.success);

  @override
  Future<ActionSingleDataResponse<String>> getImageUploadProofWithPostingKey(
          String accountName, String postingKey) async =>
      ActionSingleDataResponse(errorMessage: 'image proof refused', status: ResponseStatus.failed);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class NoAccounts implements UserLocalRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() async {
    await getIt.reset();
    getIt
      ..registerSingleton<AuthRepository>(ProofFails())
      ..registerSingleton<UserLocalRepository>(NoAccounts())
      ..registerSingleton<StreamController<UserAuthModel?>>(StreamController<UserAuthModel?>.broadcast());
  });

  test('a failed image upload proof shows its own reason, not the earlier step\'s empty one', () async {
    final List<String> toasts = [];
    await PostingAuthController().validatePostingKey(
      'alice',
      postingKey: '5K-not-used',
      showToast: toasts.add,
      onSuccess: () => fail('not signed in'),
      showLoader: () {},
      hideLoader: () {},
    );
    expect(toasts, ['image proof refused']);
  });
}
