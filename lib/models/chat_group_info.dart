// lib/models/chat_group_info.dart
//
// Supporting models for the chat header: who's in the group (with online
// status), and which group/name the "home" chat context maps to.

/// One row of GET /emergency/my-group/members.
///
/// ⚠️ ASSUMPTION FLAG: no sample response was given for this endpoint.
/// Field names are inferred from the `sender` object inside the confirmed
/// `.message.sent` payload, which has the same "member" shape (id, name,
/// avatar, last_seen_at, is_online) — a reasonable bet, but please
/// double check against a real response.

import '../core/server_time.dart' show parseServerDateTime;


class GroupMember {
  final int id;
  final String name;
  final String? avatarUrl;
  final bool isOnline;
  final DateTime? lastSeenAt;

  const GroupMember({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.isOnline = false,
    this.lastSeenAt,
  });

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    int toInt(dynamic v) => v == null ? 0 : (int.tryParse(v.toString()) ?? 0);

    return GroupMember(
      id: toInt(json['user_id']), // <-- التعديل هنا
      name: (json['name'] ?? '').toString(),
      avatarUrl: json['avatar']?.toString(),
      isOnline: json['is_online'] == true,
      lastSeenAt: json['last_seen_at'] != null
          ? parseServerDateTime(json['last_seen_at'].toString())
          : null,
    );
  }

  /// Used by ChatCubit to update online status live from `.user.presence`
  /// events (and opportunistically from any incoming message's sender).
  GroupMember copyWith({
    String? name,
    String? avatarUrl,
    bool? isOnline,
    DateTime? lastSeenAt,
  }) {
    return GroupMember(
      id: id,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isOnline: isOnline ?? this.isOnline,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }
}

/// One row of GET /emergency/chats — used to learn the home context's
/// group_id/group_name up front, per the collection's own documented flow
/// ("List My Chats → يضبط group_id و chat_context"), instead of only
/// inferring group_id from chat-page metadata after the fact.
class ChatContextSummary {
  final String context; // 'home' | 'guest'
  final int? groupId;
  final String? groupName;
  final bool canSend;

  const ChatContextSummary({
    required this.context,
    this.groupId,
    this.groupName,
    this.canSend = true,
  });

  factory ChatContextSummary.fromJson(Map<String, dynamic> json) {
    int? toInt(dynamic v) => v == null ? null : int.tryParse(v.toString());
    return ChatContextSummary(
      context: (json['context'] ?? '').toString(),
      groupId: toInt(json['group_id']),
      groupName: json['group_name']?.toString(),
      canSend: json['can_send'] != false,
    );
  }
}