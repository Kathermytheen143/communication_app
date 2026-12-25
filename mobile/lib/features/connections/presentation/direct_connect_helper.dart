import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:private_connect/features/connections/data/connection_repository.dart';

enum DirectAction { chat, audioCall, videoCall, screenShare }

Future<void> openDirectCommunication(
  BuildContext context,
  WidgetRef ref, {
  required String peerUserId,
  required DirectAction action,
}) async {
  try {
    final direct = await ref.read(connectionRepositoryProvider).openDirectRoom(peerUserId);
    if (!context.mounted) return;

    final tab = action == DirectAction.chat ? 0 : 1;
    final auto = switch (action) {
      DirectAction.chat => '',
      DirectAction.audioCall => '&auto=audio',
      DirectAction.videoCall => '&auto=video',
      DirectAction.screenShare => '&auto=screen',
    };

    context.push('/rooms/${direct.roomId}?tab=$tab$auto');
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }
}
