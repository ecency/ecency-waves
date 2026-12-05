import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves/core/services/data_service/mobile_service.dart';

/// The signing page never answers when its scripts did not load (offline at start, a CDN down): the call must fail
/// in time, not leave a spinner forever. A transfer keeps waiting: one that went through slowly and was reported as
/// failed would be paid twice by a retry.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(platform, (call) => Completer<Object?>().future);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(platform, null);
  });

  test('a vote the page never answers fails after a while', () {
    fakeAsync((time) {
      Object? error;
      voteContentFromPlatform('alice', 'bob', 'p', 10000, 'key', null, null).then((_) {}, onError: (Object e) { error = e; });
      time.elapse(const Duration(minutes: 2));
      expect(error, isA<BridgeTimeoutException>());
    });
  });

  test('a follow, a mute, a poll vote and the image proof fail the same way', () {
    fakeAsync((time) {
      final List<Object?> errors = List<Object?>.filled(4, null);
      setFollowStatusFromPlatform('alice', 'bob', true, 'key', null, null).then((_) {}, onError: (Object e) { errors[0] = e; });
      muteUserFromPlatform('alice', 'bob', true, 'key', null, null).then((_) {}, onError: (Object e) { errors[1] = e; });
      castPollVoteFromPlatform('alice', 'poll', [1], 'key', null, null).then((_) {}, onError: (Object e) { errors[2] = e; });
      getImageUploadProofWithPostingKeyFromPlatform('alice', 'key').then((_) {}, onError: (Object e) { errors[3] = e; });
      time.elapse(const Duration(minutes: 2));
      expect(errors, everyElement(isA<BridgeTimeoutException>()));
    });
  });

  test('a transfer keeps waiting for its answer', () {
    fakeAsync((time) {
      Object? error;
      bool done = false;
      transferFromPlatform('alice', 'bob', '1.000', 'HIVE', '', 'key', null, null)
          .then((_) { done = true; }, onError: (Object e) { error = e; });
      time.elapse(const Duration(minutes: 10));
      expect(error, isNull);
      expect(done, isFalse);
    });
  });
}
