// lib/core/server_time.dart
//
// Every timestamp this API returns is a naive "Y-m-d H:i:s" string with NO
// trailing 'Z' or UTC offset — confirmed from the tracking snapshot log
// ("recorded_at": "2026-08-14 09:12:16", no timezone marker). Laravel
// stores/returns these in UTC by default, but Dart's DateTime.parse()
// treats an unmarked string as LOCAL time — silently shifting every
// timestamp by the device's UTC offset. That's the "3h ago / 4h ago" bug.
//
// Fix: normalize to an explicit UTC string before parsing, so Dart parses
// it as UTC, then convert to local. Use [parseServerDateTime] EVERYWHERE a
// timestamp comes from the backend — never call DateTime.parse directly
// on a raw API field again.

DateTime? parseServerDateTime(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  var s = raw.trim();
  if (!s.contains('T')) s = s.replaceFirst(' ', 'T');
  final hasZone = s.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(s);
  if (!hasZone) s = '${s}Z';
  return DateTime.tryParse(s)?.toLocal();
}

/// Single shared "X ago" formatter — one implementation instead of the
/// same Duration math duplicated per widget.
String timeAgo(DateTime? time, {String fallback = ''}) {
  if (time == null) return fallback;
  final diff = DateTime.now().difference(time);
  if (diff.isNegative || diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
  return '${(diff.inDays / 365).floor()}y ago';
}