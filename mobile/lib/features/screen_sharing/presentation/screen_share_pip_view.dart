import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:private_connect/features/video_call/presentation/livekit_call_controller.dart';

enum PipCorner { topRight, topLeft, bottomRight, bottomLeft }

/// Renders one or more shared screens simultaneously while showing each
/// presenter's live face camera in a PiP window.
class ScreenSharePipView extends StatefulWidget {
  final List<CallParticipantTrack> sharers;
  final bool isFullscreen;
  final VoidCallback onToggleFullscreen;

  const ScreenSharePipView({
    super.key,
    required this.sharers,
    required this.isFullscreen,
    required this.onToggleFullscreen,
  });

  @override
  State<ScreenSharePipView> createState() => _ScreenSharePipViewState();
}

class _ScreenSharePipViewState extends State<ScreenSharePipView> {
  PipCorner _corner = PipCorner.bottomRight;
  bool _isEnlarged = false;
  String? _focusedIdentity;

  void _cycleCorner() {
    setState(() {
      _corner = PipCorner.values[(_corner.index + 1) % PipCorner.values.length];
    });
  }

  Alignment get _alignment {
    switch (_corner) {
      case PipCorner.topLeft:
        return Alignment.topLeft;
      case PipCorner.topRight:
        return Alignment.topRight;
      case PipCorner.bottomLeft:
        return Alignment.bottomLeft;
      case PipCorner.bottomRight:
        return Alignment.bottomRight;
    }
  }

  String _sharerLabel(CallParticipantTrack sharer) {
    final baseName = sharer.participant.name.isNotEmpty
        ? sharer.participant.name
        : sharer.participant.identity;
    if (sharer.participant is LocalParticipant) {
      return '$baseName (You)';
    }
    return baseName;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sharers.isEmpty) {
      return const SizedBox.shrink();
    }

    // If user focused one specific sharer, verify it is still sharing
    final focused = _focusedIdentity == null
        ? null
        : widget.sharers.cast<CallParticipantTrack?>().firstWhere(
              (s) => s?.participant.identity == _focusedIdentity,
              orElse: () => null,
            );

    if (widget.sharers.length == 1 || focused != null) {
      final activeSharer = focused ?? widget.sharers.first;
      return _buildSingleSharerView(
        context,
        activeSharer,
        hasMultipleSharers: widget.sharers.length > 1,
      );
    }

    return _buildMultiSharerSplitView(context, widget.sharers);
  }

  Widget _buildSingleSharerView(
    BuildContext context,
    CallParticipantTrack sharer, {
    required bool hasMultipleSharers,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final pipWidth = _isEnlarged ? 164.0 : 112.0;
    final pipHeight = _isEnlarged ? 220.0 : 152.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Main Shared Screen Track
        Container(
          color: Colors.black,
          child: sharer.screenTrack != null
              ? VideoTrackRenderer(
                  sharer.screenTrack!,
                  fit: VideoViewFit.contain,
                )
              : const Center(
                  child: CircularProgressIndicator(),
                ),
        ),

        // Top-left presenter badge, split-view switcher & fullscreen toggle
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.68),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.screen_share, size: 15, color: colorScheme.secondary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${_sharerLabel(sharer)} is sharing',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasMultipleSharers) ...[
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: 0.72),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => setState(() => _focusedIdentity = null),
                      icon: const Icon(Icons.view_agenda_outlined, size: 16),
                      label: Text('Split (${widget.sharers.length})'),
                    ),
                  ],
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.65),
                      foregroundColor: Colors.white,
                    ),
                    tooltip: widget.isFullscreen ? 'Exit Fullscreen' : 'Fullscreen',
                    icon: Icon(
                      widget.isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                    ),
                    onPressed: widget.onToggleFullscreen,
                  ),
                ],
              ),
            ],
          ),
        ),

        // 2. Floating Face Camera Picture-in-Picture Window
        Align(
          alignment: _alignment,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: GestureDetector(
              onTap: () => setState(() => _isEnlarged = !_isEnlarged),
              onDoubleTap: _cycleCorner,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: pipWidth,
                height: pipHeight,
                decoration: BoxDecoration(
                  color: const Color(0xFF141A29),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: sharer.isSpeaking
                        ? colorScheme.secondary
                        : Colors.white.withValues(alpha: 0.35),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: _buildCameraPipContent(sharer, showMoveBtn: true),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMultiSharerSplitView(
    BuildContext context,
    List<CallParticipantTrack> sharers,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscape = constraints.maxWidth > constraints.maxHeight;
        final panes = sharers
            .map(
              (sharer) => Expanded(
                child: _buildSplitPane(context, sharer),
              ),
            )
            .toList();

        return Stack(
          fit: StackFit.expand,
          children: [
            Container(
              color: const Color(0xFF0B0F19),
              padding: const EdgeInsets.all(6),
              child: isLandscape
                  ? Row(
                      children: [
                        for (int i = 0; i < panes.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          panes[i],
                        ],
                      ],
                    )
                  : Column(
                      children: [
                        for (int i = 0; i < panes.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          panes[i],
                        ],
                      ],
                    ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton.filledTonal(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.65),
                  foregroundColor: Colors.white,
                ),
                tooltip: widget.isFullscreen ? 'Exit Fullscreen' : 'Fullscreen',
                icon: Icon(
                  widget.isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                onPressed: widget.onToggleFullscreen,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSplitPane(BuildContext context, CallParticipantTrack sharer) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: sharer.isSpeaking
              ? colorScheme.secondary
              : Colors.white.withValues(alpha: 0.16),
          width: sharer.isSpeaking ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (sharer.screenTrack != null)
            VideoTrackRenderer(
              sharer.screenTrack!,
              fit: VideoViewFit.contain,
            )
          else
            const Center(child: CircularProgressIndicator()),

          // Presenter badge & focus button
          Positioned(
            top: 8,
            left: 8,
            right: 48,
            child: Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.screen_share, size: 13, color: colorScheme.secondary),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            _sharerLabel(sharer),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => setState(() => _focusedIdentity = sharer.participant.identity),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.open_in_full,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Face camera PiP in bottom-right of each split pane
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(
              width: 78,
              height: 104,
              decoration: BoxDecoration(
                color: const Color(0xFF141A29),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: _buildCameraPipContent(sharer, showMoveBtn: false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraPipContent(
    CallParticipantTrack sharer, {
    required bool showMoveBtn,
  }) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (sharer.cameraTrack != null && sharer.isCameraEnabled)
          VideoTrackRenderer(
            sharer.cameraTrack!,
            fit: VideoViewFit.cover,
          )
        else
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.videocam_off, color: Colors.white70, size: 22),
                const SizedBox(height: 4),
                Text(
                  sharer.participant.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ],
            ),
          ),
        if (showMoveBtn)
          Positioned(
            top: 4,
            right: 4,
            child: InkWell(
              onTap: _cycleCorner,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.open_with,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        Positioned(
          left: 6,
          bottom: 6,
          right: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _sharerLabel(sharer),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
