import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_background/flutter_background.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:private_connect/core/config/app_config.dart';
import 'package:private_connect/features/rooms/data/room_repository.dart';
import 'package:private_connect/features/rooms/domain/room_model.dart';

class CallParticipantTrack {
  final Participant participant;
  final VideoTrack? cameraTrack;
  final VideoTrack? screenTrack;
  final bool isMicEnabled;
  final bool isCameraEnabled;
  final bool isScreenSharing;
  final bool isSpeaking;

  const CallParticipantTrack({
    required this.participant,
    this.cameraTrack,
    this.screenTrack,
    required this.isMicEnabled,
    required this.isCameraEnabled,
    required this.isScreenSharing,
    required this.isSpeaking,
  });
}

class CallState {
  final bool isConnecting;
  final bool isConnected;
  final bool isReconnecting;
  final bool isMicEnabled;
  final bool isCameraEnabled;
  final bool isScreenSharing;
  final bool isSpeakerOn;
  final CameraPosition cameraPosition;
  final String? error;
  final bool isPermissionPermanentlyDenied;
  final List<CallParticipantTrack> participants;
  final List<CallParticipantTrack> activeScreenSharers;

  const CallState({
    this.isConnecting = false,
    this.isConnected = false,
    this.isReconnecting = false,
    this.isMicEnabled = true,
    this.isCameraEnabled = true,
    this.isScreenSharing = false,
    this.isSpeakerOn = true,
    this.cameraPosition = CameraPosition.front,
    this.error,
    this.isPermissionPermanentlyDenied = false,
    this.participants = const [],
    this.activeScreenSharers = const [],
  });

  CallParticipantTrack? get activeScreenSharer =>
      activeScreenSharers.isEmpty ? null : activeScreenSharers.first;

  CallState copyWith({
    bool? isConnecting,
    bool? isConnected,
    bool? isReconnecting,
    bool? isMicEnabled,
    bool? isCameraEnabled,
    bool? isScreenSharing,
    bool? isSpeakerOn,
    CameraPosition? cameraPosition,
    String? error,
    bool clearError = false,
    bool? isPermissionPermanentlyDenied,
    List<CallParticipantTrack>? participants,
    List<CallParticipantTrack>? activeScreenSharers,
  }) {
    return CallState(
      isConnecting: isConnecting ?? this.isConnecting,
      isConnected: isConnected ?? this.isConnected,
      isReconnecting: isReconnecting ?? this.isReconnecting,
      isMicEnabled: isMicEnabled ?? this.isMicEnabled,
      isCameraEnabled: isCameraEnabled ?? this.isCameraEnabled,
      isScreenSharing: isScreenSharing ?? this.isScreenSharing,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      cameraPosition: cameraPosition ?? this.cameraPosition,
      error: clearError ? null : (error ?? this.error),
      isPermissionPermanentlyDenied:
          isPermissionPermanentlyDenied ?? this.isPermissionPermanentlyDenied,
      participants: participants ?? this.participants,
      activeScreenSharers: activeScreenSharers ?? this.activeScreenSharers,
    );
  }
}

class LiveKitCallController extends StateNotifier<CallState> {
  final RoomRepository _roomRepo;
  final String _apiBaseUrl;
  final String roomId;

  Room? _room;
  EventsListener<RoomEvent>? _listener;
  bool _androidBgInitialized = false;

  LiveKitCallController(this._roomRepo, this._apiBaseUrl, this.roomId)
      : super(const CallState());

  String _resolveLiveKitUrl(String rawUrl) {
    final lkUri = Uri.tryParse(rawUrl.trim());
    final apiUri = Uri.tryParse(_apiBaseUrl.trim());
    if (lkUri == null || apiUri == null || apiUri.host.isEmpty) {
      return rawUrl;
    }

    final host = lkUri.host.toLowerCase();
    final isLocalOrPlaceholder = host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '0.0.0.0' ||
        host == 'livekit' ||
        host.endsWith('yourdomain.com');

    if (!isLocalOrPlaceholder) {
      return rawUrl;
    }

    final scheme = lkUri.scheme == 'https' || lkUri.scheme == 'wss'
        ? (apiUri.scheme == 'https' ? 'wss' : 'ws')
        : (lkUri.scheme.isEmpty ? 'ws' : lkUri.scheme);
    final port = lkUri.hasPort ? lkUri.port : 7880;
    return lkUri
        .replace(scheme: scheme, host: apiUri.host, port: port)
        .toString();
  }

  Future<({bool micGranted, bool camGranted})> _ensurePermissions() async {
    final statuses = await [
      Permission.microphone,
      Permission.camera,
    ].request();

    final micStatus = statuses[Permission.microphone];
    final camStatus = statuses[Permission.camera];
    final micGranted = micStatus?.isGranted ?? false;
    final camGranted = camStatus?.isGranted ?? false;
    final permanentlyDenied =
        (micStatus?.isPermanentlyDenied ?? false) ||
        (camStatus?.isPermanentlyDenied ?? false);

    if (!micGranted) {
      state = state.copyWith(
        error: permanentlyDenied
            ? 'Microphone permission is permanently denied. Please enable it in App Settings.'
            : 'Microphone permission is required to join a call.',
        isPermissionPermanentlyDenied: permanentlyDenied,
      );
    } else if (!camGranted) {
      state = state.copyWith(
        error: permanentlyDenied
            ? 'Camera permission is permanently denied. Joined without camera — enable it in App Settings.'
            : 'Camera permission denied. Joined with audio & screen share only.',
        isPermissionPermanentlyDenied: permanentlyDenied,
      );
    } else {
      state = state.copyWith(
        clearError: true,
        isPermissionPermanentlyDenied: false,
      );
    }
    return (micGranted: micGranted, camGranted: camGranted);
  }

  Future<void> joinCall({bool startWithVideo = true}) async {
    if (state.isConnecting || state.isConnected) return;
    state = state.copyWith(
      isConnecting: true,
      clearError: true,
      isPermissionPermanentlyDenied: false,
    );

    try {
      final perms = await _ensurePermissions();
      if (!perms.micGranted) {
        state = state.copyWith(isConnecting: false);
        return;
      }

      final LiveKitCredentials creds = await _roomRepo.getLiveKitToken(roomId);

      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultCameraCaptureOptions: CameraCaptureOptions(
            cameraPosition: CameraPosition.front,
            params: VideoParametersPresets.h720_169,
          ),
          defaultScreenShareCaptureOptions: ScreenShareCaptureOptions(
            useiOSBroadcastExtension: true,
            captureScreenAudio: true,
          ),
        ),
      );

      _room = room;
      _listener = room.createListener()
        ..on<RoomDisconnectedEvent>((_) {
          if (mounted) {
            state = state.copyWith(
              isConnected: false,
              isReconnecting: false,
              isScreenSharing: false,
            );
          }
        })
        ..on<RoomReconnectingEvent>((_) {
          if (mounted) state = state.copyWith(isReconnecting: true);
        })
        ..on<RoomReconnectedEvent>((_) {
          if (mounted) state = state.copyWith(isReconnecting: false, isConnected: true);
          _syncParticipants();
        })
        ..on<ParticipantConnectedEvent>((_) => _syncParticipants())
        ..on<ParticipantDisconnectedEvent>((_) => _syncParticipants())
        ..on<TrackSubscribedEvent>((_) => _syncParticipants())
        ..on<TrackUnsubscribedEvent>((_) => _syncParticipants())
        ..on<TrackPublishedEvent>((_) => _syncParticipants())
        ..on<TrackUnpublishedEvent>((_) => _syncParticipants())
        ..on<TrackMutedEvent>((_) => _syncParticipants())
        ..on<TrackUnmutedEvent>((_) => _syncParticipants())
        ..on<LocalTrackPublishedEvent>((_) => _syncParticipants())
        ..on<LocalTrackUnpublishedEvent>((_) => _syncParticipants())
        ..on<ActiveSpeakersChangedEvent>((_) => _syncParticipants());

      final resolvedUrl = _resolveLiveKitUrl(creds.livekitUrl);
      final resolvedUri = Uri.tryParse(resolvedUrl);
      if (resolvedUri != null &&
          resolvedUri.host.endsWith('trycloudflare.com') &&
          resolvedUri.port == 7880) {
        throw Exception(
          'LiveKit media server is not reachable via trycloudflare.com:7880. '
          'Configure LIVEKIT_PUBLIC_URL in backend/.env (e.g. LiveKit Cloud wss://...livekit.cloud or a separate LiveKit tunnel).',
        );
      }

      await room.connect(
        resolvedUrl,
        creds.token,
        connectOptions: const ConnectOptions(autoSubscribe: true),
      );

      try {
        await Hardware.instance.setSpeakerphoneOn(true);
      } catch (_) {}

      bool micActive = false;
      try {
        await room.localParticipant?.setMicrophoneEnabled(true);
        micActive = true;
      } catch (_) {}

      bool cameraActive = false;
      String? cameraWarning = state.error;
      if (startWithVideo && perms.camGranted) {
        try {
          await room.localParticipant?.setCameraEnabled(true);
          cameraActive = true;
        } catch (e) {
          cameraWarning =
              'Camera could not be started on this device ($e). You can still share your screen and audio.';
        }
      }

      state = state.copyWith(
        isConnecting: false,
        isConnected: true,
        isMicEnabled: micActive,
        isCameraEnabled: cameraActive,
        isSpeakerOn: true,
        error: cameraWarning,
        clearError: cameraWarning == null,
      );
      _syncParticipants();
    } catch (e) {
      await _listener?.dispose();
      _listener = null;
      await _room?.disconnect();
      _room = null;
      state = state.copyWith(
        isConnecting: false,
        isConnected: false,
        error: 'Failed to connect to video call: $e',
      );
    }
  }

  void _syncParticipants() {
    final room = _room;
    if (room == null || !mounted) return;

    final allParticipants = <Participant>[
      if (room.localParticipant != null) room.localParticipant!,
      ...room.remoteParticipants.values,
    ];

    final sharers = <CallParticipantTrack>[];
    final list = allParticipants.map((p) {
      VideoTrack? camTrack;
      VideoTrack? screenTrack;
      bool micOn = false;
      bool camOn = false;
      bool screenOn = false;

      for (final pub in p.audioTrackPublications) {
        if (!pub.muted) micOn = true;
      }

      for (final pub in p.videoTrackPublications) {
        final track = pub.track;
        if (pub.source == TrackSource.screenShareVideo) {
          if (!pub.muted && track is VideoTrack) {
            screenTrack = track;
            screenOn = true;
          }
        } else if (pub.source == TrackSource.camera) {
          if (!pub.muted && track is VideoTrack) {
            camTrack = track;
            camOn = true;
          }
        }
      }

      final item = CallParticipantTrack(
        participant: p,
        cameraTrack: camTrack,
        screenTrack: screenTrack,
        isMicEnabled: micOn,
        isCameraEnabled: camOn,
        isScreenSharing: screenOn,
        isSpeaking: p.isSpeaking,
      );

      if (screenOn) {
        sharers.add(item);
      }
      return item;
    }).toList();

    // Put remote sharers first so the other person's screen is prominent alongside yours
    sharers.sort((a, b) {
      final aLocal = a.participant is LocalParticipant ? 1 : 0;
      final bLocal = b.participant is LocalParticipant ? 1 : 0;
      return aLocal.compareTo(bLocal);
    });

    state = state.copyWith(
      participants: list,
      activeScreenSharers: sharers,
    );
  }

  Future<void> toggleMicrophone() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    final next = !state.isMicEnabled;
    await local.setMicrophoneEnabled(next);
    state = state.copyWith(isMicEnabled: next);
    _syncParticipants();
  }

  void clearError() {
    state = state.copyWith(clearError: true, isPermissionPermanentlyDenied: false);
  }

  Future<void> toggleCamera() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    final next = !state.isCameraEnabled;

    if (next) {
      final camStatus = await Permission.camera.request();
      if (!camStatus.isGranted) {
        state = state.copyWith(
          isCameraEnabled: false,
          isPermissionPermanentlyDenied: camStatus.isPermanentlyDenied,
          error: camStatus.isPermanentlyDenied
              ? 'Camera permission is permanently denied. Enable it in App Settings.'
              : 'Camera permission was denied.',
        );
        return;
      }
    }

    try {
      await local.setCameraEnabled(next);
      state = state.copyWith(
        isCameraEnabled: next,
        clearError: true,
        isPermissionPermanentlyDenied: false,
      );
      _syncParticipants();
    } catch (e) {
      state = state.copyWith(
        isCameraEnabled: false,
        error: 'Unable to access camera: $e',
      );
    }
  }

  Future<void> switchCamera() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    final nextPos = state.cameraPosition == CameraPosition.front
        ? CameraPosition.back
        : CameraPosition.front;

    for (final pub in local.videoTrackPublications) {
      if (pub.source == TrackSource.camera && pub.track is LocalVideoTrack) {
        await (pub.track as LocalVideoTrack).setCameraPosition(nextPos);
        state = state.copyWith(cameraPosition: nextPos);
        break;
      }
    }
  }

  Future<void> toggleSpeaker() async {
    final next = !state.isSpeakerOn;
    await Hardware.instance.setSpeakerphoneOn(next);
    state = state.copyWith(isSpeakerOn: next);
  }

  Future<void> _startAndroidForegroundService() async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (!_androidBgInitialized) {
      const androidConfig = FlutterBackgroundAndroidConfig(
        notificationTitle: 'Private Connect Screen Sharing',
        notificationText: 'Sharing your screen and camera in a private room',
        notificationImportance: AndroidNotificationImportance.normal,
      );
      _androidBgInitialized = await FlutterBackground.initialize(androidConfig: androidConfig);
    }
    if (_androidBgInitialized && !FlutterBackground.isBackgroundExecutionEnabled) {
      await FlutterBackground.enableBackgroundExecution();
    }
  }

  Future<void> _stopAndroidForegroundService() async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (FlutterBackground.isBackgroundExecutionEnabled) {
      await FlutterBackground.disableBackgroundExecution();
    }
  }

  /// Publishes a separate screen-share video track while keeping the front camera active if available.
  Future<void> toggleScreenShare() async {
    final local = _room?.localParticipant;
    if (local == null) return;

    final enabling = !state.isScreenSharing;
    try {
      if (enabling) {
        // Trigger MediaProjection prompt first (Android 14+ requires MediaProjection
        // permission to be granted before starting a mediaProjection foreground service).
        await local.setScreenShareEnabled(true, captureScreenAudio: true);
        try {
          await _startAndroidForegroundService();
        } catch (_) {
          // Non-fatal if background service cannot start on emulator/older OS
        }

        // Keep front camera active simultaneously when available, without blocking screen share
        if (!state.isCameraEnabled && await Permission.camera.isGranted) {
          try {
            await local.setCameraEnabled(true);
            state = state.copyWith(isCameraEnabled: true);
          } catch (_) {}
        }

        state = state.copyWith(isScreenSharing: true, clearError: true);
      } else {
        await local.setScreenShareEnabled(false);
        await _stopAndroidForegroundService();
        state = state.copyWith(isScreenSharing: false);
      }
      _syncParticipants();
    } catch (e) {
      await _stopAndroidForegroundService();
      state = state.copyWith(
        isScreenSharing: false,
        error: 'Screen sharing permission denied or unavailable: $e',
      );
    }
  }

  Future<void> leaveCall() async {
    try {
      if (state.isScreenSharing) {
        await _room?.localParticipant?.setScreenShareEnabled(false);
        await _stopAndroidForegroundService();
      }
      await _room?.disconnect();
      await _roomRepo.notifyLeaveLiveKit(roomId);
    } finally {
      await _listener?.dispose();
      _listener = null;
      _room = null;
      if (mounted) {
        state = const CallState();
      }
    }
  }

  @override
  void dispose() {
    _listener?.dispose();
    _room?.disconnect();
    _stopAndroidForegroundService();
    super.dispose();
  }
}

final livekitCallProvider =
    StateNotifierProvider.autoDispose.family<LiveKitCallController, CallState, String>(
  (ref, roomId) => LiveKitCallController(
    ref.watch(roomRepositoryProvider),
    ref.watch(appConfigProvider).apiBaseUrl,
    roomId,
  ),
);
