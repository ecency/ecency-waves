import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The page that signs with the user's posting key loads its libraries from CDNs. Each one is pinned to a version
/// and checked against its hash, so a new release or a changed file on a CDN never runs next to the key.
void main() {
  for (final String page in ['ios/Runner/public/index.html', 'android/app/src/main/assets/index.html', 'web/index.html']) {
    test('$page: every external script is pinned and has an integrity hash', () {
      final String html = File(page).readAsStringSync();
      final List<String> tags = RegExp(r'<script[^>]*\bsrc="https?://[^"]+"[^>]*>', dotAll: true)
          .allMatches(html)
          .map((m) => m.group(0)!)
          .toList();
      expect(tags, isNotEmpty);
      for (final String tag in tags) {
        final String src = RegExp(r'src="([^"]+)"').firstMatch(tag)!.group(1)!;
        expect(src, isNot(contains('@latest')), reason: src);
        expect(src, isNot(contains('bundle.run')), reason: '$src builds its file on request');
        if (src.contains('/npm/')) {
          expect(src, matches(RegExp(r'/npm/(@[^/]+/)?[^/@]+@\d+\.\d+\.\d+/')), reason: '$src names no version');
        }
        expect(tag, matches(RegExp(r'integrity="sha(384|512)-[A-Za-z0-9+/=]+"')), reason: src);
        expect(tag, contains('crossorigin="anonymous"'), reason: src);
      }
    });
  }
}
