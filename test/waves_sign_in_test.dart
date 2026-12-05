import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waves/features/auth/pkce/pkce.dart';
import 'package:waves/features/auth/pkce/sign_in_links.dart';
import 'package:waves/features/auth/pkce/waves_sign_in.dart';

class MemoryStore implements PendingSignInStore {
  PendingSignIn? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<PendingSignIn?> read() async => value;

  @override
  Future<void> write(PendingSignIn pending) async => value = pending;
}

/// As the device's secure storage: a read takes a moment (a platform call), so two answers can overlap.
class SlowStore extends MemoryStore {
  @override
  Future<PendingSignIn?> read() async {
    final PendingSignIn? read = value;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return read;
  }
}

/// A HiveSigner-format code (base64url JSON) carrying [challenge], as HiveSigner and the Ecency app sign it.
String codeFor(String? challenge, {String author = 'alice', String type = 'code'}) {
  final Map<String, dynamic> signed = {
    'type': type,
    'app': 'ecency.app',
    if (challenge != null) 'code_challenge': challenge,
    if (challenge != null) 'code_challenge_method': 'S256',
  };
  final String json = jsonEncode({
    'signed_message': signed,
    'authors': [author],
    'timestamp': 1800000000,
    'signatures': ['1f00'],
  });
  return base64Url.encode(utf8.encode(json)).replaceAll('=', '');
}

void main() {
  late MemoryStore store;
  late List<http.Request> sent;
  late DateTime now;
  late http.Response Function(http.Request) answer;

  WavesSignIn flow() => WavesSignIn(
        store: store,
        client: MockClient((request) async {
          sent.add(request);
          return answer(request);
        }),
        now: () => now,
        random: Random(7),
      );

  setUp(() {
    store = MemoryStore();
    sent = [];
    now = DateTime.utc(2026, 12, 5, 12);
    answer = (_) => http.Response(
          jsonEncode({'access_token': 'token-1', 'username': 'alice', 'expires_in': 604800}),
          200,
          headers: {'content-type': 'application/json'},
        );
  });

  group('PKCE pair', () {
    test('the challenge is the unpadded base64url SHA-256 of the verifier (RFC 7636 appendix B)', () {
      expect(PkcePair.challengeOf('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
          'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
    });

    test('a verifier is 43 to 128 unreserved characters, a fresh one each time', () {
      final PkcePair a = PkcePair.generate(Random.secure());
      final PkcePair b = PkcePair.generate(Random.secure());
      expect(a.verifier, matches(RegExp(r'^[A-Za-z0-9\-._~]{43,128}$')));
      expect(a.verifier, isNot(b.verifier));
      expect(a.challenge, PkcePair.challengeOf(a.verifier));
    });
  });

  group('the request', () {
    test('Ecency gets client ecency.app, the https callback and an S256 challenge of the stored verifier', () async {
      final Uri link = await flow().start(SignInSource.ecency, username: '@Alice ');
      final PendingSignIn pending = store.value!;
      expect(link.scheme, 'ecency');
      expect(link.host, 'auth-request');
      expect(link.queryParameters['client_id'], 'ecency.app');
      expect(link.queryParameters['redirect_uri'], 'https://ecency.com/waves-signin');
      expect(link.queryParameters['code_challenge'], PkcePair.challengeOf(pending.verifier));
      expect(link.queryParameters['code_challenge_method'], 'S256');
      expect(link.queryParameters['request_id'], pending.id);
      expect(link.queryParameters['username'], 'alice');
      expect(Uri.decodeComponent(link.toString()), isNot(contains('waves://')),
          reason: 'no custom scheme callback: only the verified https link');
    });

    test('HiveSigner gets a PKCE code request answered on the app scheme, with the request id as state', () async {
      final Uri link = await flow().start(SignInSource.hiveSigner);
      final PendingSignIn pending = store.value!;
      expect(link.toString(), startsWith('https://hivesigner.com/oauth2/authorize?'));
      expect(link.queryParameters['client_id'], 'ecency.app');
      // HiveSigner answers by a script redirect, which the systems do not reliably hand to a verified link; an app
      // scheme is the native app callback HiveSigner allows for a PKCE code request (RFC 8252): a code taken by
      // another app is useless without the verifier, which never leaves Waves
      expect(link.queryParameters['redirect_uri'], 'waves://hivesigner-auth');
      expect(link.queryParameters['response_type'], 'code');
      expect(link.queryParameters['scope'], 'posting');
      expect(link.queryParameters['code_challenge'], PkcePair.challengeOf(pending.verifier));
      expect(link.queryParameters['code_challenge_method'], 'S256');
      expect(link.queryParameters['state'], pending.id);
    });
  });

  group('the answer', () {
    Future<PendingSignIn> started(SignInSource source) async {
      await flow().start(source);
      return store.value!;
    }

    Uri ecencyAnswer(PendingSignIn p, Map<String, String> q) =>
        Uri.https('ecency.com', '/waves-signin', {...q, 'request_id': p.id});

    test('a code is exchanged with the stored verifier and no client secret, then the account signs in', () async {
      final PendingSignIn p = await started(SignInSource.ecency);
      final SignInOutcome outcome = await flow().handle(ecencyAnswer(p, {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
      }));
      expect(outcome, isA<SignInSucceeded>());
      expect((outcome as SignInSucceeded).username, 'alice');
      expect(outcome.token, 'token-1');
      final http.Request exchange = sent.single;
      expect(exchange.method, 'POST');
      expect(exchange.url.toString(), 'https://hivesigner.com/api/oauth2/token');
      expect(exchange.bodyFields['code_verifier'], p.verifier);
      expect(exchange.bodyFields.containsKey('client_secret'), isFalse);
      expect(exchange.url.queryParameters, isEmpty, reason: 'the code and verifier never go in a URL');
      expect(store.value, isNull, reason: 'a request is answered once');
    });

    Uri hiveSignerAnswer(PendingSignIn p, Map<String, String> q) =>
        Uri(scheme: 'waves', host: 'hivesigner-auth', queryParameters: {...q, 'state': p.id});

    test('HiveSigner answers on the app scheme with code, state and username', () async {
      final PendingSignIn p = await started(SignInSource.hiveSigner);
      final SignInOutcome outcome = await flow().handle(hiveSignerAnswer(p, {
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'username': 'alice',
      }));
      expect(outcome, isA<SignInSucceeded>());
      expect(sent.single.bodyFields['code_verifier'], p.verifier);
    });

    test('an answer on the other sign-in callback than the request used is ignored', () async {
      PendingSignIn p = await started(SignInSource.hiveSigner);
      expect(await flow().handle(Uri.https('ecency.com', '/waves-signin', {
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'state': p.id,
      })), isA<SignInIgnored>());
      p = await started(SignInSource.ecency);
      expect(await flow().handle(Uri(scheme: 'waves', host: 'hivesigner-auth', queryParameters: {
        'status': 'success',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'request_id': p.id,
      })), isA<SignInIgnored>());
      expect(sent, isEmpty);
    });

    test('an answer for another request is ignored and the pending one stays', () async {
      final PendingSignIn p = await started(SignInSource.ecency);
      final SignInOutcome outcome = await flow().handle(Uri.https('ecency.com', '/waves-signin', {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'request_id': 'someone-else',
      }));
      expect(outcome, isA<SignInIgnored>());
      expect(sent, isEmpty);
      expect(store.value, isNotNull);
    });

    test('an answer with no request waiting is ignored', () async {
      final SignInOutcome outcome = await flow().handle(Uri.https('ecency.com', '/waves-signin', {
        'code': codeFor('E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM'),
        'request_id': 'x',
      }));
      expect(outcome, isA<SignInIgnored>());
      expect(sent, isEmpty);
    });

    test('a request older than 15 minutes is no longer answered', () async {
      final PendingSignIn p = await started(SignInSource.ecency);
      now = now.add(const Duration(minutes: 16));
      final SignInOutcome outcome = await flow().handle(ecencyAnswer(p, {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
      }));
      expect(outcome, isA<SignInIgnored>());
      expect(sent, isEmpty);
    });

    test('a refused exchange (invalid_grant) fails and signs no one in', () async {
      answer = (_) => http.Response(jsonEncode({'error': 'invalid_grant'}), 401);
      final PendingSignIn p = await started(SignInSource.ecency);
      final SignInOutcome outcome = await flow().handle(ecencyAnswer(p, {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
      }));
      expect(outcome, isA<SignInFailed>());
      expect((outcome as SignInFailed).reason, SignInFailure.exchangeRefused);
      expect(outcome.detail, 'invalid_grant');
    });

    test('a network failure during the exchange fails as network', () async {
      final PendingSignIn p = await started(SignInSource.ecency);
      final WavesSignIn offline = WavesSignIn(
        store: store,
        client: MockClient((_) async => throw const SocketException('offline')),
        now: () => now,
      );
      final SignInOutcome outcome = await offline.handle(ecencyAnswer(p, {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
      }));
      expect((outcome as SignInFailed).reason, SignInFailure.network);
    });

    test('an error from Ecency is reported with its code; user_cancelled is a cancel', () async {
      PendingSignIn p = await started(SignInSource.ecency);
      SignInOutcome outcome = await flow().handle(ecencyAnswer(p, {'status': 'error', 'error': 'authority_too_low'}));
      expect((outcome as SignInFailed).reason, SignInFailure.ecencyError);
      expect(outcome.detail, 'authority_too_low');
      p = await started(SignInSource.ecency);
      outcome = await flow().handle(ecencyAnswer(p, {'status': 'error', 'error': 'user_cancelled'}));
      expect((outcome as SignInFailed).reason, SignInFailure.cancelled);
      expect(sent, isEmpty);
    });

    test('an older Ecency answering with a sign-in proof is told to update, and nothing is exchanged', () async {
      final PendingSignIn p = await started(SignInSource.ecency);
      final SignInOutcome outcome = await flow().handle(ecencyAnswer(p, {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(null, type: 'login'),
      }));
      expect((outcome as SignInFailed).reason, SignInFailure.updateEcency);
      expect(sent, isEmpty);
    });

    test('a code bound to another challenge is never exchanged', () async {
      final PendingSignIn p = await started(SignInSource.hiveSigner);
      final SignInOutcome outcome = await flow().handle(hiveSignerAnswer(p, {
        'code': codeFor('E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM'),
      }));
      expect((outcome as SignInFailed).reason, SignInFailure.exchangeRefused);
      expect(sent, isEmpty);
    });

    test('with a username asked for, a token for another account is refused, whatever the answer says', () async {
      // on iOS any app can claim ecency://, see the challenge and answer with a code it signed for its own account
      answer = (_) => http.Response(jsonEncode({'access_token': 'token-x', 'username': 'mallory'}), 200);
      await flow().start(SignInSource.ecency, username: 'alice');
      final PendingSignIn p = store.value!;
      final SignInOutcome outcome = await flow().handle(Uri.https('ecency.com', '/waves-signin', {
        'status': 'success',
        'code': codeFor(PkcePair.challengeOf(p.verifier), author: 'mallory'),
        'request_id': p.id,
      }));
      expect((outcome as SignInFailed).reason, SignInFailure.accountMismatch);
    });

    test('each outcome names the sign-in it answers', () async {
      PendingSignIn p = await started(SignInSource.hiveSigner);
      SignInOutcome outcome = await flow().handle(hiveSignerAnswer(p, {
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
      }));
      expect((outcome as SignInSucceeded).source, SignInSource.hiveSigner);
      p = await started(SignInSource.ecency);
      outcome = await flow().handle(ecencyAnswer(p, {'status': 'error', 'error': 'user_cancelled'}));
      expect((outcome as SignInFailed).source, SignInSource.ecency);
    });

    test('a code in HiveSigner padded form (dots for padding) is read', () async {
      final PendingSignIn p = await started(SignInSource.hiveSigner);
      String code = codeFor(PkcePair.challengeOf(p.verifier));
      while (code.length % 4 != 0) {
        code += '.';
      }
      expect(code, contains('.'), reason: 'the case needs padding');
      expect(await flow().handle(hiveSignerAnswer(p, {'code': code})), isA<SignInSucceeded>());
    });

    test('the waiting request, with the account asked for, survives the app being closed', () {
      final PendingSignIn p = PendingSignIn('id-1', 'verifier', SignInSource.ecency, now, username: 'alice');
      final PendingSignIn back = PendingSignIn.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>)!;
      expect([back.id, back.verifier, back.source, back.createdAt, back.username],
          [p.id, p.verifier, p.source, p.createdAt, 'alice']);
    });

    test('an answer naming another account than the token is refused', () async {
      final PendingSignIn p = await started(SignInSource.ecency);
      final SignInOutcome outcome = await flow().handle(ecencyAnswer(p, {
        'status': 'success',
        'username': 'bob',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
      }));
      expect((outcome as SignInFailed).reason, SignInFailure.accountMismatch);
    });

    test('other links are not sign-in answers', () async {
      await started(SignInSource.ecency);
      for (final String other in [
        'https://ecency.com/waves-signin/extra?code=x',
        'https://evil.example/waves-signin?code=x',
        'http://ecency.com/waves-signin?code=x',
        'waves://ecency-login?status=success',
        'waves://hivesigner-auth/extra?code=x',
        'waves://transfer?request_id=x',
        'https://ecency.com/@alice',
      ]) {
        expect(await flow().handle(Uri.parse(other)), isA<SignInNotOurs>(), reason: other);
      }
      expect(store.value, isNotNull);
    });
  });

  group('the app-wide link handler', () {
    test('the same answer delivered twice is exchanged once and reported once', () async {
      store = SlowStore();
      final StreamController<Uri> links = StreamController<Uri>();
      final List<String> saved = [];
      final SignInLinks handler = SignInLinks(
        flow: flow(),
        saveLogin: (username, token) async {
          saved.add(username);
          return true;
        },
        links: () => links.stream,
      );
      final List<SignInOutcome> outcomes = [];
      handler.outcomes.listen(outcomes.add);
      await handler.start();
      await flow().start(SignInSource.ecency);
      final PendingSignIn p = store.value!;
      final Uri answer = Uri.https('ecency.com', '/waves-signin', {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'request_id': p.id,
      });
      links
        ..add(answer)
        ..add(answer);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sent, hasLength(1));
      expect(saved, ['alice']);
      expect(outcomes, hasLength(1));
      expect(outcomes.single, isA<SignInSucceeded>());
      expect(handler.notice.value, same(outcomes.single), reason: 'the root toast is told too');
    });

    test('a deleted account is not signed in', () async {
      final StreamController<Uri> links = StreamController<Uri>();
      final SignInLinks handler = SignInLinks(
        flow: flow(),
        saveLogin: (_, __) async => false,
        links: () => links.stream,
      );
      final List<SignInOutcome> outcomes = [];
      handler.outcomes.listen(outcomes.add);
      await handler.start();
      await flow().start(SignInSource.ecency);
      final PendingSignIn p = store.value!;
      links.add(Uri.https('ecency.com', '/waves-signin', {
        'status': 'success',
        'username': 'alice',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'request_id': p.id,
      }));
      await pumpEventQueue();
      expect((outcomes.single as SignInFailed).reason, SignInFailure.accountDeleted);
      expect((outcomes.single as SignInFailed).source, SignInSource.ecency, reason: 'the screen that asked closes');
    });
  });

  group('requests and answers that overlap', () {
    test('a stalled token exchange fails as network after a deadline, so later answers are not blocked', () async {
      final PendingSignIn p = await () async {
        await flow().start(SignInSource.ecency);
        return store.value!;
      }();
      final WavesSignIn stalled = WavesSignIn(
        store: store,
        client: MockClient((_) => Completer<http.Response>().future),
        now: () => now,
        exchangeDeadline: const Duration(milliseconds: 50),
      );
      final SignInOutcome outcome = await stalled.handle(Uri.https('ecency.com', '/waves-signin', {
        'status': 'success',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'request_id': p.id,
      }));
      expect((outcome as SignInFailed).reason, SignInFailure.network);
    });

    test('a new request started while an older answer is being checked is not cleared by it', () async {
      store = SlowStore();
      final WavesSignIn signIn = flow();
      await signIn.start(SignInSource.ecency);
      final PendingSignIn a = store.value!;
      final Future<SignInOutcome> answerA = signIn.handle(Uri.https('ecency.com', '/waves-signin', {
        'status': 'error',
        'error': 'user_cancelled',
        'request_id': a.id,
      }));
      final Future<Uri> startB = signIn.start(SignInSource.hiveSigner);
      await Future.wait([answerA, startB]);
      expect(store.value, isNotNull);
      expect(store.value!.source, SignInSource.hiveSigner, reason: 'B is still waiting for its answer');
    });

    test('each outcome names its request, and requestIdOf reads it from the link start made (the screens match the two)', () async {
      await flow().start(SignInSource.ecency);
      final PendingSignIn p = store.value!;
      final SignInOutcome ok = await flow().handle(Uri.https('ecency.com', '/waves-signin', {
        'status': 'success',
        'code': codeFor(PkcePair.challengeOf(p.verifier)),
        'request_id': p.id,
      }));
      expect((ok as SignInSucceeded).requestId, p.id);
      await flow().start(SignInSource.ecency);
      final PendingSignIn q = store.value!;
      final SignInOutcome no = await flow().handle(
          Uri.https('ecency.com', '/waves-signin', {'status': 'error', 'error': 'user_cancelled', 'request_id': q.id}));
      expect((no as SignInFailed).requestId, q.id);
      expect(WavesSignIn.requestIdOf(await flow().start(SignInSource.hiveSigner)), store.value!.id);
      expect(WavesSignIn.requestIdOf(await flow().start(SignInSource.ecency)), store.value!.id);
    });
  });

  test('a message not translated yet shows in English, never as its key (Crowdin fills the others later)', () {
    expect(File('lib/main.dart').readAsStringSync(), contains('useFallbackTranslations: true'));
  });

  group('the callback is a verified link on both platforms', () {
    test('Android opens https://ecency.com/waves-signin with autoVerify; the Ecency custom scheme callback is gone', () {
      final String manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final RegExpMatch? filter = RegExp(
        r'<intent-filter[^>]*android:autoVerify="true"[^>]*>(.*?)</intent-filter>',
        dotAll: true,
      ).firstMatch(manifest);
      expect(filter, isNotNull);
      final String body = filter!.group(1)!;
      expect(body, contains('android:scheme="https"'));
      expect(body, contains('android:host="ecency.com"'));
      expect(body, contains('android:path="/waves-signin"'));
      expect(manifest, contains('android:host="hivesigner-auth"'));
      expect(manifest, isNot(contains('ecency-login')));
    });

    test('iOS lists ecency.com among its associated domains, for every build configuration', () {
      final String entitlements = File('ios/Runner/Runner.entitlements').readAsStringSync();
      expect(entitlements, contains('com.apple.developer.associated-domains'));
      expect(entitlements, contains('<string>applinks:ecency.com</string>'));
      final String project = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      expect(RegExp('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;').allMatches(project).length, 3);
    });

    test('Flutter deep linking is off, so only the app handles the link (app_links)', () {
      final String manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, matches(RegExp(r'android:name="flutter_deeplinking_enabled"\s*android:value="false"')));
      final String plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, matches(RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<false/>')));
    });
  });
}
