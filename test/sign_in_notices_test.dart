import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves/features/auth/pkce/sign_in_links.dart';
import 'package:waves/features/auth/pkce/waves_sign_in.dart';

void main() {
  String words(SignInOutcome o) => o is SignInSucceeded ? 'signed in @${o.username}' : 'failed ${(o as SignInFailed).reason.name}';

  Widget app(ValueNotifier<SignInOutcome?> notice) => MaterialApp(
        builder: (context, child) => SignInNotices(notice: notice, message: words, child: child!),
        home: const Scaffold(body: Text('home')),
      );

  testWidgets('an answer that started the app is shown once the app is up', (tester) async {
    final ValueNotifier<SignInOutcome?> notice = ValueNotifier(const SignInSucceeded('alice', 't', source: SignInSource.ecency));
    await tester.pumpWidget(app(notice));
    await tester.pump();
    expect(find.text('signed in @alice'), findsOneWidget);
    expect(notice.value, isNull, reason: 'shown once');
  });

  testWidgets('a later answer is shown where the user is, once', (tester) async {
    final ValueNotifier<SignInOutcome?> notice = ValueNotifier(null);
    await tester.pumpWidget(app(notice));
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    notice.value = const SignInFailed(SignInFailure.exchangeRefused, 'invalid_grant', SignInSource.hiveSigner);
    await tester.pump();
    expect(find.text('failed exchangeRefused'), findsOneWidget);
    expect(notice.value, isNull);
  });
}
