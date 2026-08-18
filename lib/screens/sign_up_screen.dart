// EDITED — wired to POST /auth/register.
//
// CHANGED (this revision):
//  - Removed phone sign-up entirely (UI + validation). Email is now the
//    only sign-up method, so ContactMethodToggle, the phone field, and
//    the phone branch in _onSignUpPressed are all gone.
//  - Removed the Google / Facebook buttons (SocialLoginRow) — neither is
//    implemented on the backend.
//  - Full Name field: auto-capitalizes the first letter and the first
//    letter after each space, via `textCapitalization: TextCapitalization.words`.
//    This mirrors standard mobile-keyboard "capitalize words" behavior —
//    it's a typing convenience only (the user can still override it by
//    tapping shift / typing lowercase), it is NOT enforced by validation.
//    NOTE: if AuthTextField doesn't already forward a `textCapitalization`
//    param to its inner TextFormField, it needs a small addition — see
//    the chat message for the snippet.
//  - Added a short note under the Full Name field explaining the name
//    can't be changed later.
//  - Email field: added a real format check (the same pattern the HTML5
//    spec uses for <input type="email">), so obviously-fake addresses
//    (no domain, no TLD, double dots, etc.) are rejected client-side.
//  - Password field: added common password-strength rules (8+ characters,
//    upper + lower case, a digit, a special character) instead of the
//    old "6 characters, nothing else" check.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubits/auth/auth_cubit.dart';
import '../cubits/auth/auth_state.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/primary_button.dart';
import 'otp_verification_screen.dart';
import 'login_screen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool get _showConfirmPassword => _passwordController.text.isNotEmpty;

  // Same pattern browsers use for <input type="email"> (WHATWG HTML living
  // standard) — a good balance between "rejects obviously fake addresses"
  // and "doesn't reject real ones with unusual-but-valid characters".
  static final RegExp _emailRegex = RegExp(
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$",
  );

  static final RegExp _uppercaseRegex = RegExp(r'[A-Z]');
  static final RegExp _lowercaseRegex = RegExp(r'[a-z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');
  static final RegExp _specialCharRegex =
      RegExp(r'[!@#$%^&*(),.?:{}|<>_+\-=\[\]~`]');

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    if (value == null || value.trim().isEmpty) return 'Please enter your name';
    return null;
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Please enter your email';
    if (!_emailRegex.hasMatch(value.trim())) {
      return 'Enter a valid email address';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Please enter a password';
    if (value.length < 8) return 'Password must be at least 8 characters';
    if (!_uppercaseRegex.hasMatch(value)) {
      return 'Include at least one uppercase letter';
    }
    if (!_lowercaseRegex.hasMatch(value)) {
      return 'Include at least one lowercase letter';
    }
    if (!_digitRegex.hasMatch(value)) {
      return 'Include at least one number';
    }
    if (!_specialCharRegex.hasMatch(value)) {
      return 'Include at least one special character (e.g. ! @ # ?)';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (!_showConfirmPassword) return null;
    if (value != _passwordController.text) return 'Passwords do not match';
    return null;
  }

  void _onSignUpPressed(BuildContext context) {
    if (!_formKey.currentState!.validate()) return;

    context.read<AuthCubit>().register(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          passwordConfirmation: _confirmPasswordController.text,
        );
  }


   Widget _buildInfoText({
    Key? key,
    required String text,
    required String bold,
    required String suffix,
  }) {
    return Row(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(Icons.info_outline,
              size: 14, color: AppColors.textGrey),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textGrey, height: 1.4),
              children: [
                TextSpan(text: text),
                TextSpan(
                  text: bold,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: suffix),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => AuthCubit(),
      child: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state.status == AuthStatus.registerAwaitingOtp) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OtpVerificationScreen(
                  verificationType: OtpVerificationType.email,
                  destination: _emailController.text.trim(),
                  tempToken: state.tempToken!,
                ),
              ),
            );
          } else if (state.status == AuthStatus.failure &&
              state.errorMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.errorMessage!)),
            );
          }
        },
        builder: (context, state) {
          final isLoading = state.status == AuthStatus.loading;
          return Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 24),
                      RichText(
                        text: const TextSpan(
                          style: AppTextStyles.heading,
                          children: [
                            TextSpan(text: "Let's sign you up"),
                            TextSpan(text: '.', style: TextStyle(color: AppColors.primaryRed)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text('Welcome.', style: AppTextStyles.subtitle),
                      const SizedBox(height: 28),

                      const Text('Full Name', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: AppSpacing.smallGap),
                      AuthTextField(
                        controller: _nameController,
                        hintText: 'Your name',
                        icon: Icons.person_outline,
                        validator: _validateName,
                        textCapitalization: TextCapitalization.words,
                      ),
                      const SizedBox(height: 6),
                      _buildInfoText(
                        text: 'This name will be used across the app' ,
                        bold: 'and cannot be changed later',
                        suffix: '',
                      ),
                      const SizedBox(height: AppSpacing.fieldGap),

                      const Text('Email', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: AppSpacing.smallGap),
                      AuthTextField(
                        controller: _emailController,
                        hintText: 'Your email',
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        validator: _validateEmail,
                      ),
                      const SizedBox(height: AppSpacing.fieldGap),

                      const Text('Password', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: AppSpacing.smallGap),
                      AuthTextField(
                        controller: _passwordController,
                        hintText: 'Enter password',
                        icon: Icons.lock_outline,
                        obscureText: true,
                        validator: _validatePassword,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 6),

                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _showConfirmPassword
                            ? Padding(
                                padding: const EdgeInsets.only(top: AppSpacing.fieldGap),
                                child: AuthTextField(
                                  controller: _confirmPasswordController,
                                  hintText: 'Confirm password',
                                  icon: Icons.lock_outline,
                                  obscureText: true,
                                  validator: _validateConfirmPassword,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),

                      const SizedBox(height: 40),
                      PrimaryButton(
                        label: 'Sign up',
                        isLoading: isLoading,
                        onPressed: () => _onSignUpPressed(context),
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: RichText(
                          text: TextSpan(
                            style: AppTextStyles.footerText,
                            children: [
                              const TextSpan(text: 'Already a member? '),
                              TextSpan(
                                text: 'Log in',
                                style: AppTextStyles.linkRed,
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                                    );
                                  },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}