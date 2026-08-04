//lib/screens/report_emergency_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../theme/app_theme.dart';
import '../widgets/emergency_type_grid.dart';
import '../widgets/severity_selector.dart';
import '../widgets/primary_button.dart';
import '../widgets/active_emergency_dialog.dart';
import '../cubits/emergency_report/emergency_report_cubit.dart';
import '../cubits/emergency_report/emergency_report_state.dart';
import 'location_picker_sheet.dart';
import 'emergency_submitted_dialog.dart';
import 'home_screen.dart';

/// CHANGED — now just a thin wrapper that creates the Cubit and hands off
/// to [_ReportEmergencyView]. Everything that needs to *read* the Cubit
/// (including from a plain method like a button's onPressed, not just a
/// builder callback) has to live below this point in the tree — that's
/// the whole reason for the split.
class ReportEmergencyScreen extends StatelessWidget {
  const ReportEmergencyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => EmergencyReportCubit(),
      child: const _ReportEmergencyView(),
    );
  }
}

class _ReportEmergencyView extends StatefulWidget {
  const _ReportEmergencyView();

  @override
  State<_ReportEmergencyView> createState() => _ReportEmergencyViewState();
}

class _ReportEmergencyViewState extends State<_ReportEmergencyView> {
  EmergencyType? _selectedType = EmergencyType.accident;
  SeverityLevel? _selectedSeverity;

  EmergencyLocation? _location;
  bool _locatingInProgress = true;
  String? _locationError;

  final TextEditingController _otherController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  bool get _canSubmit {
    if (_location == null) return false;
    if (_selectedType == null) return false;
    if (_selectedType == EmergencyType.other &&
        _otherController.text.trim().isEmpty) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _detectInitialLocation();
  }

  @override
  void dispose() {
    _otherController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _detectInitialLocation() async {
    setState(() {
      _locatingInProgress = true;
      _locationError = null;
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw 'Location services are turned off on this device.';
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw 'Location permission denied.';
        }
      }
      if (permission == LocationPermission.deniedForever) {
        throw 'Location permission is permanently denied. Enable it from Settings.';
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final placemarks =
          await placemarkFromCoordinates(position.latitude, position.longitude);
      final p = placemarks.isNotEmpty ? placemarks.first : null;

      if (!mounted) return;
      setState(() {
        _location = EmergencyLocation(
          country: p?.country ?? '',
          city: p?.locality?.isNotEmpty == true
              ? p!.locality!
              : (p?.subAdministrativeArea ?? ''),
          state: p?.administrativeArea ?? '',
          latitude: position.latitude,
          longitude: position.longitude,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _locationError = e.toString());
    } finally {
      if (mounted) setState(() => _locatingInProgress = false);
    }
  }

  Future<void> _openLocationPicker() async {
    final initial = _location ??
        const EmergencyLocation(
            country: '', city: '', state: '', latitude: 0, longitude: 0);
    final result = await showLocationPickerSheet(context, initial: initial);
    if (result != null) setState(() => _location = result);
  }

  String get _caseTypeValue {
    if (_selectedType == EmergencyType.other) {
      return 'Other: ${_otherController.text.trim()}';
    }
    return _selectedType!.name;
  }

  // CHANGED — `context` here belongs to _ReportEmergencyViewState, which
  // is a genuine descendant of the BlocProvider created above, so this
  // lookup now succeeds.
  void _submitReport() {
    if (!_canSubmit || _location == null) return;
    final cubit = context.read<EmergencyReportCubit>();
    if (cubit.state.status == EmergencyReportStatus.submitting) return;

    cubit.submit(
      caseType: _caseTypeValue,
      customText: _noteController.text,
      severity: _selectedSeverity?.apiValue,
      lat: _location!.latitude,
      lng: _location!.longitude,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<EmergencyReportCubit, EmergencyReportState>(
      listener: (context, state) {
        switch (state.status) {
          case EmergencyReportStatus.success:
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (_) => EmergencySubmittedDialog(
                onGoHome: () {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const HomeScreen()),
                  );
                },
              ),
            );
            break;
          case EmergencyReportStatus.activeCaseExists:
            showDialog(
              context: context,
              builder: (_) => ActiveEmergencyDialog(
                message: state.errorMessage ??
                    'You already have an active emergency.',
                onDismiss: () {
                  Navigator.of(context).pop();
                  context.read<EmergencyReportCubit>().reset();
                },
              ),
            );
            break;
          case EmergencyReportStatus.failure:
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  state.errorMessage ?? 'Something went wrong. Please try again.',
                ),
              ),
            );
            context.read<EmergencyReportCubit>().reset();
            break;
          default:
            break;
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF0F0F0),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: AppColors.background,
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding, 16, AppSpacing.screenPadding, 18),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(Icons.arrow_back,
                          color: AppColors.textDark, size: 24),
                    ),
                    const SizedBox(width: 14),
                    const Text(
                      'Report Emergency',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    20,
                    AppSpacing.screenPadding,
                    100,
                  ),
                  children: [
                    const _SectionLabel('Select Emergency type'),
                    const SizedBox(height: 14),
                    EmergencyTypeGrid(
                      selected: _selectedType,
                      onSelected: (type) => setState(() => _selectedType = type),
                      otherController: _otherController,
                    ),

                    const SizedBox(height: 28),
                    const _SectionLabel('Location'),
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: _locatingInProgress ? null : _openLocationPicker,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.location_on_outlined,
                                color: AppColors.textDark, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _locatingInProgress
                                  ? const Text('Detecting your location…',
                                      style: AppTextStyles.hint)
                                  : Text(
                                      _location?.formatted ??
                                          _locationError ??
                                          'Tap to set your location',
                                      style: AppTextStyles.inputText,
                                    ),
                            ),
                            if (_locatingInProgress)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            else
                              const Icon(Icons.edit_outlined,
                                  color: AppColors.textDark, size: 20),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),
                    const _SectionLabel('Severity Level', optionalSuffix: true),
                    const SizedBox(height: 14),
                    SeveritySelector(
                      selected: _selectedSeverity,
                      onChanged: (level) =>
                          setState(() => _selectedSeverity = level),
                    ),

                    const SizedBox(height: 28),
                    const _SectionLabel('Add a note', optionalSuffix: true),
                    const SizedBox(height: 14),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: TextField(
                        controller: _noteController,
                        maxLines: 4,
                        minLines: 3,
                        style: AppTextStyles.inputText,
                        decoration: const InputDecoration(
                          hintText: 'e.g. there is three cars in the accident',
                          hintStyle: AppTextStyles.hint,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 18, vertical: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding, 12, AppSpacing.screenPadding, 12),
            child: BlocBuilder<EmergencyReportCubit, EmergencyReportState>(
              builder: (context, state) {
                final isSubmitting = state.status == EmergencyReportStatus.submitting;
                return AnimatedBuilder(
                  animation: _otherController,
                  builder: (context, _) => PrimaryButton(
                    label: isSubmitting ? 'Submitting…' : 'Submit Report',
                    enabled: _canSubmit && !isSubmitting,
                    onPressed: _submitReport,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

extension _SeverityApiValue on SeverityLevel {
  String get apiValue {
    switch (this) {
      case SeverityLevel.mild:
        return 'low';
      case SeverityLevel.moderate:
        return 'medium';
      case SeverityLevel.severe:
        return 'high';
      case SeverityLevel.critical:
        return 'critical';
    }
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  final bool optionalSuffix;

  const _SectionLabel(this.text, {this.optionalSuffix = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              text,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            if (optionalSuffix) ...[
              const SizedBox(width: 6),
              const Padding(
                padding: EdgeInsets.only(bottom: 1),
                child: Text(
                  '(Optional)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.hintGrey,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        const Divider(color: AppColors.borderGrey, height: 1),
      ],
    );
  }
}