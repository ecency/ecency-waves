import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:waves/features/auth/pkce/pkce.dart';

/// Where the request was sent: the Ecency app, or HiveSigner's page.
enum SignInSource { ecency, hiveSigner }

/// Where the Ecency app answers: a verified https link (an App Link and a Universal Link for Waves only). The Ecency
/// app sends a code to nothing else, and opens it as a verified link itself.
const String kSignInCallback = 'https://ecency.com/waves-signin';

/// Where HiveSigner's page answers. Its answer is a script redirect, which the systems do not reliably hand to a
/// verified link, so it is the app scheme HiveSigner allows for a PKCE code request (RFC 8252): a code another app
/// takes from it is useless without the verifier, which never leaves Waves.
const String kHiveSignerCallback = 'waves://hivesigner-auth';

/// The HiveSigner app Waves signs in as (the Ecency app's, `pkce_public`: no secret needed).
const String kSignInClientId = 'ecency.app';

const String _tokenEndpoint = 'https://hivesigner.com/api/oauth2/token';

/// An answer arriving later than this is not taken: the request is old enough to have been abandoned.
const Duration kPendingSignInLifetime = Duration(minutes: 15);

/// The one sign-in waiting for its answer. Kept on the device so an answer still lands after the app was closed.
class PendingSignIn {
  final String id;
  final String verifier;
  final SignInSource source;
  final DateTime createdAt;
  final String? username;

  const PendingSignIn(this.id, this.verifier, this.source, this.createdAt, {this.username});

  Map<String, dynamic> toJson() => {
        'id': id,
        'verifier': verifier,
        'source': source.name,
        'createdAt': createdAt.toUtc().toIso8601String(),
        if (username != null) 'username': username,
      };

  static PendingSignIn? fromJson(Map<String, dynamic> json) {
    final Object? id = json['id'], verifier = json['verifier'], source = json['source'], at = json['createdAt'];
    if (id is! String || verifier is! String || source is! String || at is! String) return null;
    final SignInSource? kind = SignInSource.values.where((s) => s.name == source).firstOrNull;
    final DateTime? createdAt = DateTime.tryParse(at);
    if (kind == null || createdAt == null) return null;
    final Object? username = json['username'];
    return PendingSignIn(id, verifier, kind, createdAt, username: username is String ? username : null);
  }
}

abstract class PendingSignInStore {
  Future<PendingSignIn?> read();
  Future<void> write(PendingSignIn pending);
  Future<void> clear();
}

sealed class SignInOutcome {
  const SignInOutcome();
}

/// Not the sign-in callback: some other link.
class SignInNotOurs extends SignInOutcome {
  const SignInNotOurs();
}

/// The callback, but for no request waiting here (another request, an old one, or a repeat).
class SignInIgnored extends SignInOutcome {
  const SignInIgnored();
}

class SignInSucceeded extends SignInOutcome {
  final String username;
  final String token;
  final SignInSource? source;
  final String? requestId;
  const SignInSucceeded(this.username, this.token, {this.source, this.requestId});
}

enum SignInFailure {
  /// The user said no in Ecency.
  cancelled,

  /// Ecency answered with an error ([SignInFailed.detail] is its code).
  ecencyError,

  /// An Ecency version without this sign-in answered with a sign-in proof instead of a code.
  updateEcency,

  /// HiveSigner refused the code, or the code was not made for this request.
  exchangeRefused,

  /// HiveSigner could not be reached.
  network,

  /// The answer and the token name different accounts.
  accountMismatch,

  /// The account was deleted (Waves keeps a list of deleted accounts and signs none of them in).
  accountDeleted,
}

class SignInFailed extends SignInOutcome {
  final SignInFailure reason;
  final String? detail;
  final SignInSource? source;
  final String? requestId;
  const SignInFailed(this.reason, [this.detail, this.source, this.requestId]);
}

/// "Login with Ecency" and "Login with HiveSigner" as one PKCE code flow (ecency-waves#143).
///
/// [start] keeps a verifier on the device and returns the link to open; the answer comes back on the source's
/// callback ([kSignInCallback], [kHiveSignerCallback]), and [handle] checks it belongs to that request and that the
/// code carries its challenge, then
/// exchanges the code at HiveSigner with the verifier and no secret. Neither the Ecency app nor HiveSigner's page
/// ever hands Waves a key, and a code alone is worth nothing to whoever intercepts it.
class WavesSignIn {
  final PendingSignInStore _store;
  final http.Client _client;
  final DateTime Function() _now;
  final Random _random;

  /// How long HiveSigner's token endpoint may take: a stalled answer fails as network instead of holding every later
  /// answer (they are taken one at a time).
  final Duration _exchangeDeadline;

  /// The waiting request is read, checked and cleared, or written, one at a time: an answer to an old request never
  /// clears a new one written meanwhile.
  Future<void> _storeLock = Future<void>.value();

  Future<T> _locked<T>(Future<T> Function() body) {
    final Future<T> result = _storeLock.then((_) => body());
    _storeLock = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  WavesSignIn({required PendingSignInStore store, required http.Client client, DateTime Function()? now, Random? random, Duration exchangeDeadline = const Duration(seconds: 30)})
      : _exchangeDeadline = exchangeDeadline,
        _store = store,
        _client = client,
        _now = now ?? DateTime.now,
        _random = random ?? Random.secure();

  /// A new request replaces any one still waiting.
  Future<Uri> start(SignInSource source, {String? username}) async {
    final PkcePair pair = PkcePair.generate(_random);
    final String id = PkcePair.generate(_random).verifier.substring(0, 22);
    final String account = (username ?? '').replaceAll('@', '').trim().toLowerCase();
    // the account asked for is kept: only its token is taken (on iOS any app can claim ecency:// and answer with a
    // code it signed for its own account)
    await _locked(() => _store.write(PendingSignIn(id, pair.verifier, source, _now().toUtc(),
        username: account.isEmpty ? null : account)));
    switch (source) {
      case SignInSource.ecency:
        return Uri(scheme: 'ecency', host: 'auth-request', queryParameters: {
          'client_id': kSignInClientId,
          'redirect_uri': kSignInCallback,
          'code_challenge': pair.challenge,
          'code_challenge_method': 'S256',
          'request_id': id,
          if (account.isNotEmpty) 'username': account,
        });
      case SignInSource.hiveSigner:
        return Uri.https('hivesigner.com', '/oauth2/authorize', {
          'client_id': kSignInClientId,
          'redirect_uri': kHiveSignerCallback,
          'response_type': 'code',
          'scope': 'posting',
          'code_challenge': pair.challenge,
          'code_challenge_method': 'S256',
          'state': id,
        });
    }
  }

  Future<SignInOutcome> handle(Uri uri) async {
    final SignInSource? arrivedOn = callbackOf(uri);
    if (arrivedOn == null) return const SignInNotOurs();
    final Map<String, String> q = uri.queryParameters;
    final String? id = q['request_id'] ?? q['state'];
    final PendingSignIn? pending = await _locked(() async {
      final PendingSignIn? waiting = await _store.read();
      // only on the callback the request named
      if (waiting == null || id == null || id != waiting.id || arrivedOn != waiting.source) return null;
      // one answer per request: a repeat of this link is ignored from here on
      await _store.clear();
      return _now().toUtc().difference(waiting.createdAt) > kPendingSignInLifetime ? null : waiting;
    });
    if (pending == null) return const SignInIgnored();

    final SignInSource source = pending.source;
    final String requestId = pending.id;
    final String? error = q['error'];
    if (q['status'] == 'error' || error != null) {
      return SignInFailed(error == 'user_cancelled' ? SignInFailure.cancelled : SignInFailure.ecencyError, error, source, requestId);
    }
    final String? code = q['code'];
    if (code == null || code.isEmpty) return SignInFailed(SignInFailure.ecencyError, 'invalid_answer', source, requestId);
    // a code made for this request carries its challenge; an Ecency version without this sign-in answers with a
    // sign-in proof instead, which HiveSigner would refuse anyway
    if (_challengeOf(code) != PkcePair.challengeOf(pending.verifier)) {
      return SignInFailed(
          source == SignInSource.ecency && _isProof(code) ? SignInFailure.updateEcency : SignInFailure.exchangeRefused,
          null,
          source,
          requestId);
    }

    final http.Response response;
    try {
      response = await _client
          .post(Uri.parse(_tokenEndpoint), body: {'code': code, 'code_verifier': pending.verifier})
          .timeout(_exchangeDeadline);
    } catch (_) {
      return SignInFailed(SignInFailure.network, null, source, requestId);
    }
    final Map<String, dynamic>? body = _json(response.body);
    final Object? token = body?['access_token'], username = body?['username'];
    if (response.statusCode != 200 || token is! String || token.isEmpty || username is! String || username.isEmpty) {
      final Object? reason = body?['error'];
      return SignInFailed(SignInFailure.exchangeRefused, reason is String ? reason : 'http_${response.statusCode}', source, requestId);
    }
    final String account = username.toLowerCase();
    final String? answered = q['username']?.toLowerCase();
    final String? asked = pending.username;
    if ((asked != null && asked != account) || (answered != null && answered.isNotEmpty && answered != account)) {
      return SignInFailed(SignInFailure.accountMismatch, null, source, requestId);
    }
    return SignInSucceeded(account, token, source: source, requestId: requestId);
  }

  /// The id of the request [start] returned: a screen keeps it and acts only on that request's answer.
  static String? requestIdOf(Uri request) => request.queryParameters['request_id'] ?? request.queryParameters['state'];

  /// Which sign-in callback [uri] is: exactly https://ecency.com/waves-signin (Ecency) or waves://hivesigner-auth
  /// (HiveSigner), with any query; null for every other link.
  static SignInSource? callbackOf(Uri uri) {
    if (uri.hasPort || uri.hasFragment) return null;
    if (uri.scheme == 'https' && uri.host.toLowerCase() == 'ecency.com' && uri.path == '/waves-signin') {
      return SignInSource.ecency;
    }
    if (uri.scheme == 'waves' && uri.host.toLowerCase() == 'hivesigner-auth' && (uri.path.isEmpty || uri.path == '/')) {
      return SignInSource.hiveSigner;
    }
    return null;
  }

  static Map<String, dynamic>? _decodeCode(String code) {
    try {
      final String b64 = code.replaceAll('-', '+').replaceAll('_', '/').replaceAll('.', '=');
      return _json(utf8.decode(base64.decode(base64.normalize(b64))));
    } catch (_) {
      return null;
    }
  }

  static String? _challengeOf(String code) {
    final Object? signed = _decodeCode(code)?['signed_message'];
    if (signed is! Map) return null;
    final Object? challenge = signed['code_challenge'], method = signed['code_challenge_method'];
    return challenge is String && method == 'S256' ? challenge : null;
  }

  static bool _isProof(String code) {
    final Object? signed = _decodeCode(code)?['signed_message'];
    return signed is Map && !signed.containsKey('code_challenge');
  }

  static Map<String, dynamic>? _json(String text) {
    try {
      final Object? value = jsonDecode(text);
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }
}
