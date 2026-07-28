import 'dart:typed_data';

import 'chat_models.dart';

abstract class ChatRepository {
  Future<SkyConversation> openDirectConversation({
    required String currentUserId,
    required String friendUserId,
  });

  Future<List<SkyMessage>> fetchMessages({
    required String conversationId,
  });

  Future<SkyMessage> createMessage({
    required String conversationId,
    required String senderId,
    required String body,
    String? imagePath,
    String? cloudType,
    String? cloudName,
    String? sourceCaptureId,
  });

  Future<String> uploadChatImage({
    required String userId,
    required String fileName,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  });
}
