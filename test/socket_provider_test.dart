import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves/core/socket/provider/socket_provider.dart';
import 'package:waves/core/utilities/constants/server_constants.dart';
import 'package:waves/core/utilities/enum.dart';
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

/// A HiveAuth server that opens: it says connected, and keeps what the app sends.
class OpenChannel implements WebSocketChannel {
  final StreamController<dynamic> _incoming = StreamController<dynamic>();
  final List<dynamic> sent = [];

  OpenChannel() {
    scheduleMicrotask(() => _incoming.add('{"cmd":"connected","timeout":30}'));
  }

  @override
  Future<void> get ready => Future<void>.value();

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _RecordingSink(sent);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingSink implements WebSocketSink {
  final List<dynamic> sent;
  _RecordingSink(this.sent);

  @override
  void add(dynamic data) => sent.add(data);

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

  test('a request sent while waiting to reconnect connects at once and is delivered, not dropped', () {
    fakeAsync((time) {
      int tries = 0;
      final OpenChannel server = OpenChannel();
      final SocketProvider socket = SocketProvider(
        servers: const ['wss://one.example'],
        connect: (_) => ++tries <= 5 ? FailingChannel() : server,
      );
      // tries at 0, 2, 6, 14 and 30 s fail: the next one is 32 s away
      time.elapse(const Duration(seconds: 31));
      expect(tries, 5);
      socket.sendDataToSocket('{"cmd":"auth_req"}');
      time.elapse(const Duration(seconds: 1));
      expect(tries, 6, reason: 'the send does not wait for the backoff');
      expect(server.sent, ['{"cmd":"auth_req"}']);
    });
  });

  test('a request whose reconnect fails is dropped, never sent minutes later when the server is back', () {
    fakeAsync((time) {
      int tries = 0;
      final OpenChannel server = OpenChannel();
      final SocketProvider socket = SocketProvider(
        servers: const ['wss://one.example'],
        connect: (_) => ++tries <= 6 ? FailingChannel() : server,
      );
      final List<SocketType> events = [];
      socket.stream.listen((e) => events.add(e.type));
      time.elapse(const Duration(seconds: 31));
      socket.sendDataToSocket('{"cmd":"sign_req"}');
      time.elapse(const Duration(minutes: 5));
      expect(tries, greaterThan(6));
      expect(server.sent, isEmpty);
      // the screen waiting for an answer is told, once, instead of loading forever
      expect(events.where((t) => t == SocketType.unreachable), hasLength(1));
    });
  });

  test('a held request whose screen closed is never sent to the next screen\'s connection', () {
    fakeAsync((time) {
      int tries = 0;
      final OpenChannel server = OpenChannel();
      bool failNext = true;
      final SocketProvider socket = SocketProvider(
        servers: const ['wss://one.example'],
        connect: (_) {
          tries++;
          return tries <= 5 || failNext ? FailingChannel() : server;
        },
      );
      time.elapse(const Duration(seconds: 31));
      final Object closedScreen = Object(), openScreen = Object();
      failNext = false;
      socket.sendDataToSocket('{"from":"closed screen"}', owner: closedScreen);
      socket.sendDataToSocket('{"from":"open screen"}', owner: openScreen);
      socket.cancelWaiting(closedScreen);
      time.elapse(const Duration(seconds: 1));
      expect(server.sent, ['{"from":"open screen"}'], reason: 'only the closed screen\'s request goes');
    });
  });
}
