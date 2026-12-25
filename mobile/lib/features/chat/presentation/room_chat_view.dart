import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:private_connect/core/network/websocket_service.dart';
import 'package:private_connect/core/widgets/user_avatar.dart';
import 'package:private_connect/features/authentication/presentation/auth_provider.dart';
import 'package:private_connect/features/chat/data/chat_repository.dart';
import 'package:private_connect/features/chat/domain/message_model.dart';

class RoomChatView extends ConsumerStatefulWidget {
  final String roomId;
  final RoomWebSocketClient? wsClient;
  final WsConnectionState wsState;

  const RoomChatView({
    super.key,
    required this.roomId,
    required this.wsClient,
    required this.wsState,
  });

  @override
  ConsumerState<RoomChatView> createState() => _RoomChatViewState();
}

class _RoomChatViewState extends ConsumerState<RoomChatView> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final List<MessageModel> _messages = [];
  final Map<String, String> _typingUsers = {};
  StreamSubscription? _wsSub;
  Timer? _typingDebounce;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _subscribeWs();
  }

  @override
  void didUpdateWidget(covariant RoomChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wsClient != widget.wsClient) {
      _wsSub?.cancel();
      _subscribeWs();
    }
  }

  void _subscribeWs() {
    _wsSub = widget.wsClient?.events.listen((event) {
      if (!mounted) return;
      final type = event['event'] as String?;
      if (type == 'new_message') {
        final data = event['data'] as Map<String, dynamic>?;
        if (data != null) {
          final incoming = MessageModel.fromJson(data);
          if (!_messages.any((m) => m.id == incoming.id)) {
            setState(() => _messages.add(incoming));
            _scrollToBottom();
          }
        }
      } else if (type == 'typing') {
        final data = event['data'] as Map<String, dynamic>? ?? {};
        final uid = data['user_id'] as String?;
        final name = data['display_name'] as String? ?? 'Someone';
        final isTyping = data['is_typing'] as bool? ?? false;
        if (uid != null) {
          setState(() {
            if (isTyping) {
              _typingUsers[uid] = name;
            } else {
              _typingUsers.remove(uid);
            }
          });
        }
      }
    });
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(chatRepositoryProvider).fetchMessages(widget.roomId);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(list);
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onTextChanged(String val) {
    widget.wsClient?.sendTyping(val.trim().isNotEmpty);
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      widget.wsClient?.sendTyping(false);
    });
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _sending) return;

    _textController.clear();
    widget.wsClient?.sendTyping(false);

    if (widget.wsClient != null && widget.wsState == WsConnectionState.connected) {
      widget.wsClient!.send({'event': 'send_message', 'message': text});
      return;
    }

    // Fallback to REST if WebSocket is momentarily reconnecting
    setState(() => _sending = true);
    try {
      final msg = await ref.read(chatRepositoryProvider).sendMessage(widget.roomId, text);
      if (mounted && !_messages.any((m) => m.id == msg.id)) {
        setState(() => _messages.add(msg));
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _typingDebounce?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(authProvider).user?.id;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        if (widget.wsState != WsConnectionState.connected)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: colorScheme.errorContainer,
            child: Text(
              widget.wsState == WsConnectionState.reconnecting
                  ? 'Reconnecting to real-time chat...'
                  : 'Chat disconnected. Retrying...',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colorScheme.onErrorContainer),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!),
                          const SizedBox(height: 8),
                          TextButton(onPressed: _loadHistory, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : _messages.isEmpty
                      ? Center(
                          child: Text(
                            'No messages yet. Say hello!',
                            style: TextStyle(color: colorScheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final msg = _messages[index];
                            final isMine = msg.senderId == currentUserId;
                            final timeLabel =
                                DateFormat('HH:mm').format(msg.createdAt.toLocal());

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                mainAxisAlignment:
                                    isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (!isMine) ...[
                                    UserAvatar(
                                      displayName: msg.senderDisplayName,
                                      imageUrl: msg.senderProfileImage,
                                      radius: 15,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isMine
                                            ? colorScheme.primary
                                            : colorScheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.only(
                                          topLeft: const Radius.circular(16),
                                          topRight: const Radius.circular(16),
                                          bottomLeft: Radius.circular(isMine ? 16 : 4),
                                          bottomRight: Radius.circular(isMine ? 4 : 16),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (!isMine)
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 3),
                                              child: Text(
                                                msg.senderDisplayName,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: colorScheme.primary,
                                                ),
                                              ),
                                            ),
                                          Text(
                                            msg.message,
                                            style: TextStyle(
                                              color: isMine
                                                  ? colorScheme.onPrimary
                                                  : colorScheme.onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                timeLabel,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: isMine
                                                      ? colorScheme.onPrimary.withValues(alpha: 0.75)
                                                      : colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                              if (isMine) ...[
                                                const SizedBox(width: 4),
                                                Icon(
                                                  Icons.done_all,
                                                  size: 13,
                                                  color: colorScheme.onPrimary
                                                      .withValues(alpha: 0.8),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
        if (_typingUsers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_typingUsers.values.join(', ')} ${_typingUsers.length == 1 ? 'is' : 'are'} typing...',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.primary,
                      fontStyle: FontStyle.italic,
                    ),
              ),
            ),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    onChanged: _onTextChanged,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Type a message...',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
