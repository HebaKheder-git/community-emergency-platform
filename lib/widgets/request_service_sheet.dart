import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../theme/app_theme.dart';

/// Bottom sheet for the "Request Now" flow.
///
/// Collects the requester's location (auto-detected via device GPS —
/// the exact same approach ServicesCubit.selectNearby already uses, so
/// no new dependency), an optional note, and a date/time, then hands
/// everything back through [onSubmit].
///
/// NOTE: I don't have location_map_picker.dart / location_picker_sheet.dart,
/// which may already do this more nicely elsewhere in the app (e.g. for
/// reporting an emergency). If so, send me that file and I can swap this
/// sheet to reuse it instead of duplicating the GPS logic here.
class RequestServiceSheet extends StatefulWidget {
  final String serviceName;

  /// Returns true on success (booking created) — the sheet closes itself
  /// when this resolves true.
  final Future<bool> Function({
    required double latitude,
    required double longitude,
    required String city,
    String? notes,
    required DateTime scheduledAt,
  }) onSubmit;

  const RequestServiceSheet({
    super.key,
    required this.serviceName,
    required this.onSubmit,
  });

  @override
  State<RequestServiceSheet> createState() => _RequestServiceSheetState();
}

class _RequestServiceSheetState extends State<RequestServiceSheet> {
  bool _isLocating = true;
  String? _locationError;
  double? _latitude;
  double? _longitude;
  final _cityController = TextEditingController();
  final _notesController = TextEditingController();
  DateTime _scheduledAt = DateTime.now().add(const Duration(hours: 1));
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _resolveLocation();
  }

  @override
  void dispose() {
    _cityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _resolveLocation() async {
    setState(() {
      _isLocating = true;
      _locationError = null;
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw 'Location services are turned off on this device.';
      }

      var permission = await Geolocator.checkPermission();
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
      _latitude = position.latitude;
      _longitude = position.longitude;

      try {
        final placemarks = await placemarkFromCoordinates(_latitude!, _longitude!);
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          _cityController.text = (p.locality?.isNotEmpty ?? false)
              ? p.locality!
              : (p.administrativeArea ?? '');
        }
      } catch (_) {
        // Non-fatal — user can still type the city manually.
      }

      if (mounted) setState(() => _isLocating = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLocating = false;
        _locationError = e is String ? e : 'Could not determine your location.';
      });
    }
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _submit() async {
    if (_latitude == null || _longitude == null) {
      setState(() => _locationError = _locationError ?? 'Could not determine your location.');
      return;
    }
    if (_cityController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please enter your city.')));
      return;
    }
    setState(() => _isSubmitting = true);
    final ok = await widget.onSubmit(
      latitude: _latitude!,
      longitude: _longitude!,
      city: _cityController.text.trim(),
      notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
      scheduledAt: _scheduledAt,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) Navigator.of(context).pop(true);
  }

  String _formatScheduled(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}   ${two(dt.hour)}:${two(dt.minute)}';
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Request "${widget.serviceName}"',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryRed,
            ),
          ),
          const SizedBox(height: 16),
          if (_isLocating)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text('Detecting your location…'),
                ],
              ),
            )
          else if (_locationError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(_locationError!, style: const TextStyle(color: Colors.red)),
                  ),
                  TextButton(onPressed: _resolveLocation, child: const Text('Retry')),
                ],
              ),
            ),
          TextField(
            controller: _cityController,
            decoration: const InputDecoration(labelText: 'City'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Notes (optional)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDateTime,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'When do you need this?'),
              child: Text(_formatScheduled(_scheduledAt)),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: (_isLocating || _isSubmitting) ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryRed,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Send Request'),
          ),
        ],
      ),
    );
  }
}