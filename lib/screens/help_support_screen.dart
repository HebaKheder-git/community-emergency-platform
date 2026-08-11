import 'package:flutter/material.dart';
import '../core/external_link_launcher.dart';

/// Help & Support screen — FAQs about using Soteria plus direct contact
/// details for the three people behind the platform.
///
/// Wire it up from Settings:
/// ```dart
/// _SettingsTile(
///   icon: Icons.help_outline_rounded,
///   label: 'Help & Support',
///   onTap: () => Navigator.push(
///     context,
///     MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
///   ),
/// ),
/// ```
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const _faqs = <_Faq>[
    _Faq(
      question: 'How do I report an emergency?',
      answer:
          'On the Home screen, tap the emergency button, pick the emergency '
          'type and severity, confirm your location on the map, and submit. '
          'Your community group and nearby responders are notified right '
          'away, and you can track the status from the alert detail screen.',
    ),
    _Faq(
      question: 'Is Soteria a replacement for calling emergency services?',
      answer:
          'No. Soteria helps your community coordinate and support each '
          'other during an emergency, but it does not reach police, '
          'ambulance or fire dispatch directly. If a life is at risk, call '
          'your local emergency number first, then use Soteria to alert '
          'your community.',
    ),
    _Faq(
      question: 'Why do I need to verify my account?',
      answer:
          'Verification (personal info plus a document, reviewed by our '
          'team) confirms you\'re a real member of the community. It '
          'unlocks reporting emergencies, joining community chat, and '
          'rating service providers, which keeps the platform trustworthy '
          'for everyone.',
    ),
    _Faq(
      question: 'What is Community Chat for?',
      answer:
          'It\'s a group space tied to an active emergency where nearby '
          'members can share updates, coordinate help, and check on each '
          'other while the situation is ongoing.',
    ),
    _Faq(
      question: 'Can I buy emergency tools through Marketplaces?',
      answer:
          'Not yet — Marketplaces shows you nearby stores that carry '
          'emergency tools (extinguishers, first-aid kits, etc.) along with '
          'their location, so you know where to go. In-app purchasing '
          'isn\'t available.',
    ),
    _Faq(
      question: 'How do I contact a service provider?',
      answer:
          'Open Service Providers, browse or filter nearby listings, then '
          'use the contact methods shown on a provider\'s card to reach '
          'them directly. You can rate a provider after using their '
          'service.',
    ),
    _Faq(
      question: 'How do notifications work?',
      answer:
          'Soteria sends real-time push notifications for things that '
          'concern you directly: emergencies near you, updates on a case '
          'you\'re involved in, chat activity, and verification status '
          'changes. Review them anytime from the notification bell.',
    ),
    _Faq(
      question: 'Where are Posts and Courses?',
      answer:
          'Posts (emergency articles you can like, comment on and save) '
          'and Courses (links to trusted emergency-preparedness courses) '
          'live on the Soteria website alongside everything the app '
          'offers — find the link under Settings → Visit our Website.',
    ),
    _Faq(
      question: 'How do I change my password or update my profile?',
      answer:
          'Go to Settings → Edit Profile to update your details, or use '
          '"Forgot password" from the login screen to reset it by email or '
          'phone OTP.',
    ),
    _Faq(
      question: 'How is my location used?',
      answer:
          'Only to place your emergency report, show nearby marketplaces '
          'and providers, and match you with your community group. See '
          'Terms and Policies for the full details.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Card(
            elevation: 0,
            color: theme.colorScheme.primaryContainer.withOpacity(0.35),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 32),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Soteria is built by and for the community. If '
                      'something isn\'t working, or you just have a '
                      'question, you\'re in the right place.',
                      style: TextStyle(fontSize: 13.5, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _SectionTitle('Frequently Asked Questions'),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withOpacity(0.4)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (int i = 0; i < _faqs.length; i++) ...[
                  if (i != 0) const Divider(height: 1),
                  ExpansionTile(
                    title: Text(
                      _faqs[i].question,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedAlignment: Alignment.topLeft,
                    children: [
                      Text(
                        _faqs[i].answer,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: theme.textTheme.bodyMedium?.color?.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 28),
          _SectionTitle('Contact the Team'),
          const SizedBox(height: 4),
          Text(
            'Have a bug report, a feature idea, or something else entirely? '
            'Reach out directly — we usually reply fast.',
            style: TextStyle(fontSize: 13, color: theme.hintColor),
          ),
          const SizedBox(height: 12),
          _ContactCard(
            icon: Icons.phone_iphone_rounded,
            name: 'Heba Kheder',
            role: 'Flutter Developer (Mobile App)',
            contactLabel: 'hebahazab86@gmail.com',
            onTap: () => ExternalLinkLauncher.email(
              context,
              address: 'hebahazab86@gmail.com',
              subject: 'Soteria App — Support Request',
            ),
          ),
          const SizedBox(height: 10),
          _ContactCard(
            icon: Icons.language_rounded,
            name: 'Zein Alkhnaisee',
            role: 'Frontend Developer (Website)',
            contactLabel: '@Zein_Alkhnaisah on Telegram',
            onTap: () => ExternalLinkLauncher.telegram(context, username: 'Zein_Alkhnaisah'),
          ),
          const SizedBox(height: 10),
          _ContactCard(
            icon: Icons.dns_rounded,
            name: 'Yosef Aloosh',
            role: 'Backend Developer',
            contactLabel: '+963 981 997 427',
            onTap: () => ExternalLinkLauncher.phone(context, number: '+963981997427'),
          ),
        ],
      ),
    );
  }
}

class _Faq {
  final String question;
  final String answer;
  const _Faq({required this.question, required this.answer});
}

class _SectionTitle extends StatelessWidget {
  final String label;
  const _SectionTitle(this.label);

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final IconData icon;
  final String name;
  final String role;
  final String contactLabel;
  final VoidCallback onTap;

  const _ContactCard({
    required this.icon,
    required this.name,
    required this.role,
    required this.contactLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.cardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.dividerColor.withOpacity(0.4)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: theme.colorScheme.primary.withOpacity(0.12),
                child: Icon(icon, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                    const SizedBox(height: 2),
                    Text(role, style: TextStyle(fontSize: 12.5, color: theme.hintColor)),
                    const SizedBox(height: 4),
                    Text(
                      contactLabel,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: theme.hintColor),
            ],
          ),
        ),
      ),
    );
  }
}