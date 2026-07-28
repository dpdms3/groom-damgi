import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_models.dart';
import 'chat_repository.dart';

class ChatFeatureException implements Exception {
  const ChatFeatureException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SupabaseChatRepository implements ChatRepository {
  const SupabaseChatRepository({
    required SupabaseClient client,
    this.conversationTable = 'sky_conversations',
    this.memberTable = 'sky_conversation_members',
    this.messageTable = 'sky_messages',
    this.chatImageBucket = 'chat-images',
  }) : _client = client;

  final SupabaseClient _client;
  final String conversationTable;
  final String memberTable;
  final String messageTable;
  final String chatImageBucket;

  @override
  Future<SkyConversation> openDirectConversation({
    required String currentUserId,
    required String friendUserId,
  }) async {
    final directKey = _directKeyFor(currentUserId, friendUserId);
    final existing = await _fetchDirectConversation(directKey);
    if (existing != null) {
      await _ensureMembers(
        conversationId: existing.id,
        userIds: [currentUserId, friendUserId],
      );
      return existing;
    }

    final now = DateTime.now().toUtc();
    final conversation = SkyConversation(
      id: _uuidV4(),
      type: 'direct',
      directKey: directKey,
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _client.from(conversationTable).insert({
        'id': conversation.id,
        'type': conversation.type,
        'direct_key': conversation.directKey,
        'created_at': conversation.createdAt.toIso8601String(),
        'updated_at': conversation.updatedAt.toIso8601String(),
      });
      await _ensureMembers(
        conversationId: conversation.id,
        userIds: [currentUserId, friendUserId],
      );
      return conversation;
    } catch (error) {
      if (!_looksLikeUniqueViolation(error)) {
        rethrow;
      }
      final racedConversation = await _fetchDirectConversation(directKey);
      if (racedConversation != null) {
        await _ensureMembers(
          conversationId: racedConversation.id,
          userIds: [currentUserId, friendUserId],
        );
        return racedConversation;
      }
      throw const ChatFeatureException('대화방을 열지 못했어요. 잠시 후 다시 시도해 주세요.');
    }
  }

  @override
  Future<List<SkyMessage>> fetchMessages({
    required String conversationId,
  }) async {
    final rows = await _client
        .from(messageTable)
        .select()
        .eq('conversation_id', conversationId)
        .eq('is_deleted', false)
        .order('created_at', ascending: true);

    final messages = rows
        .whereType<Map<String, Object?>>()
        .map(SkyMessage.fromJson)
        .where((message) => message.id.isNotEmpty)
        .toList(growable: false);

    return Future.wait(messages.map(_withSignedImageUrl));
  }

  @override
  Future<SkyMessage> createMessage({
    required String conversationId,
    required String senderId,
    required String body,
    String? imagePath,
    String? cloudType,
    String? cloudName,
    String? sourceCaptureId,
  }) async {
    final normalizedBody = body.trim();
    if (normalizedBody.isEmpty && (imagePath == null || imagePath.isEmpty)) {
      throw const ChatFeatureException('보낼 내용을 입력해 주세요.');
    }

    final row = await _client
        .from(messageTable)
        .insert({
          'conversation_id': conversationId,
          'sender_id': senderId,
          'body': normalizedBody,
          'image_path': imagePath,
          'cloud_type': cloudType,
          'cloud_name': cloudName,
          'source_capture_id': sourceCaptureId,
        })
        .select()
        .single();

    await _client.from(conversationTable).update({
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', conversationId);

    return _withSignedImageUrl(SkyMessage.fromJson(row));
  }

  @override
  Future<String> uploadChatImage({
    required String userId,
    required String fileName,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) async {
    final normalizedName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path =
        '$userId/${DateTime.now().microsecondsSinceEpoch}_$normalizedName';
    await _client.storage.from(chatImageBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: false,
          ),
        );
    return path;
  }

  Future<SkyConversation?> _fetchDirectConversation(String directKey) async {
    final row = await _client
        .from(conversationTable)
        .select()
        .eq('direct_key', directKey)
        .maybeSingle();
    return row == null ? null : SkyConversation.fromJson(row);
  }

  Future<void> _ensureMembers({
    required String conversationId,
    required List<String> userIds,
  }) async {
    for (final userId in userIds) {
      try {
        await _client.from(memberTable).insert({
          'conversation_id': conversationId,
          'user_id': userId,
        });
      } catch (error) {
        if (!_looksLikeUniqueViolation(error)) {
          rethrow;
        }
      }
    }
  }

  Future<SkyMessage> _withSignedImageUrl(SkyMessage message) async {
    final path = message.imagePath;
    if (path == null || path.isEmpty) {
      return message;
    }
    try {
      final url = await _client.storage
          .from(chatImageBucket)
          .createSignedUrl(path, 60 * 60);
      return message.copyWith(imageUrl: url);
    } catch (_) {
      return message;
    }
  }
}

String _directKeyFor(String firstUserId, String secondUserId) {
  final ids = [firstUserId, secondUserId]..sort();
  return ids.join(':');
}

String _uuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int value) => value.toRadixString(16).padLeft(2, '0');
  final text = bytes.map(hex).join();
  return '${text.substring(0, 8)}-'
      '${text.substring(8, 12)}-'
      '${text.substring(12, 16)}-'
      '${text.substring(16, 20)}-'
      '${text.substring(20)}';
}

bool _looksLikeUniqueViolation(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('duplicate') ||
      text.contains('unique') ||
      text.contains('23505');
}
