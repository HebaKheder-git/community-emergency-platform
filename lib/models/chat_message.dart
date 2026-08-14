// lib/models/chat_message.dart
import '../core/server_time.dart' show parseServerDateTime;
/// Who sent the message.
enum MessageSender {
  /// The current logged-in user.
  me,

  /// Any other participant in the group.
  other,
}

/// The type of content carried by a [ChatMessage].
enum MessageType {
  text,
  image, // an uploaded image / photo
  file, // any non-image file attachment
  //voice, // audio recording
}

/// A single message inside the Community Group chat.
class ChatMessage {
  final String id;
  final MessageSender sender;
  final MessageType type;

  /// Display name of the sender (empty string when [sender] == [MessageSender.me]).
  final String senderName;

  /// For [MessageType.text]: the plain text body.
  final String? text;

  /// For [MessageType.image]: local file path or remote URL.
  final String? imageUrl;

  /// For [MessageType.file]: the file name shown in the bubble.
  final String? fileName;

  /// For [MessageType.file] or [MessageType.image]: human-readable size string.
  final String? fileSize;

  // /// For [MessageType.voice]: duration label, e.g. "0:23".
  //final String? voiceDuration;

  /// If non-null, this message is a reply to another message.
  final String? replyToSenderName;
  final String? replyToText;

  /// HH:mm time string shown in the bubble.
  final String time;

  /// Whether the message was read by others (shown as double tick for [MessageSender.me]).
  /// Driven live by the `.messages.read` socket event — see chatMessageFromDto's
  /// doc comment for why this now defaults to false instead of true.
  final bool isRead;
  // NEW — the sending user's id (mirrors ChatMessageDto.senderId). Needed so
  // a long-press "Report spam" action knows what `reported_id` to send
  // without re-deriving it. Null only if a DTO ever arrives with no sender.
  final int? senderId;

  // NEW — mirrors ChatMessageDto.isReportedSpam, so a bubble the user
  // already reported can reflect that instead of letting them re-submit.
  final bool? isReportedSpam;

  const ChatMessage({
    required this.id,
    required this.sender,
    required this.type,
    this.senderName = '',
    this.text,
    this.imageUrl,
    this.fileName,
    this.fileSize,
    //this.voiceDuration,
    this.replyToSenderName,
    this.replyToText,
    required this.time,
    this.isRead = false,
    this.senderId, // NEW
    this.isReportedSpam = false, // NEW
  });

  // NEW — lets ChatCubit flip isRead in place (e.g. on a `.messages.read`
  // event) without reconstructing the whole message from a fresh DTO.
  ChatMessage copyWith({bool? isRead, bool? isReportedSpam}) {
    return ChatMessage(
      id: id,
      sender: sender,
      type: type,
      senderName: senderName,
      text: text,
      imageUrl: imageUrl,
      fileName: fileName,
      fileSize: fileSize,
      //voiceDuration: voiceDuration,
      replyToSenderName: replyToSenderName,
      replyToText: replyToText,
      time: time,
      isRead: isRead ?? this.isRead,
      senderId: senderId, // NEW
      isReportedSpam: isReportedSpam ?? this.isReportedSpam,
    );
  }
}

/// Raw shape returned by GET /emergency/chat, POST /emergency/chat, and the
/// `.message.sent` socket event — confirmed identical (per "أحداث WebSocket"
/// doc) to what this DTO already assumed:
/// {
///   "id": 1, "content": "...", "sent_at": "2026-07-05 14:30",
///   "is_emergency_mode": false, "is_reported_spam": false, "group_id": 11,
///   "sender": { "id": 5, "name": "Ali", "avatar": "...", ... },
///   "attachment": null, "read_receipt": null
/// }
///
/// ⚠️ ASSUMPTION FLAG: `attachment` is always null in the sample payload, so
/// its populated shape is unconfirmed. Parsed defensively below (tries a
/// few common key names) — flag any image-attachment work as needing a
/// real sample before trusting `attachmentUrl`.
class ChatMessageDto {
  final String id;
  final int? senderId;
  final String? senderName;
  final String? senderEmail;
  final String? senderAvatarUrl;
  final bool senderIsOnline; // NEW — mirrors GroupMember, see assumption flag below
  final DateTime? senderLastSeenAt; // NEW
  final String content;
  final DateTime? createdAt;
  final int? groupId; // NEW — lets ChatCubit learn which channel to subscribe to
  final bool isEmergencyMode; // NEW
  final bool? isReportedSpam; // NEW
  final String? attachmentUrl; // NEW — see assumption flag above

  const ChatMessageDto({
    required this.id,
    this.senderId,
    this.senderName,
    this.senderEmail,
    this.senderAvatarUrl,
    this.senderIsOnline = false,
    this.senderLastSeenAt,
    required this.content,
    this.createdAt,
    this.groupId,
    this.isEmergencyMode = false,
    this.isReportedSpam = false,
    this.attachmentUrl,
  });

  factory ChatMessageDto.fromJson(Map<String, dynamic> json) {
    final sender = (json['sender'] is Map<String, dynamic>)
        ? json['sender'] as Map<String, dynamic>
        : null;

    int? toInt(dynamic v) => v == null ? null : int.tryParse(v.toString());
    bool toBool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

    String? attachmentUrl;
    final rawAttachment = json['attachment'];
    if (rawAttachment is String && rawAttachment.isNotEmpty) {
      attachmentUrl = rawAttachment;
    } else if (rawAttachment is Map) {
      attachmentUrl = (rawAttachment['url'] ??
          rawAttachment['path'] ??
          rawAttachment['attachment_url']) as String?;
    }

    return ChatMessageDto(
      id: (json['id'] ?? '').toString(),
      senderId: toInt(sender?['id']),
      senderName: sender?['name'] as String?,
      senderEmail: sender?['email'] as String?,
      senderAvatarUrl: sender?['avatar'] as String?,
      senderIsOnline: toBool(sender?['is_online']),
      senderLastSeenAt: sender?['last_seen_at'] != null
          ? parseServerDateTime(sender!['last_seen_at'].toString())
          : null,
      content: (json['content'] ?? '') as String,
      createdAt: parseServerDateTime((json['sent_at'] ?? '').toString()),
      groupId: toInt(json['group_id']),
      isEmergencyMode: toBool(json['is_emergency_mode']),
      isReportedSpam: toBool(json['is_reported_spam']),
      attachmentUrl: attachmentUrl,
      
    );
  }
}

/// GET /emergency/chat response — handles a few possible envelope shapes
/// defensively (flat data:[...], nested data.data:[...] from a Laravel
/// paginator, or data.messages:[...]).
class ChatMessagePage {
  final List<ChatMessageDto> messages;
  final int currentPage;
  final int lastPage;
  final int total;

  /// NEW — Postman's own test script sets this from `meta.group_id` after
  /// calling this endpoint, so the field is expected to exist. ChatCubit
  /// uses it to know which realtime channel to subscribe to.
  final int? groupId;

  const ChatMessagePage({
    this.messages = const [],
    this.currentPage = 1,
    this.lastPage = 1,
    this.total = 0,
    this.groupId,
  });

  factory ChatMessagePage.fromJson(Map<String, dynamic> json) {
    final list = (json['data'] is List)
        ? json['data'] as List
        : (json['messages'] is List)
            ? json['messages'] as List
            : const [];

    final meta = (json['meta'] is Map<String, dynamic>)
        ? json['meta'] as Map<String, dynamic>
        : const <String, dynamic>{};

    int toInt(dynamic v, int fallback) =>
        v == null ? fallback : (int.tryParse(v.toString()) ?? fallback);
    int? toIntOrNull(dynamic v) => v == null ? null : int.tryParse(v.toString());

    final parsedMessages = list
        .whereType<Map<String, dynamic>>()
        .map(ChatMessageDto.fromJson)
        .toList();

    // Fall back to a message's own `group_id` if meta didn't have one —
    // both the meta key and the per-message key are unconfirmed against a
    // live server, so covering both makes this resilient either way.
    final metaGroupId = toIntOrNull(meta['group_id']);
    final fallbackGroupId =
        parsedMessages.isNotEmpty ? parsedMessages.first.groupId : null;

    return ChatMessagePage(
      messages: parsedMessages,
      currentPage: toInt(meta['current_page'], 1),
      lastPage: toInt(meta['last_page'], 1),
      total: toInt(meta['total'], list.length),
      groupId: metaGroupId ?? fallbackGroupId,
    );
  }
}

/// Converts a raw [ChatMessageDto] into the UI's [ChatMessage]. "Is this
/// mine" is decided by comparing sender id first, then email, then name.
///
/// NOTE — CHANGED: `isRead` now defaults to `false` instead of always
/// `true`. The backend now sends real read receipts via the `.messages.read`
/// socket event (read_count/recipient_count per message id), so ChatCubit
/// flips this to `true` itself once it hears that a message was actually
/// read — showing a permanent double-tick for every message was a stopgap
/// from before that event existed.
/// NOTE — UPDATED: previously stayed MessageType.text even when
/// dto.attachmentUrl was set, because _ImageBubble had no network-image
/// path. It does now (see community_chat_screen.dart), so this routes
/// attachment messages to MessageType.image for real.
///
/// ⚠️ Still under the same ASSUMPTION FLAG as ChatMessageDto.fromJson: the
/// `attachment` key names (url/path/attachment_url) are guessed, not
/// confirmed against a live payload. If images from other members show
/// the broken-image placeholder instead of the photo once you test against
/// the real server, check the actual `attachment` JSON shape and adjust
/// the parsing in ChatMessageDto.fromJson — nothing here needs to change.
ChatMessage chatMessageFromDto(
  ChatMessageDto dto, {
  required int? myId,
  required String? myEmail,
  required String? myName,
}) {
  final isMe = (dto.senderId != null && myId != null)
      ? dto.senderId == myId
      : (dto.senderEmail != null && myEmail != null)
          ? dto.senderEmail == myEmail
          : (dto.senderName != null && myName != null && dto.senderName == myName);

  final time = dto.createdAt != null
      ? '${dto.createdAt!.hour.toString().padLeft(2, '0')}:${dto.createdAt!.minute.toString().padLeft(2, '0')}'
      : '';

  final hasAttachment = dto.attachmentUrl != null && dto.attachmentUrl!.isNotEmpty;

  return ChatMessage(
    id: dto.id,
    sender: isMe ? MessageSender.me : MessageSender.other,
    type: hasAttachment ? MessageType.image : MessageType.text,
    senderName: isMe ? '' : (dto.senderName ?? ''),
    text: dto.content,
    imageUrl: hasAttachment ? dto.attachmentUrl : null,
    fileName: hasAttachment ? _fileNameFromUrl(dto.attachmentUrl!) : null,
    time: time,
    isRead: false,
    senderId: dto.senderId, // NEW
    isReportedSpam: dto.isReportedSpam,
  );
}

// NEW — attachment URLs don't carry a display filename the way a locally
// picked File does, so this pulls one off the last path segment (falls
// back to a generic label if the URL is unparsable/empty).
String _fileNameFromUrl(String url) {
  final segments = Uri.tryParse(url)?.pathSegments ?? const [];
  return segments.isNotEmpty && segments.last.isNotEmpty ? segments.last : 'Photo';
}