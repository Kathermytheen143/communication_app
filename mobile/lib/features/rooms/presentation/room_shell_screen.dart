import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:private_connect/core/config/app_config.dart';
import 'package:private_connect/core/network/websocket_service.dart';
import 'package:private_connect/core/storage/secure_storage_service.dart';
import 'package:private_connect/core/widgets/user_avatar.dart';
import 'package:private_connect/features/authentication/presentation/auth_provider.dart';
import 'package:private_connect/features/chat/presentation/room_chat_view.dart';
import 'package:private_connect/features/rooms/data/room_repository.dart';
import 'package:private_connect/features/rooms/domain/room_model.dart';
import 'package:private_connect/features/rooms/presentation/rooms_provider.dart';
import 'package:private_connect/features/video_call/presentation/livekit_call_controller.dart';
import 'package:private_connect/features/video_call/presentation/video_call_screen.dart';
import 'package:share_plus/share_plus.dart';

class RoomShellScreen extends ConsumerStatefulWidget {
  final String roomId;
  final int initialTab;
  final String? autoCallAction;

  const RoomShellScreen({
    super.key,
    required this.roomId,
    this.initialTab = 0,
    this.autoCallAction,
  });

  @override
  ConsumerState<RoomShellScreen> createState() => _RoomShellScreenState();
}

class _RoomShellScreenState extends ConsumerState<RoomShellScreen> {
  late int _tabIndex;
  RoomWebSocketClient? _wsClient;
  WsConnectionState _wsState = WsConnectionState.disconnected;
  StreamSubscription? _wsStateSub;
  StreamSubscription? _wsEventSub;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 2);
    _initWebSocket();
  }

  Future<void> _initWebSocket() async {
    final token = await ref.read(secureStorageProvider).getToken();
    if (token == null || !mounted) return;
    final wsBaseUrl = ref.read(appConfigProvider).wsBaseUrl;

    final client = RoomWebSocketClient(
      wsBaseUrl: wsBaseUrl,
      roomId: widget.roomId,
      token: token,
    );

    _wsStateSub = client.connectionState.listen((s) {
      if (mounted) setState(() => _wsState = s);
    });

    _wsEventSub = client.events.listen((event) {
      if (!mounted) return;
      final type = event['event'] as String?;
      if (type == 'member_joined' ||
          type == 'member_left' ||
          type == 'room_lock_changed' ||
          type == 'presence') {
        ref.invalidate(roomDetailProvider(widget.roomId));
      } else if (type == 'room_ended') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The room was ended by its owner.')),
        );
        ref.invalidate(myRoomsProvider);
        context.go('/home');
      } else if (type == 'removed_from_room') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You were removed from the room by the owner.')),
        );
        ref.invalidate(myRoomsProvider);
        context.go('/home');
      }
    });

    client.connect();
    setState(() => _wsClient = client);
  }

  @override
  void dispose() {
    _wsStateSub?.cancel();
    _wsEventSub?.cancel();
    _wsClient?.dispose();
    super.dispose();
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Room code $code copied to clipboard')),
    );
  }

  void _shareInvite(RoomModel room) {
    Share.share(
      'Join my Private Connect room "${room.roomName}" using 8-digit code: ${room.roomCode}',
    );
  }

  Future<void> _confirmLeaveOrEnd(RoomModel room, bool isOwner) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isOwner ? 'End Room?' : 'Leave Room?'),
        content: Text(
          isOwner
              ? 'Ending the room will disconnect all participants and invalidate code ${room.roomCode}.'
              : 'You can rejoin later using code ${room.roomCode} if the room is still active.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isOwner ? 'End Room' : 'Leave'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(livekitCallProvider(widget.roomId).notifier).leaveCall();
      if (isOwner) {
        await ref.read(roomRepositoryProvider).endRoom(widget.roomId);
      } else {
        await ref.read(roomRepositoryProvider).leaveRoom(widget.roomId);
      }
      ref.invalidate(myRoomsProvider);
      if (mounted) context.go('/home');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roomAsync = ref.watch(roomDetailProvider(widget.roomId));
    final currentUserId = ref.watch(authProvider).user?.id;
    final callState = ref.watch(livekitCallProvider(widget.roomId));

    return roomAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Room')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(err.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/home'),
                  child: const Text('Back to Home'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (room) {
        final isOwner = room.ownerId == currentUserId;
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(room.roomName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(
                  'Code: ${room.roomCode} • ${room.members.length} online',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Copy 8-Digit Code',
                icon: const Icon(Icons.copy_rounded, size: 20),
                onPressed: () => _copyCode(room.roomCode),
              ),
              IconButton(
                tooltip: 'Share Invitation',
                icon: const Icon(Icons.share_outlined, size: 20),
                onPressed: () => _shareInvite(room),
              ),
              IconButton(
                tooltip: isOwner ? 'End Room' : 'Leave Room',
                icon: Icon(
                  isOwner ? Icons.power_settings_new : Icons.exit_to_app,
                  color: Colors.redAccent,
                ),
                onPressed: () => _confirmLeaveOrEnd(room, isOwner),
              ),
            ],
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              RoomChatView(
                roomId: widget.roomId,
                wsClient: _wsClient,
                wsState: _wsState,
              ),
              VideoCallView(
                roomId: widget.roomId,
                autoCallAction: widget.autoCallAction,
                onOpenChat: () => setState(() => _tabIndex = 0),
              ),
              _ParticipantsTab(
                room: room,
                isOwner: isOwner,
                currentUserId: currentUserId,
                callParticipants: callState.participants,
                onCopyCode: () => _copyCode(room.roomCode),
                onShare: () => _shareInvite(room),
                onToggleLock: () async {
                  await ref.read(roomRepositoryProvider).lockRoom(room.id, !room.isLocked);
                  ref.invalidate(roomDetailProvider(room.id));
                },
                onRemoveMember: (uid) async {
                  await ref.read(roomRepositoryProvider).removeParticipant(room.id, uid);
                  ref.invalidate(roomDetailProvider(room.id));
                },
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline),
                selectedIcon: Icon(Icons.chat_bubble),
                label: 'Chat',
              ),
              NavigationDestination(
                icon: Icon(Icons.videocam_outlined),
                selectedIcon: Icon(Icons.videocam),
                label: 'Call & Share',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_outline),
                selectedIcon: Icon(Icons.people),
                label: 'Room Info',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ParticipantsTab extends StatelessWidget {
  final RoomModel room;
  final bool isOwner;
  final String? currentUserId;
  final List<CallParticipantTrack> callParticipants;
  final VoidCallback onCopyCode;
  final VoidCallback onShare;
  final VoidCallback onToggleLock;
  final Future<void> Function(String userId) onRemoveMember;

  const _ParticipantsTab({
    required this.room,
    required this.isOwner,
    required this.currentUserId,
    required this.callParticipants,
    required this.onCopyCode,
    required this.onShare,
    required this.onToggleLock,
    required this.onRemoveMember,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final created = DateFormat('MMM d, yyyy • HH:mm').format(room.createdAt.toLocal());

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '8-Digit Room Code',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  room.roomCode,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        letterSpacing: 5,
                        fontWeight: FontWeight.w800,
                        color: colorScheme.primary,
                      ),
                ),
                const SizedBox(height: 8),
                Text('Owner: ${room.ownerName} • Created $created',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onCopyCode,
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Copy Code'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onShare,
                        icon: const Icon(Icons.share, size: 18),
                        label: const Text('Invite'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (isOwner) ...[
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              title: const Text('Lock Room'),
              subtitle: const Text('Prevent new users from joining with the code'),
              value: room.isLocked,
              onChanged: (_) => onToggleLock(),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Participants (${room.members.length})',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        ...room.members.map((m) {
          final liveTrack = callParticipants
              .where((p) => p.participant.identity == m.userId)
              .firstOrNull;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: UserAvatar(
                displayName: m.displayName,
                imageUrl: m.profileImage,
                isOnline: m.isOnline,
              ),
              title: Text(
                m.displayName + (m.userId == currentUserId ? ' (You)' : ''),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('@${m.username} • ${m.role}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (liveTrack != null) ...[
                    if (liveTrack.isScreenSharing)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.screen_share, size: 18, color: Color(0xFF00D2B8)),
                      ),
                    if (liveTrack.isCameraEnabled)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.videocam, size: 18),
                      ),
                    Icon(
                      liveTrack.isMicEnabled ? Icons.mic : Icons.mic_off,
                      size: 18,
                      color: liveTrack.isMicEnabled ? null : Colors.redAccent,
                    ),
                  ],
                  if (isOwner && m.userId != currentUserId)
                    IconButton(
                      tooltip: 'Remove participant',
                      icon: const Icon(Icons.person_remove_outlined, color: Colors.redAccent),
                      onPressed: () => onRemoveMember(m.userId),
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
