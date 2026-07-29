// lib/models/chat_group_member.dart
//
// Full membership roster for the "who's in this group" bottom sheet —
// distinct from ChatMessageDto.sender, which only ever tells you who sent
// one particular message.
//
// ⚠️ ASSUMPTION FLAG: parses a few common key spellings since the real
// response shape for the members endpoint hasn't been confirmed against
// a live server yet. Tighten once you've seen a real payload.
class ChatGroupMember {
  final int id;
  final String name;
  final String? avatarUrl;
  final bool isOnline;
  final DateTime? lastSeenAt;

  const ChatGroupMember({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.isOnline = false,
    this.lastSeenAt,
  });

  factory ChatGroupMember.fromJson(Map<String, dynamic> json) {
    bool toBool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    return ChatGroupMember(
      id: int.tryParse('${json['id']}') ?? 0,
      name: (json['name'] ?? json['full_name'] ?? '').toString(),
      avatarUrl: (json['avatar'] ?? json['avatar_url']) as String?,
      isOnline: toBool(json['is_online'] ?? json['online']),
      lastSeenAt: DateTime.tryParse(
          (json['last_seen_at'] ?? json['last_seen'] ?? '').toString()),
    );
  }
}