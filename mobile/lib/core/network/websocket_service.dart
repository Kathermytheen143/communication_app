import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

enum WsConnectionState { disconnected, connecting, connected, reconnecting }

class RoomWebSocketClient {
  final String wsBaseUrl;
  final String roomId;
  final String token;

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _retryCount = 0;
  static const int _maxRetries = 6;
  bool _manuallyClosed = false;

  final _eventController = StreamController<Map<String, dynamic>>.broadcast();
  final _stateController = StreamController<WsConnectionState>.broadcast();

  Stream<Map<String, dynamic>> get events => _eventController.stream;
  Stream<WsConnectionState> get connectionState => _stateController.stream;

  RoomWebSocketClient({
    required this.wsBaseUrl,
    required this.roomId,
    required this.token,
  });

  void connect() {
    _manuallyClosed = false;
    _openSocket();
  }

  void _openSocket() {
    if (_manuallyClosed) return;
    _stateController.add(
      _retryCount == 0 ? WsConnectionState.connecting : WsConnectionState.reconnecting,
    );

    final uri = Uri.parse('$wsBaseUrl/ws/rooms/$roomId?token=$token');
    try {
      _channel = WebSocketChannel.connect(uri);
      _stateController.add(WsConnectionState.connected);
      _retryCount = 0;

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        send({'event': 'ping'});
      });

      _subscription = _channel!.stream.listen(
        (raw) {
          try {
            final decoded = jsonDecode(raw as String);
            if (decoded is Map<String, dynamic>) {
              _eventController.add(decoded);
            }
          } catch (_) {}
        },
        onError: (_) => _scheduleReconnect(),
        onDone: () => _scheduleReconnect(),
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _pingTimer?.cancel();
    _subscription?.cancel();
    if (_manuallyClosed) {
      _stateController.add(WsConnectionState.disconnected);
      return;
    }
    if (_retryCount >= _maxRetries) {
      _stateController.add(WsConnectionState.disconnected);
      return;
    }
    _retryCount++;
    final delay = Duration(seconds: (_retryCount * 2).clamp(2, 15));
    _stateController.add(WsConnectionState.reconnecting);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, _openSocket);
  }

  void send(Map<String, dynamic> payload) {
    try {
      _channel?.sink.add(jsonEncode(payload));
    } catch (_) {}
  }

  void sendTyping(bool isTyping) {
    send({'event': 'typing', 'is_typing': isTyping});
  }

  void dispose() {
    _manuallyClosed = true;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
    _eventController.close();
    _stateController.close();
  }
}
