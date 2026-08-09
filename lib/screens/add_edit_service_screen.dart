import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import '../theme/app_theme.dart';
import '../core/api_exception.dart';
import '../models/service.dart';
import '../cubits/services/services_cubit.dart';
import '../cubits/services/services_state.dart';

/// Add a new service, or edit-and-resubmit an existing one — entirely
/// in-app. Replaces the old "opens the website" flow.
///
///  - [existing] == null      -> POST /services   ("Submit Service (Pending)")
///  - [existing] != null      -> PATCH /services/{id} ("Update / Resubmit Service")
///
/// ⚠️ STYLING NOTE: I don't have app_theme.dart, auth_text_field.dart,
/// primary_button.dart, or location_map_picker.dart, so the fields and
/// buttons below are plain Material widgets styled to match the colors
/// already visible elsewhere in your code (AppColors.primaryRed /
/// textGrey / textDark / borderGrey). Swap in AuthTextField / PrimaryButton
/// / LocationMapPicker if you want pixel-exact consistency — nothing about
/// the data collected or submitted depends on which widgets render it.
class AddEditServiceScreen extends StatefulWidget {
  final ServicesCubit cubit;
  final ServiceModel? existing;

  const AddEditServiceScreen({super.key, required this.cubit, this.existing});

  bool get isEditing => existing != null;

  @override
  State<AddEditServiceScreen> createState() => _AddEditServiceScreenState();
}

class _AddEditServiceScreenState extends State<AddEditServiceScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _cityController;
  late final TextEditingController _phoneController;

  int? _categoryId;
  double? _latitude;
  double? _longitude;
  bool _resolvingLocation = false;
  final List<AvailabilitySlot> _availability = [];

  static const List<String> _kDays = [
    'sunday',
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _cityController = TextEditingController(text: existing?.city ?? '');
    _phoneController = TextEditingController(text: existing?.contactPhone ?? '');
    _categoryId = existing?.categoryId;
    _latitude = existing?.latitude;
    _longitude = existing?.longitude;
    if (existing != null) _availability.addAll(existing.availability);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _resolvingLocation = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw 'Location services are turned off on this device.';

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
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is String ? e : 'Could not determine your location.')),
      );
    } finally {
      if (mounted) setState(() => _resolvingLocation = false);
    }
  }

  String _fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _addAvailabilitySlot() async {
    String day = _kDays.first;
    TimeOfDay from = const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay to = const TimeOfDay(hour: 17, minute: 0);

    final result = await showModalBottomSheet<AvailabilitySlot>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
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
                    const Text(
                      'Add availability',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryRed,
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: day,
                      decoration: const InputDecoration(
                        labelText: 'Day',
                        border: OutlineInputBorder(),
                      ),
                      items: _kDays
                          .map((d) => DropdownMenuItem(
                                value: d,
                                child: Text('${d[0].toUpperCase()}${d.substring(1)}'),
                              ))
                          .toList(),
                      onChanged: (v) => setSheetState(() => day = v ?? day),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked =
                                  await showTimePicker(context: context, initialTime: from);
                              if (picked != null) setSheetState(() => from = picked);
                            },
                            child: Text('From ${_fmtTime(from)}'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked =
                                  await showTimePicker(context: context, initialTime: to);
                              if (picked != null) setSheetState(() => to = picked);
                            },
                            child: Text('To ${_fmtTime(to)}'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.pop(
                        sheetContext,
                        AvailabilitySlot(day: day, from: _fmtTime(from), to: _fmtTime(to)),
                      ),
                      child: const Text('Add'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (result != null) {
      setState(() => _availability.add(result));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please select a category.')));
      return;
    }
    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please set a location — tap "Use current location".')),
      );
      return;
    }

    try {
      if (widget.isEditing) {
        await widget.cubit.updateService(
          serviceId: widget.existing!.id,
          categoryId: _categoryId,
          name: _nameController.text.trim(),
          latitude: _latitude,
          longitude: _longitude,
          city: _cityController.text.trim(),
          contactPhone: _phoneController.text.trim(),
          availability: _availability,
        );
      } else {
        await widget.cubit.submitService(
          categoryId: _categoryId!,
          name: _nameController.text.trim(),
          latitude: _latitude!,
          longitude: _longitude!,
          city: _cityController.text.trim(),
          contactPhone: _phoneController.text.trim(),
          availability: _availability,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.white,
      );

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: widget.cubit,
      child: Scaffold(
        backgroundColor: const Color(0xFFF0F0F0),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          foregroundColor: AppColors.textDark,
          title: Text(widget.isEditing ? 'Edit Service' : 'Add a Service'),
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              children: [
                BlocBuilder<ServicesCubit, ServicesState>(
                  builder: (context, state) {
                    return DropdownButtonFormField<int>(
                      value: _categoryId,
                      decoration: _decoration('Category'),
                      items: state.categories
                          .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                          .toList(),
                      onChanged: (v) => setState(() => _categoryId = v),
                      validator: (v) => v == null ? 'Required' : null,
                    );
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  decoration: _decoration('Service name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _cityController,
                  decoration: _decoration('City'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: _decoration('Contact phone'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderGrey),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _latitude != null && _longitude != null
                              ? '${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}'
                              : 'No location set',
                          style: const TextStyle(color: AppColors.textDark, fontSize: 14),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _resolvingLocation ? null : _useCurrentLocation,
                        icon: _resolvingLocation
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location, size: 18),
                        label: const Text('Use current location'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Text(
                      'Availability',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryRed,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _addAvailabilitySlot,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add slot'),
                    ),
                  ],
                ),
                if (_availability.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No availability added yet (optional).',
                      style: TextStyle(color: AppColors.textGrey, fontSize: 13),
                    ),
                  ),
                ..._availability.asMap().entries.map((entry) {
                  final slot = entry.value;
                  final day =
                      slot.day.isEmpty ? '' : '${slot.day[0].toUpperCase()}${slot.day.substring(1)}';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.borderGrey),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text('$day  ${slot.from} – ${slot.to}')),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18, color: AppColors.textGrey),
                          onPressed: () => setState(() => _availability.removeAt(entry.key)),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 24),
                BlocBuilder<ServicesCubit, ServicesState>(
                  builder: (context, state) {
                    return ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: state.isSubmittingService ? null : _submit,
                      child: state.isSubmittingService
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(widget.isEditing ? 'Resubmit for review' : 'Submit service'),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}