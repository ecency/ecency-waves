import 'package:waves/core/dependency_injection/dependency_injection.dart';
import 'package:waves/core/dependency_injection/get_it_feature_interface.dart';
import 'package:waves/core/services/data_service/api_service.dart';
import 'package:waves/core/services/local_service.dart';
import 'package:waves/core/services/moderation_service.dart';
import 'package:waves/core/services/user_local_service.dart';
import 'package:http/http.dart' as http;
import 'package:waves/features/auth/pkce/secure_pending_sign_in_store.dart';
import 'package:waves/features/auth/pkce/sign_in_links.dart';
import 'package:waves/features/auth/pkce/waves_sign_in.dart';

class ServicesGetIt extends GetItFeature {
  @override
  void featureInit() {
    getIt.registerLazySingleton<ApiService>(() => ApiService());
    getIt.registerLazySingleton<ModerationService>(
        () => ModerationService(apiService: getIt.call()));
    getIt.registerLazySingleton<UserLocalService>(
        () => UserLocalService(secureStorage: getIt.call(), getStorage: getIt.call()));
    getIt.registerLazySingleton<LocalService>(
        () => LocalService(getStorage: getIt.call()));
    getIt.registerLazySingleton<WavesSignIn>(() => WavesSignIn(
        store: SecurePendingSignInStore(getIt.call()), client: http.Client()));
    getIt.registerLazySingleton<SignInLinks>(
        () => SignInLinks(flow: getIt<WavesSignIn>()));
  }
}
