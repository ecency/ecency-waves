import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves/core/utilities/progress_dialog.dart';

void main() {
  Future<BuildContext> screen(WidgetTester tester) async {
    late BuildContext screenContext;
    await tester.pumpWidget(MaterialApp(
      home: const Scaffold(body: Text('home')),
      routes: {
        '/notifications': (_) => Scaffold(body: Builder(builder: (c) {
              screenContext = c;
              return const Text('notifications');
            })),
      },
    ));
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed('/notifications');
    await tester.pumpAndSettle();
    return screenContext;
  }

  testWidgets('dismiss closes the spinner and nothing else', (tester) async {
    final BuildContext context = await screen(tester);
    final ProgressDialog dialog = ProgressDialog.show(context);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    dialog.dismiss();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('notifications'), findsOneWidget);
  });

  testWidgets('a spinner already closed by the back button: dismiss leaves the screen open', (tester) async {
    final BuildContext context = await screen(tester);
    final ProgressDialog dialog = ProgressDialog.show(context);
    await tester.pump();
    // Android back closes a dialog even when barrierDismissible is false
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    dialog.dismiss();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('notifications'), findsOneWidget, reason: 'the screen under the spinner must stay');
  });

  testWidgets('a screen opened above the spinner stays; only the spinner goes', (tester) async {
    final BuildContext context = await screen(tester);
    final ProgressDialog dialog = ProgressDialog.show(context);
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('above'))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    dialog.dismiss();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('above'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);
  });

  testWidgets('dismiss after the screen and the spinner are gone does not throw', (tester) async {
    final BuildContext context = await screen(tester);
    final ProgressDialog dialog = ProgressDialog.show(context);
    await tester.pump();
    // a different root: the whole app, its navigator and the spinner are gone
    await tester.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: Text('elsewhere')));
    await tester.pumpAndSettle();
    dialog.dismiss();
    expect(tester.takeException(), isNull);
  });
}
