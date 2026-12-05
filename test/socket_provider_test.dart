import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves/core/socket/provider/socket_provider.dart';
import 'package:waves/core/utilities/constants/server_constants.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A HiveAuth socket that never opens (no network, a host that does not resolve), as web_socket_channel reports it:
/// `ready` fails and the stream ends with the error.
class FailingChannel implements WebSocketChannel {
  final StreamController<dynamic> _incoming = StreamController<dynamic>();
  final Completer<void> _ready = Completer<void>();

  FailingChannel() {
    scheduleMicrotask(() {
      final error = WebSocketChannelException('Failed host lookup');
      _ready.completeError(error);
      _incoming.addError(error);
      _incoming.close();
    });
  }

  @override
  Future<void> get ready => _ready.future;

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _Sink();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sink implements WebSocketSink {
  @override
  void add(dynamic data) {}

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('only live HiveAuth servers are listed', () {
    expect(socketServers, isNot(contains('wss://ha.ecency.com')));
    expect(socketServers, isNotEmpty);
  });

  test('a socket that cannot open is no uncaught error, and retries back off to once a minute', () {
    final List<Object> uncaught = [];
    final List<Uri> attempts = [];
    runZonedGuarded(() {
      fakeAsync((time) {
        SocketProvider(
          servers: const ['wss://one.example', 'wss://two.example'],
          connect: (uri) {
            attempts.add(uri);
            return FailingChannel();
          },
        );
        time.elapse(const Duration(minutes: 10));
      });
    }, (error, _) => uncaught.add(error));
    expect(uncaught, isEmpty, reason: 'a failed connect is handled, never sent to Sentry as a crash');
    // every server is tried in turn
    expect(attempts.map((u) => u.host).take(2), ['one.example', 'two.example']);
    // 2 s apart forever was 300 tries in 10 minutes; backing off to a minute is under 20
    expect(attempts.length, lessThan(20));
    expect(attempts.length, greaterThan(5), reason: 'it keeps trying, only slower');
  });
}
