import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:waves/core/socket/models/socket_response.dart';
import 'package:waves/core/utilities/constants/server_constants.dart';
import 'package:waves/core/utilities/enum.dart';
import 'package:waves/core/utilities/save_convert.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class SocketProvider {
  late WebSocketChannel _socket;
  late String _connectedServer;
  int timeOutValue = 30;

  final _controller = StreamController<SocketResponse>.broadcast();
  Stream<SocketResponse> get stream => _controller.stream;

  final List<String> _servers;
  final WebSocketChannel Function(Uri) _connect;

  SocketProvider({List<String>? servers, WebSocketChannel Function(Uri)? connect})
      : _servers = servers ?? socketServers,
        _connect = connect ?? WebSocketChannel.connect {
    _initializeSocket();
  }

  String get connectedServer => _connectedServer;

  /// Failed connections since the last one that worked: the wait before the next try grows with it.
  int _failures = 0;
  int _serverIndex = 0;
  bool _disposed = false;
  Timer? _retry;

  void _initializeSocket() {
    final String server = _normalizeServerUrl(_servers[_serverIndex % _servers.length]);
    _connectedServer = server;
    try {
      _socket = _connect(Uri.parse(server));
    } catch (_) {
      _scheduleReconnect();
      return;
    }
    // web_socket_channel reports a connection that never opened (offline, a host that does not resolve) on `ready`
    // as well as on the stream: read here, so it is never an uncaught error; the stream's error retries
    _socket.ready.then((_) {}, onError: (Object _) {});
    _socket.stream.listen((message) {
      var map = json.decode(message) as Map<String, dynamic>;
      var command = map['cmd'] as String?;
      if (command != null && command.isNotEmpty) {
        switch (command) {
          case "connected":
            _failures = 0;
            timeOutValue = map['timeout'] as int? ?? 30;
            _controller.add(SocketResponse(
                type: SocketType.connected,
                value: map['timeout'] as int? ?? 30));
            break;
          case "auth_wait":
            String uid = asString(map, 'uuid');
            _controller
                .add(SocketResponse(type: SocketType.authWait, value: uid));
            break;
          case "auth_ack":
            String encryptedData = map['data'] as String? ?? '';
            _controller.add(
                SocketResponse(type: SocketType.authAck, value: encryptedData));
            break;
          case "auth_nack":
            _controller
                .add(SocketResponse(type: SocketType.authNack, value: null));
            break;
          case "sign_wait":
            String uid = asString(map, 'uuid');
            _controller
                .add(SocketResponse(type: SocketType.signWait, value: uid));
            break;
          case "sign_ack":
            _controller
                .add(SocketResponse(type: SocketType.signAck, value: null));
            break;
          case "sign_nack":
            _controller
                .add(SocketResponse(type: SocketType.signNack, value: null));
            break;
          case "sign_err":
            _controller
                .add(SocketResponse(type: SocketType.signErr, value: null));
            break;
        }
      }
    }, onError: (Object _) => _scheduleReconnect(), onDone: _scheduleReconnect, cancelOnError: true);
  }

  String _normalizeServerUrl(String server) {
    if (server.endsWith('/')) {
      return server;
    }
    return '$server/';
  }

  /// The next server, after 2, 4, 8, 16 and 32 seconds, then once a minute: offline, the app no longer tries every
  /// 2 seconds for as long as it runs.
  void _scheduleReconnect() {
    if (_disposed || (_retry?.isActive ?? false)) return;
    final int seconds = min(60, 2 << min(_failures, 5));
    _failures++;
    _serverIndex++;
    _retry = Timer(Duration(seconds: seconds), () {
      try {
        _socket.sink.close();
      } catch (_) {}
      if (!_disposed) _initializeSocket();
    });
  }

  void sendDataToSocket(String jsonString) {
    _socket.sink.add(jsonString);
  }

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    try {
      _socket.sink.close();
    } catch (_) {}
    _controller.close();
  }
}
