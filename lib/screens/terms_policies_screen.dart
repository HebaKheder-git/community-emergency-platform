import 'package:flutter/material.dart';

/// Terms and Policies screen.
///
/// Wire it up from Settings:
/// ```dart
/// _SettingsTile(
///   icon: Icons.info_outline_rounded,
///   label: 'Terms and Policies',
///   onTap: () => Navigator.push(
///     context,
///     MaterialPageRoute(builder: (_) => const TermsPoliciesScreen()),
///   ),
/// ),
/// ```
///
/// NOTE FOR THE TEAM: this is starter copy written to match Soteria's
/// actual features (emergency reports, community chat, marketplaces,
/// service providers, verification, location use). Please have someone
/// review the wording — ideally with legal input — before treating it as
/// your binding Terms of Service, especially the liability/emergency
/// section, since requirements vary by country.
class TermsPoliciesScreen extends StatelessWidget {
  const TermsPoliciesScreen({super.key});

  static const _sections = <_PolicySection>[
    _PolicySection(
      title: '1. Acceptance of These Terms',
      body:
          'By creating a Soteria account and using the app or website, you '
          'agree to these Terms and to the Privacy Policy below. Soteria is '
          'operated by a small independent team as a community project — '
          'if you don\'t agree with any part of these terms, please don\'t '
          'use the platform.',
    ),
    _PolicySection(
      title: '2. Who Can Use Soteria',
      body:
          'You must be able to form a binding agreement to create an '
          'account, and the information you give us (name, phone, email, '
          'verification documents) must be accurate. Accounts are personal '
          'and shouldn\'t be shared — you\'re responsible for activity '
          'under your account.',
    ),
    _PolicySection(
      title: '3. Account Verification',
      body:
          'Some features — reporting emergencies, community chat, rating '
          'service providers — require identity verification. You submit '
          'personal information and a document, our team reviews it, and '
          'we notify you of the result. This information is used only to '
          'confirm you\'re a genuine member of the community.',
    ),
    _PolicySection(
      title: '4. Community Conduct',
      body:
          'Community Chat and Posts exist to help people during and after '
          'an emergency. Keep it respectful: no harassment, hate speech, '
          'spam, impersonation, or sharing someone else\'s private '
          'information without consent. Submitting a false emergency '
          'report is a serious misuse of the platform — it can put '
          'responders and other members at risk — and may result in your '
          'account being suspended.',
    ),
    _PolicySection(
      title: '5. User-Generated Content',
      body:
          'When you post an article, comment, rating or chat message, you '
          'keep ownership of it, but you give Soteria a licence to display '
          'and distribute it within the platform so others can see it. '
          'Don\'t post content you don\'t have the right to share. We may '
          'remove content that breaks these terms or local law.',
    ),
    _PolicySection(
      title: '6. Marketplaces',
      body:
          'The Marketplaces section helps you find nearby stores that '
          'stock emergency supplies (fire extinguishers, first-aid kits, '
          'etc.) and shows their location — it is a directory, not a '
          'store. Soteria does not process payments, sell products, or '
          'guarantee stock, pricing, or quality at any listed location.',
    ),
    _PolicySection(
      title: '7. Service Providers',
      body:
          'Service Providers lists local providers and their contact '
          'details so you can reach out directly. Soteria doesn\'t employ '
          'these providers, isn\'t party to any agreement you make with '
          'them, and isn\'t responsible for the quality of their work. '
          'Ratings reflect other users\' opinions, not our endorsement.',
    ),
    _PolicySection(
      title: '8. Location & Data We Collect',
      body:
          'To do its job, Soteria collects: account details (name, email, '
          'phone), verification documents, the location you share when '
          'reporting an emergency or browsing nearby places, and basic '
          'usage data (device/notification tokens, chat and rating '
          'activity). We use it only to run the features you\'re using — '
          'matching you to your community group, plotting your report on '
          'the map, sending relevant notifications — not to sell to '
          'advertisers.',
    ),
    _PolicySection(
      title: '9. Data Retention & Your Rights',
      body:
          'We keep your data for as long as your account is active, or as '
          'needed to keep emergency records for community safety. You can '
          'request a copy of your data, ask us to correct it, or request '
          'account deletion at any time by contacting us — we\'ll remove '
          'what we\'re not legally required to keep.',
    ),
    _PolicySection(
      title: '10. Notifications',
      body:
          'We send push notifications for things tied to your use of the '
          'app — nearby emergencies, updates on a case, chat activity, '
          'verification status. You can manage notification permissions '
          'from your device settings at any time.',
    ),
    _PolicySection(
      title: '11. Changes to These Terms',
      body:
          'As Soteria grows we may need to update these terms. We\'ll '
          'change the "last updated" date below and, for significant '
          'changes, let you know in the app. Continuing to use Soteria '
          'after an update means you accept the revised terms.',
    ),
    _PolicySection(
      title: '12. Contact Us',
      body:
          'Questions about these terms or your data? Reach out from the '
          'Help & Support screen — contact details for the team are '
          'listed there.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Terms and Policies')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text(
            'Last updated: August 2026',
            style: TextStyle(fontSize: 12.5, color: theme.hintColor),
          ),
          const SizedBox(height: 16),
          _EmergencyDisclaimer(theme: theme),
          const SizedBox(height: 20),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withOpacity(0.4)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (int i = 0; i < _sections.length; i++) ...[
                  if (i != 0) const Divider(height: 1),
                  ExpansionTile(
                    title: Text(
                      _sections[i].title,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedAlignment: Alignment.topLeft,
                    children: [
                      Text(
                        _sections[i].body,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.5,
                          color: theme.textTheme.bodyMedium?.color?.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicySection {
  final String title;
  final String body;
  const _PolicySection({required this.title, required this.body});
}

class _EmergencyDisclaimer extends StatelessWidget {
  final ThemeData theme;
  const _EmergencyDisclaimer({required this.theme});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withOpacity(0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.error.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: theme.textTheme.bodyMedium?.color,
                ),
                children: const [
                  TextSpan(
                    text: 'Soteria is a community support tool, not an emergency dispatch service. ',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: 'It does not contact police, ambulance or fire services on your behalf. '
                        'If a life is in immediate danger, call your local emergency number first, '
                        'then use Soteria to alert and coordinate with your community.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}