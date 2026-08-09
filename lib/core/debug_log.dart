import 'dart:convert';
import 'package:flutter/foundation.dart';

/// Pretty-prints [data] as indented JSON and logs it one line at a time,
/// so long responses don't get clipped by terminal/Logcat line-length
/// limits the way a single long debugPrint(json.toString()) call does.
/// No-ops outside debug builds.
void logJson(String label, dynamic data) {
  if (!kDebugMode) return;
  debugPrint('$label:');
  try {
    final pretty = const JsonEncoder.withIndent('  ').convert(data);
    for (final line in pretty.split('\n')) {
      debugPrint(line);
    }
  } catch (_) {
    // Not JSON-encodable (shouldn't happen for our Map<String,dynamic>
    // responses) — fall back to the raw toString().
    debugPrint(data.toString());
  }
}