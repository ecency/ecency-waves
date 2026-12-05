import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:gap/gap.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:waves/core/common/extensions/ui.dart';
import 'package:waves/core/locales/locale_text.dart';
import 'package:waves/core/utilities/act.dart';
import 'package:waves/core/utilities/constants/ui_constants.dart';
import 'package:waves/core/routes/routes.dart';
import 'package:waves/core/dependency_injection/dependency_injection.dart';
import 'package:waves/features/auth/pkce/sign_in_links.dart';
import 'package:waves/features/auth/pkce/waves_sign_in.dart';

class HiveSignerAuthView extends StatefulWidget {
  const HiveSignerAuthView({super.key});

  @override
  State<HiveSignerAuthView> createState() => _HiveSignerAuthViewState();
}

class _HiveSignerAuthViewState extends State<HiveSignerAuthView> {
  final SignInLinks _signIn = getIt<SignInLinks>();

  StreamSubscription<SignInOutcome>? _outcomes;

  /// The request this screen sent: it closes only on that one's answer.
  String? _requestId;
  bool _hasAttemptedLaunch = false;
  bool _isLaunching = false;
  bool _launchFailed = false;

  @override
  void initState() {
    super.initState();
    // HiveSigner answers with a PKCE code (#143), taken app wide (SignInLinks)
    _outcomes = _signIn.outcomes.listen(_onOutcome);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openHiveSigner();
    });
  }

  @override
  void dispose() {
    _outcomes?.cancel();
    closeInAppWebView();
    super.dispose();
  }

  /// The toast comes from SignInNotices; this screen closes on the answer to its own request.
  Future<void> _onOutcome(SignInOutcome outcome) async {
    final String? requestId = outcome is SignInSucceeded
        ? outcome.requestId
        : outcome is SignInFailed
            ? outcome.requestId
            : null;
    if (_requestId == null || requestId != _requestId) return;
    await closeInAppWebView();
    if (!mounted) return;
    final NavigatorState navigator = Navigator.of(context);
    if (outcome is! SignInSucceeded) {
      if (navigator.canPop()) navigator.pop();
      return;
    }
    if (navigator.canPop()) {
      navigator.pop();
      if (navigator.canPop()) {
        navigator.pop();
      }
    } else {
      GoRouter.of(context).goNamed(Routes.initialView);
    }
  }

  Future<void> _openHiveSigner() async {
    // run after the first frame: the screen may already be gone
    if (!mounted) return;
    setState(() {
      _isLaunching = true;
      _hasAttemptedLaunch = true;
      _launchFailed = false;
    });

    await closeInAppWebView();

    bool launched = false;
    try {
      final Uri authorize = await _signIn.flow.start(SignInSource.hiveSigner);
      _requestId = WavesSignIn.requestIdOf(authorize);
      launched = await Act.launchThisUrl(authorize.toString());
    } catch (_) {
      // the request could not be kept (secure storage): nothing is opened, the button is back for a retry
      launched = false;
    }

    if (!mounted) {
      return;
    }

    if (!launched && mounted) {
      context.showSnackBar(LocaleText.somethingWentWrong);
    }

    setState(() {
      _isLaunching = false;
      _launchFailed = !launched;
    });
  }

  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(LocaleText.loginWithSigner),
      ),
      body: SafeArea(
        child: Padding(
          padding: kScreenPadding,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isLaunching) ...[
                const Center(child: CircularProgressIndicator()),
                const Gap(24),
              ],
              Text(
                LocaleText.loginWithSigner,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const Gap(32),
              ElevatedButton(
                onPressed: _isLaunching ? null : _openHiveSigner,
                child: Text(LocaleText.loginWithSigner),
              ),
              if (_hasAttemptedLaunch && _launchFailed && !_isLaunching) ...[
                const Gap(16),
                Text(
                  LocaleText.somethingWentWrong,
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
