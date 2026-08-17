// lib/screens/settings_screen.dart
//
// Settings screen — shown when "Settings" is tapped in the bottom nav.
// Four sections: Account, Support & About, App settings, Actions.
// Fully scrollable, matching the Figma design exactly.
//
// EDITED — see notes near _onLogoutPressed / the "Reset password" tile
// below for what's wired to the backend and why.
//
// EDITED (NEW) — "Apply to become a rescuer" is now wired to
// POST /role-requests (see _onApplyRescuerTap below). That endpoint is
// shared by every role type the backend supports (rescuer, group_admin,
// publisher, instructor, seller, provider), so the tile stays hard-coded
// to role_type: "rescuer" and is only shown while the signed-in user
// doesn't already hold the rescuer role — see _hasRescuerRole. Once
// submitted it's a pending request reviewed by staff; the app doesn't
// poll for the outcome here (see help_support / notifications for that).
//
// Verification-dependent content (driven by VerificationStatus.instance):
//  • Account header  — verified: red star badge · unverified: "!NOT Verified"
//  • Account tiles   — verified: Edit profile, Reset password, Allow account
//                       rating · unverified: Edit profile, Reset password,
//                       Verify your account
//  • Actions tiles   — verified: Apply to become a rescuer (hidden once the
//                       user already has the rescuer role), Delete account,
//                       Log out · unverified: Delete account, Log out
//  Support & About and App settings, plus Delete account / Log out inside
//  Actions, are written once and shared byte-for-byte between both states.
//
// NOTE: VerificationStatus is still purely local — the Postman collection
// has no identity-verification endpoints yet, so "verified" here doesn't
// reflect anything the backend knows. Wire it up once those endpoints exist.
//
// Dialogs:
//  • _AllowRatingDialog — toggle with explanation copy (designed to match)
//  • _ApplyRescuerSheet — NEW — collects the doc link/experience the
//    Submit Role Request endpoint requires before calling it

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubits/auth/auth_cubit.dart';
import '../cubits/auth/auth_state.dart';
import '../core/token_storage.dart';
import '../cubits/password_reset/password_reset_cubit.dart';
import '../cubits/password_reset/password_reset_state.dart';
import 'edit_profile_screen.dart';
import 'reset_password_email_otp_screen.dart';
import 'reset_password_phone_screen.dart';
import 'account_verification_intro_screen.dart';
import 'login_screen.dart';
import '../repositories/auth_repository.dart';
import 'package:url_launcher/url_launcher.dart';
import 'help_support_screen.dart';
import 'terms_policies_screen.dart';
import '../cubits/ratings/ratings_cubit.dart';
import '../core/api_exception.dart';
import '../cubits/emergency_group/emergency_group_cubit.dart';
import '../repositories/role_request_repository.dart'; // NEW

class SettingsScreen extends StatefulWidget {
  // CHANGED — no more selectedNavIndex/onNavTap params. This screen used
  // to render its own Scaffold + bottom nav bar (as if it were a
  // standalone pushed route) and needed those to keep that nav bar in
  // sync. Now it's just body content living inside HomeScreen's
  // IndexedStack — HomeScreen owns the Scaffold, the nav bar, and all tab
  // switching. See home_screen.dart for the new structure.
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // ── Account toggles ────────────────────────────────────────────────────────
  bool _allowRating = true;
  // EDITED — there is still no GET /me endpoint, so we can't fetch the real
  // signed-up-with value from the backend. We read back whatever email was
  // cached locally at sign up / login time (see TokenStorage). Since
  // /auth/register is email-only right now, this is effectively always
  // true — kept as a field so it's a one-line change once phone accounts
  // exist on the backend.
  final bool _userSignedUpWithEmail = true;
  String _userEmail = '';
  final _tokenStorage = TokenStorage();
  final _ratingsCubit = RatingsCubit();

  // ── App settings ──────────────────────────────────────────────────────────
  String _selectedLanguage = 'English';
  final AuthRepository _authRepository = AuthRepository();
  // NEW — backs the "Apply to become a rescuer" flow.
  final RoleRequestRepository _roleRequestRepository = RoleRequestRepository();
  List<String> _roles = [];

  // NEW — the Submit Role Request endpoint is generic across role types
  // (rescuer, group_admin, publisher, instructor, seller, provider); this
  // screen only ever submits role_type: "rescuer", so the tile that starts
  // that flow should disappear once the user already holds the role.
  // Role names aren't guaranteed to come back with consistent casing from
  // the backend, hence the lowercase compare.
  bool get _hasRescuerRole =>
      _roles.map((r) => r.toLowerCase()).contains('rescuer');

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _ratingsCubit.close(); // NEW — add this line if dispose() already exists
    super.dispose();
  }

  Future<void> _loadProfile() async {
    // Fast local fallback so the UI isn't blank while the request is in flight.
    final cachedEmail = await _tokenStorage.readEmail();
    if (mounted && cachedEmail != null) {
      setState(() => _userEmail = cachedEmail);
    }

    try {
      final me = await _authRepository.getMe();
      if (!mounted) return;
      setState(() {
        _userEmail = me.email;
        _roles = me.roles;
      });
    } catch (_) {
      // Offline or token issue — keep showing the cached value.
    }
  }

  Future<void> _updateRatable(bool value) async {
    final previous = _allowRating;
    setState(() => _allowRating = value);
    try {
      final confirmed = await _ratingsCubit.setRatable(value);
      if (!mounted) return;
      if (confirmed != value) setState(() => _allowRating = confirmed);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _allowRating = previous);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  // ── Dialogs ────────────────────────────────────────────────────────────────

  /// Shows the Allow Account Rating dialog — same visual style as Anonymous.
  void _showRatingDialog() {
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.35),
      builder: (ctx) => _AllowRatingDialog(
        initialValue: _allowRating,
        onChanged: _updateRatable,
      ),
    );
  }

  /// Simple confirmation dialog for destructive actions (Log out, Delete).
  Future<bool> _showConfirmDialog({
    required String title,
    required String message,
    required String confirmLabel,
    Color confirmColor = AppColors.primaryRed,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(color: AppColors.textGrey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textGrey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              confirmLabel,
              style: TextStyle(
                color: confirmColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// Language picker bottom sheet.
  void _showLanguagePicker() {
    const languages = ['English', 'Arabic', 'French', 'Turkish', 'German'];
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderGrey,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'App language',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 8),
            ...languages.map(
              (lang) => ListTile(
                title: Text(lang),
                trailing: _selectedLanguage == lang
                    ? const Icon(Icons.check, color: AppColors.primaryRed)
                    : null,
                onTap: () {
                  setState(() => _selectedLanguage = lang);
                  Navigator.pop(ctx);
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // EDITED — POST /auth/password/forgot needs to run *before* we can show
  // ResetPasswordEmailOtpScreen (it now requires a temp_token). Uses a
  // throwaway PasswordResetCubit just to make that one call.
  Future<void> _onResetPasswordTap() async {
    if (!_userSignedUpWithEmail) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ResetPasswordPhoneScreen()),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final cubit = PasswordResetCubit();
    try {
      await cubit.requestOtp(_userEmail);
      if (!mounted) return;
      Navigator.pop(context); // close the loading dialog

      if (cubit.state.status == PasswordResetStatus.otpSent) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ResetPasswordEmailOtpScreen(
              email: _userEmail,
              tempToken: cubit.state.tempToken!,
            ),
          ),
        );
      } else if (cubit.state.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(cubit.state.errorMessage!)),
        );
      }
    } finally {
      cubit.close();
    }
  }

  // NEW — "Apply to become a rescuer". Collects the fields
  // POST /role-requests needs (submitted_docs, optional metadata), submits
  // with role_type hard-coded to "rescuer", and surfaces the backend's
  // message either way (including the 422 "already have a pending
  // request" case, which arrives as a plain ApiException.message).
  Future<void> _onApplyRescuerTap() async {
    final input = await showModalBottomSheet<_RescuerApplicationInput>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => const _ApplyRescuerSheet(),
    );
    if (input == null || !mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await _roleRequestRepository.submitRescuerRequest(
        submittedDocs: input.submittedDocs,
        yearsExperience: input.yearsExperience,
        specialization: input.specialization,
      );
      if (!mounted) return;
      Navigator.pop(context); // close the loading dialog
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Request submitted. You will be notified once reviewed.',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  Future<void> _onLogoutPressed() async {
    final confirmed = await _showConfirmDialog(
      title: 'Log out',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log out',
    );
    if (!confirmed || !mounted) return;

    // CHANGED — was `AuthCubit()` + `.close()`: a throwaway instance whose
    // onSessionStarted/onSessionEnded were never wired up (only
    // EmergencyAuthApp.authCubit, built once in main.dart, has those).
    // context.read<AuthCubit>() resolves to that SAME shared instance —
    // it's provided app-wide via BlocProvider<AuthCubit>.value in
    // main.dart — so logout() now actually triggers
    // availabilityCubit.reset()/trustVerificationCubit.reset()/
    // emergencyStatusCubit.reset(). Don't call .close() on it — it's
    // shared for the whole app's lifetime, not owned by this screen.
    await context.read<AuthCubit>().logout();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  /// Small red/grey "ON" / "OFF" pill shown next to a toggle-backed tile.
  Widget _pillBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    // CHANGED — no more Scaffold/bottomNavigationBar here; HomeScreen owns
    // those now (see home_screen.dart). This just returns the settings
    // content as a plain Container, filling whatever space HomeScreen's
    // IndexedStack gives it.
    return Container(
      color: const Color(0xFFF0F0F0),
      child: SafeArea(
        child: Column(
          children: [
            // ── Title ───────────────────────────────────────────────────────
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 20, 24, 16),
              child: Center(
                child: Text(
                  'Settings',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ),

            // ── Scrollable body ─────────────────────────────────────────────
            Expanded(
              child: BlocBuilder<AuthCubit, AuthState>(
                builder: (context, authState) {
                  final isVerified = authState.isTrusted;
                  // ── Account tiles ───────────────────────────────────────
                  // "Edit profile" and "Reset password" are shared — written
                  // once — for both verification states.
                  final accountTiles = <Widget>[
                    _SettingsTile(
                      icon: Icons.person_outline_rounded,
                      label: 'Edit profile',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EditProfileScreen(
                              groupId: context.read<EmergencyGroupCubit>().state.homeGroupInfo?.groupId,
                            ),
                          ),
                        );
                      },
                    ),
                    _SettingsTile(
                      icon: Icons.security_outlined,
                      label: 'Reset password',
                      onTap: _onResetPasswordTap,
                    ),
                    if (isVerified) ...[
                      _SettingsTile(
                        icon: Icons.star_border_rounded,
                        label: 'Allow account rating',
                        trailing: !_allowRating
                            ? _pillBadge('OFF', AppColors.textGrey)
                            : null,
                        onTap: _showRatingDialog,
                        showDivider: false,
                      ),
                    ] else
                      _SettingsTile(
                        icon: Icons.star_border_rounded,
                        label: 'Verify your account',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const AccountVerificationIntroScreen(),
                            ),
                          );
                        },
                        showDivider: false,
                      ),
                  ];

                  // ── Action tiles ────────────────────────────────────────
                  // "Delete account" and "Log out" are shared — written
                  // once — for both verification states.
                  final actionTiles = <Widget>[
                    // CHANGED — now also requires !_hasRescuerRole: the
                    // Submit Role Request endpoint is shared across every
                    // role type the backend supports, but this tile only
                    // ever submits role_type: "rescuer", so it has no
                    // reason to show once the user already holds that role.
                    if (isVerified && !_hasRescuerRole) ...[
                      _SettingsTile(
                        icon: Icons.theater_comedy_outlined,
                        label: 'Apply to become a rescuer',
                        onTap: _onApplyRescuerTap, // CHANGED — was a TODO stub
                      ),
                    ],
                    _SettingsTile(
                      icon: Icons.group_remove_outlined,
                      label: 'Delete account',
                      labelColor: AppColors.primaryRed,
                      onTap: () async {
                        final confirmed = await _showConfirmDialog(
                          title: 'Delete account',
                          message:
                              'This action is permanent and cannot be undone. '
                              'All your data will be removed.',
                          confirmLabel: 'Delete',
                        );
                        if (confirmed) {
                          // TODO: call delete account API — no such endpoint
                          // in the Postman collection yet.
                        }
                      },
                    ),
                    _SettingsTile(
                      icon: Icons.logout_rounded,
                      label: 'Log out',
                      labelColor: AppColors.primaryRed,
                      onTap: () => _onLogoutPressed(),
                      showDivider: false,
                    ),
                  ];

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      // ── ACCOUNT ───────────────────────────────────────────
                      _SectionHeader(
                        label: 'Account',
                        badge: isVerified
                            ? Container(
                                width: 22,
                                height: 22,
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryRed,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.star,
                                  color: Colors.white,
                                  size: 13,
                                ),
                              )
                            : const Text(
                                '!NOT Verified',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryRed,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                      _SettingsCard(items: accountTiles),

                      const SizedBox(height: 24),

                      // ── SUPPORT & ABOUT ─────────────────────────────────
                      // SHARED — identical for verified & unverified users.
                      const _SectionHeader(label: 'Support & About'),
                      const SizedBox(height: 8),
                      _SettingsCard(
                        items: [
                          _SettingsTile(
                            icon: Icons.help_outline_rounded,
                            label: 'Help & Support',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
                            ),
                          ),
                          _SettingsTile(
                            icon: Icons.info_outline_rounded,
                            label: 'Terms and Policies',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const TermsPoliciesScreen()),
                            ),
                          ),
                          _SettingsTile(
                            icon: Icons.language_rounded,
                            label: 'Visit our Website',
                            onTap: () async {
                              final Uri url = Uri.parse('https://genuine-rolypoly-3c6959.netlify.app');
                              try {
                                final launched = await launchUrl(url, mode: LaunchMode.externalApplication);
                                if (!launched && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text("Couldn't open the website.")),
                                  );
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text("Couldn't open the website.")),
                                  );
                                }
                              }
                            },
                            showDivider: false,
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── APP SETTINGS ────────────────────────────────────
                      // SHARED — identical for verified & unverified users.
                      const _SectionHeader(label: 'App settings'),
                      const SizedBox(height: 8),
                      _SettingsCard(
                        items: [
                          _SettingsTile(
                            icon: Icons.translate_rounded,
                            label: 'App language',
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _selectedLanguage,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: AppColors.textGrey,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textGrey,
                                  size: 20,
                                ),
                              ],
                            ),
                            onTap: _showLanguagePicker,
                            showDivider: false,
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── ACTIONS ─────────────────────────────────────────
                      const _SectionHeader(label: 'Actions'),
                      const SizedBox(height: 8),
                      _SettingsCard(items: actionTiles),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Allow Account Rating Dialog  (designed to match Anonymous dialog style)
// ════════════════════════════════════════════════════════════════════════════

class _AllowRatingDialog extends StatefulWidget {
  final bool initialValue;
  final ValueChanged<bool> onChanged;

  const _AllowRatingDialog({
    required this.initialValue,
    required this.onChanged,
  });

  @override
  State<_AllowRatingDialog> createState() => _AllowRatingDialogState();
}

class _AllowRatingDialogState extends State<_AllowRatingDialog> {
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = widget.initialValue;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final maxWidth = size.width < 400 ? size.width * 0.9 : 380.0;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: size.width * 0.06,
        vertical: size.height * 0.05,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: size.height * 0.85),
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: size.width * 0.06, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Allow other community members\nto rate your account based on\nyour activity and helpfulness',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Flexible(
                      child: Text(
                        'Allow account rating',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                    Switch(
                      value: _enabled,
                      onChanged: (val) {
                        setState(() => _enabled = val);
                        widget.onChanged(val);
                      },
                      activeColor: Colors.white,
                      activeTrackColor: AppColors.primaryRed,
                      inactiveThumbColor: Colors.white,
                      inactiveTrackColor: AppColors.borderGrey,
                      thumbColor: WidgetStateProperty.all(Colors.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Your rating is visible to other users and reflects '
                'how the community perceives your contributions '
                'during emergency situations',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.textGrey, height: 1.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Apply to become a rescuer — bottom sheet (NEW)
//
// Collects what POST /role-requests needs for role_type: "rescuer":
// a required submitted_docs URL, plus optional years_experience /
// specialization that get folded into metadata. Pops the collected values
// back to _onApplyRescuerTap, which does the actual API call so this
// widget stays purely about the form.
// ════════════════════════════════════════════════════════════════════════════

class _RescuerApplicationInput {
  final String submittedDocs;
  final int? yearsExperience;
  final String? specialization;

  const _RescuerApplicationInput({
    required this.submittedDocs,
    this.yearsExperience,
    this.specialization,
  });
}

class _ApplyRescuerSheet extends StatefulWidget {
  const _ApplyRescuerSheet();

  @override
  State<_ApplyRescuerSheet> createState() => _ApplyRescuerSheetState();
}

class _ApplyRescuerSheetState extends State<_ApplyRescuerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _docsController = TextEditingController();
  final _experienceController = TextEditingController();
  final _specializationController = TextEditingController();

  @override
  void dispose() {
    _docsController.dispose();
    _experienceController.dispose();
    _specializationController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final years = _experienceController.text.trim();
    final specialization = _specializationController.text.trim();
    Navigator.pop(
      context,
      _RescuerApplicationInput(
        submittedDocs: _docsController.text.trim(),
        yearsExperience: years.isEmpty ? null : int.tryParse(years),
        specialization: specialization.isEmpty ? null : specialization,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderGrey,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Apply to become a rescuer',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Share a link to a certificate or credential and a bit about '
              'your experience — our team will review it and get back to '
              'you.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textGrey, height: 1.5),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _docsController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Certificate / document URL',
                hintText: 'https://…',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final v = value?.trim() ?? '';
                if (v.isEmpty) return 'Please add a link to your document.';
                final uri = Uri.tryParse(v);
                if (uri == null || !uri.isAbsolute) {
                  return 'Please enter a valid URL.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _experienceController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Years of experience (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _specializationController,
              decoration: const InputDecoration(
                labelText: 'Specialization (optional)',
                hintText: 'e.g. firefighting, first aid, water rescue',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryRed,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Submit request',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Shared private helpers
// ════════════════════════════════════════════════════════════════════════════

class _SectionHeader extends StatelessWidget {
  final String label;
  final Widget? badge;

  const _SectionHeader({required this.label, this.badge});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        if (badge != null) ...[
          const SizedBox(width: 6),
          badge!,
        ],
      ],
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> items;

  const _SettingsCard({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFE8E8E8),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: items),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? labelColor;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool showDivider;

  const _SettingsTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.labelColor,
    this.trailing,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                Icon(icon, size: 24, color: AppColors.textDark),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: labelColor ?? AppColors.textDark,
                    ),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
        if (showDivider)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Divider(
              height: 1,
              thickness: 1,
              color: AppColors.borderGrey.withOpacity(0.6),
            ),
          ),
      ],
    );
  }
}