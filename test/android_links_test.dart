import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android opens waves://transfer, where Ecency answers a tip (the upvote dialog listens for it)', () {
    final String manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final Iterable<String> filters = RegExp(r'<intent-filter[^>]*>(.*?)</intent-filter>', dotAll: true)
        .allMatches(manifest)
        .map((m) => m.group(1)!);
    expect(
      filters.any((f) =>
          f.contains('android.intent.action.VIEW') &&
          f.contains('android.intent.category.BROWSABLE') &&
          RegExp(r'android:host="transfer"').hasMatch(f) &&
          RegExp(r'android:scheme="waves"').hasMatch(f)),
      isTrue,
    );
  });

  test('Flutter deep linking is off: links go to app_links only, never to the router (it has no route for them)', () {
    final String manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, matches(RegExp(r'android:name="flutter_deeplinking_enabled"\s*android:value="false"')));
    final String plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, matches(RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<false/>')));
  });
}
