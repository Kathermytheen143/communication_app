import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:private_connect/features/screen_sharing/presentation/screen_share_pip_view.dart';
import 'package:private_connect/features/video_call/presentation/livekit_call_controller.dart';

class VideoCallView extends ConsumerStatefulWidget {
  final String roomId;
  final String? autoCallAction; // audio | video | screen
  final VoidCallback onOpenChat;

  const VideoCallView({
    super.key,
    required this.roomId,
    this.autoCallAction,
    required this.onOpenChat,
  });

  @override
  ConsumerState<VideoCallView> createState() => _VideoCallViewState();
}

class _VideoCallViewState extends ConsumerState<VideoCallView> {
  bool _isFullscreen = false;
  bool _autoActionTriggered = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoCallAction != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runAutoAction());
    }
  }

  Future<void> _runAutoAction() async {
    if (_autoActionTriggered || !mounted) return;
    _autoActionTriggered = true;
    final controller = ref.read(livekitCallProvider(widget.roomId).notifier);
    final action = widget.autoCallAction;

    if (action == 'audio') {
      await controller.joinCall(startWithVideo: false);
    } else if (action == 'video') {
      await controller.joinCall(startWithVideo: true);
    } else if (action == 'screen') {
      await controller.joinCall(startWithVideo: true);
      if (mounted && ref.read(livekitCallProvider(widget.roomId)).isConnected) {
        await controller.toggleScreenShare();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final callState = ref.watch(livekitCallProvider(widget.roomId));
    final controller = ref.read(livekitCallProvider(widget.roomId).notifier);
    final colorScheme = Theme.of(context).colorScheme;

    if (!callState.isConnected && !callState.isConnecting) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Icon(Icons.videocam_rounded, size: 40, color: colorScheme.primary),
              ),
              const SizedBox(height: 18),
              Text(
                'Ready to join the call?',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Audio, HD video, and simultaneous screen sharing with face camera.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
              if (callState.error != null) ...[
                const SizedBox(height: 14),
                Text(
                  callState.error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colorScheme.error, fontSize: 13),
                ),
              ],
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => controller.joinCall(startWithVideo: true),
                    icon: const Icon(Icons.videocam),
                    label: const Text('Join Video Call'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => controller.joinCall(startWithVideo: false),
                    icon: const Icon(Icons.call),
                    label: const Text('Voice Only'),
                  ),
                  if (callState.isPermissionPermanentlyDenied)
                    OutlinedButton.icon(
                      onPressed: openAppSettings,
                      icon: const Icon(Icons.settings),
                      label: const Text('Open App Settings'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (callState.isConnecting) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('Connecting to WebRTC media server...'),
          ],
        ),
      );
    }

    final sharers = callState.activeScreenSharers;

    return Column(
      children: [
        if (callState.isReconnecting)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6),
            color: colorScheme.tertiaryContainer,
            child: Text(
              'Reconnecting media stream...',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colorScheme.onTertiaryContainer),
            ),
          ),
        if (callState.error != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: colorScheme.errorContainer,
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: colorScheme.onErrorContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    callState.error!,
                    style: TextStyle(fontSize: 12, color: colorScheme.onErrorContainer),
                  ),
                ),
                if (callState.isPermissionPermanentlyDenied)
                  TextButton(
                    onPressed: openAppSettings,
                    child: const Text('Settings'),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close, size: 16, color: colorScheme.onErrorContainer),
                  onPressed: controller.clearError,
                ),
              ],
            ),
          ),
        if (!_isFullscreen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.circle, size: 10, color: Color(0xFF22C55E)),
                    const SizedBox(width: 6),
                    Text(
                      '${callState.participants.length} in call',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                if (sharers.isNotEmpty)
                  Chip(
                    avatar: const Icon(Icons.screen_share, size: 16),
                    label: Text(
                      sharers.length > 1
                          ? '${sharers.length} Screens + Face Cam Active'
                          : 'Screen + Face Cam Active',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        Expanded(
          child: sharers.isNotEmpty
              ? ScreenSharePipView(
                  sharers: sharers,
                  isFullscreen: _isFullscreen,
                  onToggleFullscreen: () => setState(() => _isFullscreen = !_isFullscreen),
                )
              : _ParticipantGrid(participants: callState.participants),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: const Color(0xFF121826),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _CallControlBtn(
                  icon: callState.isMicEnabled ? Icons.mic : Icons.mic_off,
                  label: callState.isMicEnabled ? 'Mute' : 'Unmute',
                  active: callState.isMicEnabled,
                  onPressed: controller.toggleMicrophone,
                ),
                _CallControlBtn(
                  icon: callState.isCameraEnabled ? Icons.videocam : Icons.videocam_off,
                  label: 'Camera',
                  active: callState.isCameraEnabled,
                  onPressed: controller.toggleCamera,
                ),
                _CallControlBtn(
                  icon: Icons.cameraswitch_outlined,
                  label: 'Flip',
                  active: true,
                  onPressed: controller.switchCamera,
                ),
                _CallControlBtn(
                  icon: callState.isScreenSharing
                      ? Icons.stop_screen_share
                      : Icons.screen_share_outlined,
                  label: callState.isScreenSharing ? 'Stop' : 'Share',
                  active: callState.isScreenSharing,
                  highlightColor: colorScheme.secondary,
                  onPressed: controller.toggleScreenShare,
                ),
                _CallControlBtn(
                  icon: callState.isSpeakerOn ? Icons.volume_up : Icons.hearing,
                  label: 'Speaker',
                  active: callState.isSpeakerOn,
                  onPressed: controller.toggleSpeaker,
                ),
                _CallControlBtn(
                  icon: Icons.chat_bubble_outline,
                  label: 'Chat',
                  active: true,
                  onPressed: widget.onOpenChat,
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Colors.redAccent),
                  tooltip: 'End Call',
                  icon: const Icon(Icons.call_end, color: Colors.white),
                  onPressed: controller.leaveCall,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ParticipantGrid extends StatelessWidget {
  final List<CallParticipantTrack> participants;

  const _ParticipantGrid({required this.participants});

  @override
  Widget build(BuildContext context) {
    if (participants.isEmpty) {
      return const Center(child: Text('Waiting for participants...'));
    }

    final count = participants.length;
    final crossAxisCount = count == 1 ? 1 : 2;

    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: count == 1 ? 0.72 : 0.78,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        final item = participants[index];
        final colorScheme = Theme.of(context).colorScheme;
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFF171E30),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: item.isSpeaking
                  ? colorScheme.secondary
                  : Colors.white.withValues(alpha: 0.08),
              width: item.isSpeaking ? 2.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.cameraTrack != null && item.isCameraEnabled)
                VideoTrackRenderer(
                  item.cameraTrack!,
                  fit: VideoViewFit.cover,
                )
              else
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 30,
                        child: Text(
                          item.participant.name.isNotEmpty
                              ? item.participant.name[0].toUpperCase()
                              : '?',
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Camera Off',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          item.participant.name.isNotEmpty
                              ? item.participant.name
                              : item.participant.identity,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        item.isMicEnabled ? Icons.mic : Icons.mic_off,
                        size: 14,
                        color: item.isMicEnabled ? Colors.white : Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CallControlBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color? highlightColor;
  final VoidCallback onPressed;

  const _CallControlBtn({
    required this.icon,
    required this.label,
    required this.active,
    this.highlightColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final bg = highlightColor != null && active
        ? highlightColor!.withValues(alpha: 0.25)
        : (active ? Colors.white.withValues(alpha: 0.12) : Colors.redAccent.withValues(alpha: 0.22));
    final fg = highlightColor != null && active
        ? highlightColor!
        : (active ? Colors.white : Colors.redAccent);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          style: IconButton.styleFrom(backgroundColor: bg, foregroundColor: fg),
          icon: Icon(icon, size: 20),
          onPressed: onPressed,
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ],
    );
  }
}
