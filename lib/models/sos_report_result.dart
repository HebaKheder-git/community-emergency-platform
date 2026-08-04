/// Result of a successful POST /emergency/sos call.
///
/// The backend — not the client — decides whether the reported location
/// falls inside or outside the caller's home group; that decision comes
/// back as [chatContext] ('home' | 'guest'). We don't branch on anything
/// before sending the request, only on this response.
class SosReportResult {
  final int id;
  final String chatContext; // 'home' or 'guest'
  final int? groupId;
  final bool isTemporaryGuest;

  const SosReportResult({
    required this.id,
    required this.chatContext,
    this.groupId,
    this.isTemporaryGuest = false,
  });

  factory SosReportResult.fromJson(Map<String, dynamic> json) {
    final group = json['group'];
    return SosReportResult(
      id: json['id'] as int,
      chatContext: json['chat_context'] as String? ?? 'home',
      groupId: group is Map<String, dynamic> ? group['id'] as int? : null,
      isTemporaryGuest: json['is_temporary_guest'] as bool? ?? false,
    );
  }

  bool get isGuestContext => chatContext == 'guest';
}