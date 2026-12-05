import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:waves/core/common/extensions/ui.dart';
import 'package:waves/core/locales/locale_text.dart';
import 'package:waves/features/auth/pkce/waves_sign_in.dart';
import 'package:waves/features/auth/presentation/controller/hive_signer_controller.dart';

/// Receives the sign-in answers on the verified callback for the whole app (#143), also when the app was started by
/// the answer itself, signs the account in, and tells the open sign-in screen how it went ([outcomes]).
class SignInLinks {
  final WavesSignIn flow;
  final Future<bool> Function(String username, String token) _saveLogin;
  final Stream<Uri> Function() _links;
  final StreamController<SignInOutcome> _outcomes = StreamController<SignInOutcome>.broadcast();
  StreamSubscription<Uri>? _subscription;

  /// [saveLogin] signs the account in (false: a deleted account); [links] every link the app is opened with.
  SignInLinks({
    required this.flow,
    Future<bool> Function(String username, String token)? saveLogin,
    Stream<Uri> Function()? links,
  })  : _saveLogin = saveLogin ?? HiveSignerController().saveLogin,
        _links = links ?? (() => AppLinks().uriLinkStream);

  /// Every answer that belonged to a waiting request, after the account was saved for a success: the sign-in
  /// screen that sent the request ([SignInSucceeded.source], [SignInFailed.source]) closes on it.
  Stream<SignInOutcome> get outcomes => _outcomes.stream;

  /// The latest outcome until [SignInNotices] has shown it, also one that arrived before any screen was up (the
  /// answer started the app).
  final ValueNotifier<SignInOutcome?> notice = ValueNotifier<SignInOutcome?>(null);

  Future<void> start() async {
    if (_subscription != null) return;
    // uriLinkStream also delivers the link that started the app
    _subscription = _links().listen(_handle, onError: (Object e) => debugPrint('sign-in link: $e'));
  }

  /// The answer before the current one: answers are taken one at a time, so a repeat of a link finds its request
  /// already answered instead of exchanging the same code twice.
  Future<void> _previous = Future<void>.value();

  void _handle(Uri uri) {
    _previous = _previous.then((_) => _take(uri)).catchError((Object e) => debugPrint('sign-in link: $e'));
  }

  Future<void> _take(Uri uri) async {
    final SignInOutcome outcome = await flow.handle(uri);
    if (outcome is SignInNotOurs || outcome is SignInIgnored) return;
    if (outcome is SignInSucceeded) {
      if (!await _saveLogin(outcome.username, outcome.token)) {
        _report(SignInFailed(SignInFailure.accountDeleted, null, outcome.source, outcome.requestId));
        return;
      }
    }
    _report(outcome);
  }

  void _report(SignInOutcome outcome) {
    notice.value = outcome;
    _outcomes.add(outcome);
  }

  /// The words for [outcome] in a toast.
  static String message(SignInOutcome outcome) {
    if (outcome is SignInSucceeded) return LocaleText.successfullLoginMessage(outcome.username);
    if (outcome is! SignInFailed) return LocaleText.signInFailed;
    switch (outcome.reason) {
      case SignInFailure.cancelled:
        return LocaleText.signInCancelled;
      case SignInFailure.updateEcency:
        return LocaleText.signInUpdateEcency;
      case SignInFailure.accountDeleted:
        return LocaleText.theAccountDoesntExist;
      case SignInFailure.ecencyError:
        switch (outcome.detail) {
          case 'not_logged_in':
          case 'use_hivesigner':
            return LocaleText.signInNoAccountInEcency;
          case 'authority_too_low':
            return LocaleText.signInAuthorityTooLow;
          case 'pin_required':
            return LocaleText.signInPinRequired;
          default:
            return LocaleText.signInFailed;
        }
      case SignInFailure.exchangeRefused:
      case SignInFailure.network:
      case SignInFailure.accountMismatch:
        return LocaleText.signInFailed;
    }
  }
}

/// Shows each sign-in outcome as a toast, wherever the user is: on the sign-in screen, or on the first screen after
/// the answer started the app. Placed once at the app's root.
class SignInNotices extends StatefulWidget {
  final ValueNotifier<SignInOutcome?> notice;
  final String Function(SignInOutcome) message;
  final Widget child;

  const SignInNotices({super.key, required this.notice, required this.child, this.message = SignInLinks.message});

  @override
  State<SignInNotices> createState() => _SignInNoticesState();
}

class _SignInNoticesState extends State<SignInNotices> {
  @override
  void initState() {
    super.initState();
    widget.notice.addListener(_show);
    // one that came before this was built
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  @override
  void dispose() {
    widget.notice.removeListener(_show);
    super.dispose();
  }

  void _show() {
    final SignInOutcome? outcome = widget.notice.value;
    if (outcome == null || !mounted) return;
    widget.notice.value = null;
    context.showSnackBar(widget.message(outcome));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
