// lib/repositories/chat_repository.dart
//
// "Emergency — Group Chat (Trusted)" — home context only (guest
// intentionally not handled, per your note).
import '../core/api_client.dart';
import '../models/chat_group_info.dart';
import '../models/chat_message.dart';
import 'dart:io';
import 'package:dio/dio.dart';

class ChatRepository {
  ChatRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  static const String _homeContext = 'home';

  /// GET /emergency/chat?context=home
  /// Throws ApiException(statusCode: 403) if the caller has no active home
  /// group membership yet — ChatCubit turns that into a "join a group
  /// first" state instead of a generic error.
  Future<ChatMessagePage> getHomeMessages({int page = 1, int perPage = 30}) async {
    final res = await _api
        .get('/emergency/chat?context=$_homeContext&per_page=$perPage&page=$page');
    return ChatMessagePage.fromJson(res);
  }

  /// POST /emergency/chat — context: "home".
  /// Only `content` (plain text) is sent — image attachments go through a
  /// separate multipart endpoint the UI doesn't call yet (see
  /// community_chat_screen.dart's _pickImage TODO).
  Future<ChatMessageDto> sendHomeMessage(String content) async {
    final res = await _api.post('/emergency/chat', body: {
      'context': _homeContext,
      'content': content,
    });
    final root =
        (res['data'] is Map<String, dynamic>) ? res['data'] as Map<String, dynamic> : res;
    return ChatMessageDto.fromJson(root);
  }

  /// POST /emergency/chat — multipart, context: "home".
  /// "Send Chat Message with Image — Home" variant: `context` + optional
  /// `content` (caption) + `attachment` (jpeg/png/jpg/webp, max 2MB per
  /// the Postman collection).
  Future<ChatMessageDto> sendHomeMessageWithImage(File file, {String? caption}) async {
    final formData = FormData.fromMap({
      'context': _homeContext,
      if (caption != null && caption.trim().isNotEmpty) 'content': caption.trim(),
      'attachment': await MultipartFile.fromFile(
        file.path,
        filename: file.path.split('/').last,
      ),
    });
    final res = await _api.postMultipart('/emergency/chat', formData);
    final root =
        (res['data'] is Map<String, dynamic>) ? res['data'] as Map<String, dynamic> : res;
    return ChatMessageDto.fromJson(root);
  }

  
  // ── NEW — group name/id + member roster ─────────────────────────────────
  // Neither of these was being called before, which is why the chat header
  // showed hardcoded placeholder text ("Community Group" / "You, Zein and
  // Yosef") instead of anything real.

  /// GET /emergency/chats — per the collection's documented flow this is
  /// meant to be called first; it gives the home context's real
  /// `group_name`/`group_id` up front, rather than only inferring group_id
  /// from chat-page metadata after the fact.
  Future<List<ChatContextSummary>> listMyChats() async {
    final res = await _api.get('/emergency/chats');
    final list = (res['data'] is List) ? res['data'] as List : const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ChatContextSummary.fromJson)
        .toList();
  }

  /// GET /emergency/my-group/members — includes `last_seen_at`/`is_online`
  /// per member, per the Postman collection's description of this endpoint.
  Future<List<GroupMember>> getHomeGroupMembers() async {
    final res = await _api.get('/emergency/my-group/members');
    final list = (res['data'] is List) ? res['data'] as List : const [];
    return list.whereType<Map<String, dynamic>>().map(GroupMember.fromJson).toList();
  }

  // ── NEW — realtime-supporting endpoints ──────────────────────────────────
  // All three are best-effort: a dropped typing/presence/read-receipt call
  // isn't worth surfacing as a chat error, so failures are swallowed here
  // rather than bubbling an ApiException up to ChatCubit.

  /// POST /emergency/chat/typing — `typing:false` is always sent by the
  /// caller (never throttled client-side); the backend throttles
  /// `typing:true` itself (~800ms) per the API doc.
  Future<void> sendTyping(bool typing) async {
    try {
      await _api.post('/emergency/chat/typing', body: {
        'context': _homeContext,
        'typing': typing,
      });
    } catch (_) {
      // best-effort
    }
  }

  /// POST /emergency/chat/presence — call roughly every 60s while the chat
  /// screen is open (backend throttles to 60s itself too).
  Future<void> sendPresence() async {
    try {
      await _api.post('/emergency/chat/presence', body: {'context': _homeContext});
    } catch (_) {
      // best-effort
    }
  }

  /// POST /emergency/chat/mark-read — up to 100 ids per call per the API doc.
  Future<void> markRead(List<int> messageIds) async {
    if (messageIds.isEmpty) return;
    try {
      await _api.post('/emergency/chat/mark-read', body: {
        'context': _homeContext,
        'message_ids': messageIds,
      });
    } catch (_) {
      // best-effort
    }
  }

  // ── NEW — spam reporting ────────────────────────────────────────────────

  /// POST /emergency/reports — report_type: "spam_message".
  /// Regular app users can only file the report; toggling spam status or
  /// deleting is dashboard-staff-only per the endpoint's own description,
  /// so this is the only report-related method this repo needs.
  ///
  /// ⚠️ ASSUMPTION FLAG: [reportedId] is assumed to be the id of the
  /// message's SENDER (ChatMessageDto.senderId), not the message id itself
  /// — the sample payload's `reported_id: 5` vs `message_id: 1` being
  /// different values supports this, but it isn't confirmed against a live
  /// server response. Flag to Yosef if reports start failing validation.
  ///
  /// Unlike sendTyping/sendPresence/markRead above, this is NOT best-effort
  /// — a failed report needs to reach the user (e.g. "already reported"),
  /// so it throws ApiException like the rest of the repo instead of
  /// swallowing errors.
  Future<void> reportSpamMessage({
    required int reportedId,
    required int messageId,
    String? details,
  }) async {
    await _api.post('/emergency/reports', body: {
      'reported_id': reportedId,
      'report_type': 'spam_message',
      'message_id': messageId,
      if (details != null && details.isNotEmpty) 'details': details,
    });
  }
}
