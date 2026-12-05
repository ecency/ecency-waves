import 'dart:async';
import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:waves/core/common/extensions/ui.dart';
import 'package:waves/core/locales/locale_text.dart';
import 'package:waves/core/utilities/constants/ui_constants.dart';
import 'package:waves/core/utilities/enum.dart';
import 'package:waves/core/dependency_injection/dependency_injection.dart';
import 'package:waves/features/auth/pkce/sign_in_links.dart';
import 'package:waves/features/auth/pkce/waves_sign_in.dart';
import 'package:waves/features/auth/presentation/widgets/auth_button.dart';
import 'package:waves/features/auth/presentation/widgets/auth_textfield.dart';
import 'package:waves/features/user/view/user_controller.dart';

class EcencyAuthView extends StatefulWidget {
  const EcencyAuthView({super.key});

  @override
  State<EcencyAuthView> createState() => _EcencyAuthViewState();
}

class _EcencyAuthViewState extends State<EcencyAuthView> {
  static const String _androidEcencyPackage = 'app.esteem.mobile.android';
  static final Uri _iosEcencyStoreUri =
      Uri.parse('https://apps.apple.com/app/ecency/id1450268965');
  static final Uri _androidEcencyStoreUri = Uri.parse(
      'https://play.google.com/store/apps/details?id=$_androidEcencyPackage');

  final TextEditingController _usernameController = TextEditingController();
  final SignInLinks _signIn = getIt<SignInLinks>();

  StreamSubscription<SignInOutcome>? _outcomes;

  /// The request this screen sent: it closes only on that one's answer.
  String? _requestId;

  @override
  void initState() {
    super.initState();
    // the answer arrives on the verified callback and is taken app wide (SignInLinks)
    _outcomes = _signIn.outcomes.listen(_onOutcome);
  }

  @override
  void dispose() {
    _outcomes?.cancel();
    _usernameController.dispose();
    super.dispose();
  }

  /// The toast comes from SignInNotices; this screen closes once its own request signed the account in.
  void _onOutcome(SignInOutcome outcome) {
    if (!mounted) return;
    if (outcome is SignInSucceeded && _requestId != null && outcome.requestId == _requestId) {
      final NavigatorState navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
      if (navigator.canPop()) navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(LocaleText.loginWithEcency),
      ),
      body: SafeArea(
        child: Padding(
          padding: kScreenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthTextField(
                hintText: LocaleText.username,
                textEditingController: _usernameController,
              ),
              const Gap(15),
              AuthButton(
                authType: AuthType.ecency,
                onTap: _onLoginTap,
                label: LocaleText.continueInEcency,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onLoginTap() async {
    final String normalized = _normalizeUsername(_usernameController.text);

    if (normalized.isEmpty) {
      _showSnackBar(LocaleText.pleaseEnterTheUsername);
      return;
    }

    if (!mounted) return;
    if (context.read<UserController>().isAccountDeleted(normalized)) {
      _showSnackBar(LocaleText.theAccountDoesntExist);
      return;
    }

    FocusScope.of(context).unfocus();
    // a PKCE code request (#143): Ecency answers on the verified https callback, never with a key
    final Uri ecencyUri;
    try {
      ecencyUri = await _signIn.flow.start(SignInSource.ecency, username: normalized);
    } catch (_) {
      // the request could not be kept (secure storage): nothing is sent
      _showSnackBar(LocaleText.signInFailed);
      return;
    }
    _requestId = WavesSignIn.requestIdOf(ecencyUri);
    await _launchEcencyUri(ecencyUri);
  }

  Future<bool> _launchEcencyUri(Uri uri) async {
    try {
      if (Platform.isAndroid) {
        final AndroidIntent intent = AndroidIntent(
          action: 'action_view',
          data: uri.toString(),
          package: _androidEcencyPackage,
        );
        final bool canLaunchIntent = await intent.canResolveActivity() ?? false;
        if (canLaunchIntent) {
          await intent.launch();
          return true;
        }
        _showSnackBar(LocaleText.ecencyAppNotFound);
        await launchUrl(
          _androidEcencyStoreUri,
          mode: LaunchMode.externalApplication,
        );
        return false;
      }

      if (Platform.isIOS) {
        final bool canLaunchEcency = await canLaunchUrl(uri);
        if (canLaunchEcency) {
          final bool launched = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          if (launched) {
            return true;
          }
        }

        _showSnackBar(LocaleText.ecencyAppNotFound);
        await launchUrl(
          _iosEcencyStoreUri,
          mode: LaunchMode.externalApplication,
        );
        return false;
      }

      return await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
    } catch (error, stackTrace) {
      debugPrint('Unable to launch Ecency login: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showSnackBar(LocaleText.ecencyLoginFailed);
      return false;
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    context.showSnackBar(message);
  }

  String _normalizeUsername(String value) {
    return value.replaceAll('@', '').trim().toLowerCase();
  }
}

