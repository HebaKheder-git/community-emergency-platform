import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Small helper for opening mailto / tel / WhatsApp / Telegram / https
/// links from anywhere in the app (Help & Support, Settings, etc.).
///
/// Falls back to copying the contact detail to the clipboard when the
/// device has no app that can handle the link (e.g. WhatsApp not
/// installed), so the user always ends up with something usable instead
/// of a silent failure.
class ExternalLinkLauncher {
  ExternalLinkLauncher._();

  static Future<void> email(
    BuildContext context, {
    required String address,
    String? subject,
  }) async {
    final uri = Uri(
      scheme: 'mailto',
      path: address,
      query: subject != null ? 'subject=${Uri.encodeComponent(subject)}' : null,
    );
    await _launch(context, uri, fallbackText: address);
  }

  static Future<void> phone(BuildContext context, {required String number}) async {
    final uri = Uri(scheme: 'tel', path: number);
    await _launch(context, uri, fallbackText: number);
  }

  /// [phoneNumber] should include the country code (e.g. '+963981997427').
  static Future<void> whatsapp(
    BuildContext context, {
    required String phoneNumber,
    String? message,
  }) async {
    final digitsOnly = phoneNumber.replaceAll(RegExp(r'[^\d]'), '');
    final query = message != null ? '?text=${Uri.encodeComponent(message)}' : '';
    final uri = Uri.parse('https://wa.me/$digitsOnly$query');
    await _launch(context, uri, fallbackText: phoneNumber);
  }

  /// [username] can be passed with or without the leading '@'.
  static Future<void> telegram(BuildContext context, {required String username}) async {
    final handle = username.startsWith('@') ? username.substring(1) : username;
    final uri = Uri.parse('https://t.me/$handle');
    await _launch(context, uri, fallbackText: '@$handle');
  }

  static Future<void> website(BuildContext context, {required String url}) async {
    final uri = Uri.parse(url);
    await _launch(context, uri, fallbackText: url);
  }

  static Future<void> _launch(
    BuildContext context,
    Uri uri, {
    required String fallbackText,
  }) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened) return;
    } catch (_) {
      // Fall through to the clipboard fallback below.
    }
    await Clipboard.setData(ClipboardData(text: fallbackText));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t open the app — copied "$fallbackText" instead.')),
      );
    }
  }
}