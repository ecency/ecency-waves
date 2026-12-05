import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_storage/get_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:waves/core/locales/app_locales.dart';
import 'package:waves/core/providers/global_providers.dart';
import 'package:waves/core/routes/app_router.dart';
import 'package:waves/features/auth/pkce/sign_in_links.dart';
import 'package:waves/core/services/user_local_service.dart';
import 'package:waves/core/utilities/responsive/responsive_layout.dart';
import 'package:waves/core/utilities/theme/theme_mode.dart';
import 'core/dependency_injection/dependency_injection.dart' as get_it;
import 'package:sentry_flutter/sentry_flutter.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await get_it.init();
  await GetStorage.init();
  // sign-in answers (#143) are taken for the whole app, also the one that started it
  await get_it.getIt<SignInLinks>().start();
  await EasyLocalization.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  PackageInfo packageInfo = await PackageInfo.fromPlatform();

  await _ensureWelcomeScreenGate(packageInfo);

  if (packageInfo.version == "1.0.0" && packageInfo.buildNumber == "9") {
    var isCleanUpDone = GetStorage().read('did_we_clean_up') as String? ?? 'no';
    if (isCleanUpDone == "no") {
      await UserLocalService(secureStorage: const FlutterSecureStorage(), getStorage: GetStorage()).cleanup();
      await GetStorage().write('did_we_clean_up', 'yes');
    }
  }

  await SentryFlutter.init(
    (options) {
      options.dsn = 'https://5fa2d9d54d3fda955c613c6b3182c60c@o4507985141956608.ingest.de.sentry.io/4510033051779152';
      // Adds request headers and IP for users, for more info visit:
      // https://docs.sentry.io/platforms/dart/guides/flutter/data-management/data-collected/
      options.sendDefaultPii = true;
      options.enableLogs = true;
      // Set tracesSampleRate to 1.0 to capture 100% of transactions for tracing.
      // We recommend adjusting this value in production.
      options.tracesSampleRate = 1.0;
      // The sampling rate for profiling is relative to tracesSampleRate
      // Setting to 1.0 will profile 100% of sampled transactions:
      options.profilesSampleRate = 1.0;
      // Configure Session Replay
      options.replay.sessionSampleRate = 0.1;
      options.replay.onErrorSampleRate = 1.0;
    },
    appRunner: () => runApp(SentryWidget(child: EasyLocalization(
      path: 'assets/translations',
      supportedLocales: AppLocales.supportedLocales,
      fallbackLocale: AppLocales.fallbackLocale,
      // a message Crowdin has not translated yet shows in English, never as its key
      useFallbackTranslations: true,
      child: const MyApp()))),
  );
}

Future<void> _ensureWelcomeScreenGate(PackageInfo packageInfo) async {
  const String requiredGateVersion = '1.1.2+123';
  final userLocalService = get_it.getIt<UserLocalService>();

  if (userLocalService.readTermsAcceptedFlag()) {
    final currentUser = await userLocalService.readCurrentUser();
    if (currentUser == null) {
      await userLocalService.writeTermsAcceptedFlag(false);
    }
  }

  final String? storedGateVersion =
      userLocalService.readTermsAcceptanceGateVersion();

  if (storedGateVersion == requiredGateVersion) {
    return;
  }

  await userLocalService.writeTermsAcceptedFlag(false);
  await userLocalService.writeTermsAcceptanceGateVersion(requiredGateVersion);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: GlobalProviders.providers,
      child: Consumer<ThemeController>(
        builder: (context, themeController, child) {
          const double tabletBreakpoint = 600;
          final platformDispatcher = WidgetsBinding.instance.platformDispatcher;
          final ui.FlutterView? view = platformDispatcher.views.isNotEmpty
              ? platformDispatcher.views.first
              : platformDispatcher.implicitView;
          final mediaQueryData = view != null
              ? MediaQueryData.fromView(view)
              : const MediaQueryData();
          final double shortestSide = mediaQueryData.size.shortestSide;
          final bool isLargeScreen = shortestSide >= tabletBreakpoint;
          final double textScaleFactor = isLargeScreen ? 1.15 : 1.0;
          final double iconScaleFactor = isLargeScreen ? 1.2 : 1.0;

          final router = context.read<GoRouter>();

          return MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: context.localizationDelegates,
            supportedLocales: context.supportedLocales,
            locale: context.locale,
            title: 'Waves',
            theme: themeController.getLightTheme(
              textScaleFactor: textScaleFactor,
              iconScaleFactor: iconScaleFactor,
            ),
            darkTheme: themeController.getDarkTheme(
              textScaleFactor: textScaleFactor,
              iconScaleFactor: iconScaleFactor,
            ),
            themeMode: themeController.themeMode,
            debugShowCheckedModeBanner: false,
            builder: (context, child) {
              final mediaQuery = MediaQuery.of(context);
              final responsiveData =
                  ResponsiveLayoutData.fromMediaQuery(mediaQuery);
              final baseScale = mediaQuery.textScaler.scale(1.0);
              final combinedScale =
                  baseScale * responsiveData.textScaleFactor;

              return MediaQuery(
                data: mediaQuery.copyWith(
                  textScaler: TextScaler.linear(combinedScale),
                ),
                child: ResponsiveLayout(
                  data: responsiveData,
                  child: SignInNotices(
                    notice: get_it.getIt<SignInLinks>().notice,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
