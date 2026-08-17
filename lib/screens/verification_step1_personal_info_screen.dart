// lib/screens/verification_step1_personal_info_screen.dart
//
// EDITED (this pass):
//  - REMOVED First Name / Last Name fields entirely — they were never sent
//    to the backend (confirmed: the old _onNextPressed() never forwarded
//    them to Step 2), so they were dead UI. Nothing downstream needs to
//    change because of this removal.
//  - REPLACED the single "face photo" capture with TWO required,
//    camera-only captures:
//      1. _facePhoto        — straight face photo (front camera)
//      2. _idHoldingPhoto   — photo of the user holding their ID card
//                             (front camera, so they can see themselves
//                             holding the card up while shooting)
//    Both use ImagePicker(source: ImageSource.camera) — there is
//    deliberately NO gallery option, so a picked image is always a fresh
//    camera capture.
//  - These two photos are now passed to Step 2 as two DISTINCT paths
//    (facePhotoPath / idHoldingPhotoPath) instead of one path reused for
//    both `verification_photo` and `holding_id_photo`. Each is meant to be
//    submitted to its own dedicated API endpoint rather than bundled into
//    one multipart request under two field names.
//
//    ⚠️ DOWNSTREAM TODO — NOT done in this file, needs the following
//    files to do correctly (their content wasn't available to edit here):
//      • lib/screens/verification_step2_document_screen.dart
//          — its constructor currently takes a single `facePhotoPath`;
//            it needs a second required `idHoldingPhotoPath` param.
//      • lib/cubits/trust_verification/trust_verification_cubit.dart
//      • lib/repositories/trust_verification_repository.dart
//          — wherever the multipart submit call is built, it needs to
//            call two separate endpoints (one per photo) instead of
//            attaching both under verification_photo / holding_id_photo
//            in a single request.
//
// [isEditing] is passed in as true when this screen is reached from
// VerificationPromptCard while a request is already `pending`/`rejected`,
// so Step 2 knows to call resubmit() (PUT) instead of submit() (POST).

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';
import '../widgets/primary_button.dart';
import '../widgets/verification_step_indicator.dart';
import 'verification_step2_document_screen.dart';

class VerificationStep1PersonalInfoScreen extends StatefulWidget {
  final bool isEditing;

  const VerificationStep1PersonalInfoScreen({super.key, this.isEditing = false});

  @override
  State<VerificationStep1PersonalInfoScreen> createState() =>
      _VerificationStep1PersonalInfoScreenState();
}

class _VerificationStep1PersonalInfoScreenState
    extends State<VerificationStep1PersonalInfoScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nationalIdController = TextEditingController();
  final _dayController = TextEditingController();
  final _monthController = TextEditingController();
  final _yearController = TextEditingController();

  final _dayFocus = FocusNode();
  final _monthFocus = FocusNode();
  final _yearFocus = FocusNode();

  final _picker = ImagePicker();

  // NEW — two distinct, required, camera-only captures.
  File? _facePhoto; // sent to the face-photo endpoint
  File? _idHoldingPhoto; // sent to the holding-ID-photo endpoint

  bool _dobTouched = false; // shows the DOB tip once any DOB field is touched

  @override
  void initState() {
    super.initState();
    _dayFocus.addListener(_onDobFocusChange);
    _monthFocus.addListener(_onDobFocusChange);
    _yearFocus.addListener(_onDobFocusChange);
  }

  void _onDobFocusChange() {
    if (_dayFocus.hasFocus || _monthFocus.hasFocus || _yearFocus.hasFocus) {
      if (!_dobTouched) setState(() => _dobTouched = true);
    }
  }

  @override
  void dispose() {
    _nationalIdController.dispose();
    _dayController.dispose();
    _monthController.dispose();
    _yearController.dispose();
    _dayFocus.dispose();
    _monthFocus.dispose();
    _yearFocus.dispose();
    super.dispose();
  }

  // Captures the plain face photo via the front camera — confirms the user
  // is a real human. Camera only; no gallery picker is wired up.
  Future<void> _pickFacePhoto() async {
    final picked = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
    );
    if (picked == null) return;
    setState(() => _facePhoto = File(picked.path));
  }

  // NEW — captures a second, separate photo: the user holding their ID
  // card up to the camera. Also camera-only (front camera, so the user can
  // see themselves and the card while framing the shot).
  Future<void> _pickIdHoldingPhoto() async {
    final picked = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
    );
    if (picked == null) return;
    setState(() => _idHoldingPhoto = File(picked.path));
  }

  bool get _canProceed {
    return _nationalIdController.text.trim().isNotEmpty &&
        _facePhoto != null &&
        _idHoldingPhoto != null && // NEW
        _dayController.text.trim().isNotEmpty &&
        _monthController.text.trim().isNotEmpty &&
        _yearController.text.trim().length == 4;
  }

  void _onNextPressed() {
    if (!_formKey.currentState!.validate()) return;
    if (_facePhoto == null || _idHoldingPhoto == null) return; // guarded by _canProceed already

    final birthDate = DateTime(
      int.parse(_yearController.text),
      int.parse(_monthController.text),
      int.parse(_dayController.text),
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VerificationStep2DocumentScreen(
          isEditing: widget.isEditing,
          nationalId: _nationalIdController.text.trim(),
          birthDate: birthDate,
          facePhotoPath: _facePhoto!.path,
          idHoldingPhotoPath: _idHoldingPhoto!.path, // NEW — was previously reused facePhotoPath
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                  vertical: 20,
                ),
                child: Form(
                  key: _formKey,
                  onChanged: () => setState(() {}),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Step indicator
                      const VerificationStepIndicator(currentStep: 1),
                      const SizedBox(height: 32),

                      // ── National ID ──────────────────────────────────────
                      const Text('National ID', style: _labelStyle),
                      const SizedBox(height: 8),
                      _buildNameField(
                        controller: _nationalIdController,
                        hint: 'Your national ID number',
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter your national ID'
                            : null,
                      ),
                      const SizedBox(height: 6),
                      _buildInfoText(
                        text: 'Your national ID can ',
                        bold: 'never be changed',
                        suffix: ' once your account is verified.',
                      ),
                      const SizedBox(height: 20),

                      // ── Date of Birth ────────────────────────────────────
                      const Text('Date Of Birth', style: _labelStyle),
                      const SizedBox(height: 8),
                      _buildDobRow(),
                      const SizedBox(height: 6),

                      // CHANGED — tip now explains DOB is used for
                      // verification purposes only, not that it's locked
                      // in place.
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _dobTouched
                            ? _buildInfoText(
                                key: const ValueKey('dob_warning'),
                                text: 'Your date of birth is used only to ',
                                bold: 'verify your identity',
                                suffix:
                                    ' and confirm you meet age requirements — it isn\'t published on your profile.',
                              )
                            : const SizedBox.shrink(key: ValueKey('dob_empty')),
                      ),
                      const SizedBox(height: 28),

                      // ── Face photo ───────────────────────────────────────
                      const Text('Face Photo', style: _labelStyle),
                      const SizedBox(height: 6),
                      _buildInfoText(
                        text: "A quick photo of your face — just to ",
                        bold: "confirm you're a real person",
                        suffix:
                            '. Kept private and never shown to other members.',
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: _buildPhotoBox(
                          photo: _facePhoto,
                          onTap: _pickFacePhoto,
                          icon: Icons.face_retouching_natural,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // ── Photo holding ID ─────────────────────────────── NEW
                      const Text('Photo Holding Your ID', style: _labelStyle),
                      const SizedBox(height: 6),
                      _buildInfoText(
                        text: "Hold your ID card next to your face and ",
                        bold: "take a photo with your camera",
                        suffix:
                            '. Gallery uploads aren\'t accepted for this step.',
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: _buildPhotoBox(
                          photo: _idHoldingPhoto,
                          onTap: _pickIdHoldingPhoto,
                          icon: Icons.badge_outlined,
                        ),
                      ),

                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),

            // ── Sticky Next button ──────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                0,
                AppSpacing.screenPadding,
                24,
              ),
              child: PrimaryButton(
                label: 'Next',
                enabled: _canProceed,
                onPressed: _onNextPressed,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  // Generic circular photo capture box, reused for both the face photo and
  // the ID-holding photo.
  Widget _buildPhotoBox({
    required File? photo,
    required VoidCallback onTap,
    required IconData icon,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 140,
        height: 140,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.borderGrey, width: 1.5),
          color: AppColors.background,
        ),
        child: ClipOval(
          child: photo != null
              ? Image.file(photo, fit: BoxFit.cover)
              : Icon(icon, size: 48, color: AppColors.textGrey),
        ),
      ),
    );
  }

  Widget _buildNameField({
    required TextEditingController controller,
    required String hint,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      style: AppTextStyles.inputText,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.hint,
        filled: true,
        fillColor: AppColors.background,
        contentPadding:
            const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: const BorderSide(color: AppColors.borderGrey),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: const BorderSide(color: AppColors.borderGrey),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide:
              const BorderSide(color: AppColors.primaryRed, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: const BorderSide(color: Colors.redAccent),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
      ),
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

  Widget _buildDobRow() {
    return Row(
      children: [
        // Day
        _DobBox(
          controller: _dayController,
          focusNode: _dayFocus,
          hint: 'DD',
          maxLength: 2,
          onChanged: (_) {
            if (_dayController.text.length == 2) {
              FocusScope.of(context).requestFocus(_monthFocus);
            }
            setState(() {});
          },
        ),
        const SizedBox(width: 12),
        // Month
        _DobBox(
          controller: _monthController,
          focusNode: _monthFocus,
          hint: 'MM',
          maxLength: 2,
          onChanged: (_) {
            if (_monthController.text.length == 2) {
              FocusScope.of(context).requestFocus(_yearFocus);
            }
            setState(() {});
          },
        ),
        const SizedBox(width: 12),
        // Year — wider
        _DobBox(
          controller: _yearController,
          focusNode: _yearFocus,
          hint: 'YYYY',
          maxLength: 4,
          flex: 2,
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }
}

// ── Sub-widget: individual DOB box ─────────────────────────────────────────

class _DobBox extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final int maxLength;
  final int flex;
  final ValueChanged<String>? onChanged;

  const _DobBox({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.maxLength,
    this.flex = 1,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        maxLength: maxLength,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: onChanged,
        style: AppTextStyles.inputText,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: AppTextStyles.hint.copyWith(fontSize: 14),
          counterText: '',
          filled: true,
          fillColor: AppColors.background,
          contentPadding:
              const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.borderGrey),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.borderGrey),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide:
                const BorderSide(color: AppColors.primaryRed, width: 1.5),
          ),
        ),
      ),
    );
  }
}

// ── Text style constant ─────────────────────────────────────────────────────
const TextStyle _labelStyle = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w700,
  color: AppColors.textDark,
);