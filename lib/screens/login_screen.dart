// EDITED — wired to POST /auth/login.
//
// CHANGED (this revision):
//  - Removed phone login entirely (UI + validation). Email is now the
//    only login method, so ContactMethodToggle, the phone field, and the
//    phone branch in _onLoginPressed are all gone.
//  - Removed the Google / Facebook buttons (SocialLoginRow) — neither is
//    implemented on the backend.
//
// "Forgot password?" navigates to ForgotPasswordEmailScreen.
// On success, this pushes-and-clears to HomeScreen: swap that import if
// your actual home route differs.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubits/auth/auth_cubit.dart';
import '../cubits/auth/auth_state.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/primary_button.dart';
import 'forgot_password_email_screen.dart';
import 'home_screen.dart';
import 'sign_up_screen.dart';
import '../main.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Please enter your email';
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Please enter your password';
    return null;
  }

  void _onLoginPressed(BuildContext context) {
    if (!_formKey.currentState!.validate()) return;

    EmergencyAuthApp.authCubit.login(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Reuses the single shared AuthCubit instance from main.dart, so the
    // roles fetched during login survive after this screen is popped.
    return BlocConsumer<AuthCubit, AuthState>(
      bloc: EmergencyAuthApp.authCubit,
      listener: (context, state) {
        if (state.status == AuthStatus.loggedIn) {
          EmergencyAuthApp.trustVerificationCubit.loadMine();
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (_) => false,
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
                            TextSpan(text: "Let's sign you in"),
                            TextSpan(text: '.', style: TextStyle(color: AppColors.primaryRed)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text('Welcome back.', style: AppTextStyles.subtitle),
                      const SizedBox(height: 28),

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
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ForgotPasswordEmailScreen(),
                              ),
                            );
                          },
                          child: const Text('Forgot password?', style: AppTextStyles.linkRed),
                        ),
                      ),

                      const SizedBox(height: 40),
                      PrimaryButton(
                        label: 'Login',
                        isLoading: isLoading,
                        onPressed: () => _onLoginPressed(context),
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: RichText(
                          text: TextSpan(
                            style: AppTextStyles.footerText,
                            children: [
                              const TextSpan(text: 'Are you new here? '),
                              TextSpan(
                                text: 'Sign up',
                                style: AppTextStyles.linkRed,
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(builder: (_) => const SignUpScreen()),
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
      );
  }
}