import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../theme/app_theme.dart';
import '../widgets/service_provider_card.dart';
import '../widgets/filter_dropdown.dart';
import '../widgets/unverified_access_notice.dart';
import '../models/service_provider.dart';
import '../models/service.dart';
import '../cubits/auth/auth_cubit.dart';
import '../cubits/auth/auth_state.dart';
import '../cubits/services/services_cubit.dart';
import '../cubits/services/services_state.dart';
import 'add_edit_service_screen.dart'; 
import '../core/token_storage.dart';
import '../models/booking.dart';
import '../cubits/bookings/bookings_cubit.dart';
import '../widgets/request_service_sheet.dart';
import 'my_bookings_screen.dart';
import 'service_detail_sheet.dart';
import '../cubits/emergency_group/emergency_group_cubit.dart';

/// ⚠️ CONFIRM WITH BACKEND — this is NOT "ServicesMgr" (that's the
/// dashboard/staff role for reviewing submissions, per the Postman
/// collection: "Dashboard (admin|ServicesMgr)"). This should be whatever
/// role Yosef's backend actually assigns to a user once their own service
/// submission is approved. Ask Yosef, then fix this one line.
const String provider = 'provider'; // <-- confirmed with backend

// CHANGED — no longer used. Submitting/editing a service now happens
// entirely in-app via AddEditServiceScreen (POST/PATCH /services), so the
// website-redirect constant and its launcher have been removed.

class ServiceProvidersScreen extends StatefulWidget {
  final ValueNotifier<int>? openMyServicesSignal;
  const ServiceProvidersScreen({super.key, this.openMyServicesSignal});

  @override
  State<ServiceProvidersScreen> createState() => _ServiceProvidersScreenState();
}

class _ServiceProvidersScreenState extends State<ServiceProvidersScreen>
    with WidgetsBindingObserver {
  late final ServicesCubit _cubit;
  late final BookingsCubit _bookingsCubit; // CHANGED — no longer created here
  int? _currentUserId; 
  // NEW — used to hide "Request Now" on your own services
  // late final LocationCubit _locationCubit;

  @override
  void initState() {
    super.initState();
    widget.openMyServicesSignal?.addListener(_onOpenMyServicesSignal);
    WidgetsBinding.instance.addObserver(this);
    _cubit = ServicesCubit()
      ..loadFilters()
      ..selectHomeGroup(); // default source shown on first open
    _bookingsCubit = context.read<BookingsCubit>(); // CHANGED — shared instance from HomeScreen
    //_bookingsCubit.loadMyBookings(); // NEW — so tapping a card has group context ready
    TokenStorage().readId().then((id) { // NEW
      if (mounted) setState(() => _currentUserId = id);
    });
    // _locationCubit = LocationCubit()..loadLocation();
  }

  void _onOpenMyServicesSignal() {
    if (mounted) _openMyServices();
  }

  @override
  void dispose() {
    widget.openMyServicesSignal?.removeListener(_onOpenMyServicesSignal);
    WidgetsBinding.instance.removeObserver(this);
    _cubit.close();
    //_bookingsCubit.close(); // NEW
    // _locationCubit.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Requesting location permission (see ServicesCubit._fetchUsingDeviceLocation)
    // pops a native OS dialog, which itself triggers a paused->resumed
    // transition here mid-fetch. Skip in that case instead of firing a
    // redundant, overlapping refresh.
    if (_cubit.state.isLoadingList) {
      debugPrint('[ServiceProvidersScreen] App resumed mid-fetch — skipping refresh');
      return;
    }
    debugPrint('[ServiceProvidersScreen] App resumed — refreshing role + filters');
    context.read<AuthCubit>().fetchMe();
    _cubit.loadFilters();
  }

  // NEW — opens the in-app "Add a Service" form (POST /services). Replaces
  // the old _openServiceCreationSite() that launched the website.
  Future<void> _openAddService() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddEditServiceScreen(cubit: _cubit)),
    );
    if (result == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Service submitted for review.')));
    }
  }

  // NEW — opens the in-app "Edit Service" form (PATCH /services/{id}),
  // pre-filled from a service the user already owns.
  Future<void> _openEditService(ServiceModel service) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddEditServiceScreen(cubit: _cubit, existing: service),
      ),
    );
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service updated and resubmitted for review.')),
      );
    }
  }

  void _openMyServices() {
    _cubit.loadMyServices();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return BlocProvider.value(
          value: _cubit,
          child: DraggableScrollableSheet(
            initialChildSize: 0.75,
            minChildSize: 0.4,
            maxChildSize: 0.95,
            expand: false,
            builder: (ctx, scrollController) {
              return SafeArea(
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'My Services',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryRed,
                          ),
                        ),
                      ),
                    ),
                    // NEW — tells people the cards are tappable now that
                    // there's no separate "Edit" button on each card.
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Tap a service to edit and resubmit it.',
                          style: TextStyle(fontSize: 12.5, color: AppColors.textGrey),
                        ),
                      ),
                    ),
                    Expanded(
                      child: BlocBuilder<ServicesCubit, ServicesState>(
                        builder: (context, state) {
                          if (state.isLoadingMyServices) {
                            return const Center(
                              child: CircularProgressIndicator(
                                color: AppColors.primaryRed,
                              ),
                            );
                          }
                          if (state.myServicesError != null) {
                            return Center(
                              child: Text(
                                state.myServicesError!,
                                style: const TextStyle(color: AppColors.textGrey),
                              ),
                            );
                          }
                          if (state.myServices.isEmpty) {
                            return const Center(
                              child: Text(
                                "You haven't added any services yet.",
                                style: TextStyle(color: AppColors.textGrey),
                              ),
                            );
                          }
                          final providers =
                              state.myServices.map(ServiceProvider.fromServiceModel).toList();
                          return ListView.separated(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                            itemCount: providers.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 16),
                            itemBuilder: (context, index) {
                              final rawService = state.myServices[index];
                              return InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  Navigator.of(sheetContext).pop(); // close sheet first
                                  _openEditService(rawService);
                                },
                                child: Stack(
                                  children: [
                                    ServiceProviderCard(provider: providers[index]),
                                    Positioned(
                                      top: 8,
                                      right: 8,
                                      child: _StatusChip(status: rawService.status),
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _useNearby() {
    debugPrint('[ServiceProvidersScreen] Nearby tapped');
    _cubit.selectNearby();
  }

  void _openMyBookings(bool isProvider) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MyBookingsScreen(cubit: _bookingsCubit, isProvider: isProvider, currentUserId: _currentUserId,),
      ),
    );
  }

  Future<void> _requestService(BuildContext context, ServiceModel service) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RequestServiceSheet(
        serviceName: service.name,
        onSubmit: ({
          required latitude,
          required longitude,
          required city,
          notes,
          required scheduledAt,
        }) =>
            _bookingsCubit.requestService(
          serviceId: service.id,
          latitude: latitude,
          longitude: longitude,
          city: city,
          notes: notes,
          scheduledAt: scheduledAt,
        ),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Request sent.')));
    }
  }

  void _openServiceDetail(ServiceModel service) {
    // CHANGED — group context for VIEWING ratings now comes from the
    // user's own emergency group, not from having booked this service.
    // ⚠️ ASSUMPTION — I'm reading this via context.read<EmergencyGroupCubit>(),
    // assuming it's provided app-wide the same way AuthCubit/
    // TrustVerificationCubit are in main.dart (EmergencyGroupCubit's own
    // doc comment — "call loadHomeGroup() once when the app starts, e.g.
    // HomeScreen.initState" — strongly implies this). If it's NOT
    // provided at the app root, this line will crash with a
    // ProviderNotFoundException — tell me and I'll have this screen
    // create + load its own instance instead.
    final homeGroupId = context.read<EmergencyGroupCubit>().state.homeGroupInfo?.groupId;

    Booking? completed;
    Booking? any;
    for (final b in _bookingsCubit.state.myBookings) {
      if (b.serviceId != service.id || b.groupId == null) continue;
      any ??= b;
      if (b.status == BookingStatus.completed) {
        completed = b;
        break;
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ServiceDetailSheet(
        service: service,
        // Home group first; a booking's own group only as a fallback.
        contextGroupId: homeGroupId ?? completed?.groupId ?? any?.groupId,
        ratableGroupId: completed?.groupId,
        currentUserId: _currentUserId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _cubit),
        //BlocProvider.value(value: _bookingsCubit), // NEW
      ],
      child: Container(
        color: const Color(0xFFF0F0F0),
        child: BlocBuilder<AuthCubit, AuthState>(
          builder: (context, authState) {
            final verified = authState.isTrusted;
            if (!verified) return const UnverifiedAccessNotice();

            // CONFIRMED
            final isProvider = authState.roles.contains(provider);

            return Stack(
              children: [
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // CHANGED — "My Services" moved into this row as a
                      // compact circular icon button (was a separate
                      // full-width OutlinedButton row below the filters).
                      // Saves a whole row of vertical space and keeps
                      // provider-only chrome next to the other controls
                      // instead of stacked underneath them.
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                        child: Row(
                          children: [
                            const Text(
                              'Filter:',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryRed,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                height: 46,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(23),
                                  border: Border.all(color: AppColors.borderGrey),
                                ),
                                child: BlocBuilder<ServicesCubit, ServicesState>(
                                  builder: (context, state) => _FilterRow(
                                    state: state,
                                    onCategoryChanged: _cubit.selectCategory,
                                    onLocationChanged: _applyLocationOption,
                                  ),
                                ),
                              ),
                            ),
                            if (isProvider) ...[
                              const SizedBox(width: 10),
                              _CircleIconButton(
                                icon: Icons.badge_outlined,
                                tooltip: 'My Services',
                                onTap: _openMyServices,
                              ),
                            ],
                            const SizedBox(width: 10), // NEW
                            _CircleIconButton( // NEW
                              icon: Icons.assignment_outlined,
                              tooltip: 'My Bookings',
                              onTap: () => _openMyBookings(isProvider),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: BlocBuilder<ServicesCubit, ServicesState>(
                          builder: (context, state) {
                            final providers = state.filteredServices
                                .map(ServiceProvider.fromServiceModel)
                                .toList();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // CHANGED — removed a dead/empty RichText
                                // block that rendered nothing (no
                                // TextSpan.text or .children were ever
                                // set) and just added blank vertical space.
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      if (state.locationMode == ServiceLocationMode.nearby)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
                                          child: _LocationContextBanner(
                                            icon: Icons.my_location,
                                            text: state.nearbyLabel ??
                                                (state.nearbyLatitude != null &&
                                                        state.nearbyLongitude != null
                                                    ? '${state.nearbyLatitude!.toStringAsFixed(4)}, ${state.nearbyLongitude!.toStringAsFixed(4)}'
                                                    : 'Detecting your location…'),
                                          ),
                                        ),
                                      if (state.locationMode == ServiceLocationMode.homeGroup)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
                                          child: _LocationContextBanner(
                                            icon: Icons.groups_outlined,
                                            text: state.homeGroupLabel != null
                                                ? 'Home group: ${state.homeGroupLabel}'
                                                : 'Showing services in your home group',
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: state.isLoadingList
                                      ? const Center(
                                          child: CircularProgressIndicator(
                                            color: AppColors.primaryRed,
                                          ),
                                        )
                                      : state.listError != null
                                          ? Center(
                                              child: Text(
                                                state.listError!,
                                                style: const TextStyle(
                                                  color: AppColors.textGrey,
                                                ),
                                              ),
                                            )
                                          : providers.isEmpty
                                              ? const Center(
                                                  child: Text(
                                                    'No service providers match these filters.',
                                                    style:
                                                        TextStyle(color: AppColors.textGrey),
                                                  ),
                                                )
                                              : ListView.separated(
                                                  padding: const EdgeInsets.fromLTRB(
                                                      20, 16, 20, 100),
                                                  itemCount: providers.length,
                                                  separatorBuilder: (_, __) =>
                                                      const SizedBox(height: 16),
                                                  itemBuilder: (context, index) {
                                                    final service = state.filteredServices[index];
                                                    return ServiceProviderCard(
                                                      provider: providers[index],
                                                      isOwnService: _currentUserId != null &&
                                                          service.userId == _currentUserId,
                                                      onRequestNow: () =>
                                                          _requestService(context, service),
                                                      onTap: () => _openServiceDetail(service),
                                                    );
                                                  },
                                                ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                // CHANGED — was a wide pill with two lines of text
                // ("Do you have a useful service you'd like to add?").
                // Swapped for a standard, shorter FloatingActionButton —
                // still unmistakably an "add" action, much less visual
                // weight, and stays fixed bottom-right on scroll like
                // before (visible for existing providers too, since it's
                // for adding ANOTHER service).
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: FloatingActionButton.extended(
                    heroTag: 'add_service_fab',
                    backgroundColor: AppColors.primaryRed,
                    foregroundColor: Colors.white,
                    onPressed: _openAddService,
                    icon: const Icon(Icons.add),
                    label: const Text('Add service'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _applyLocationOption(_LocationOption option) {
    switch (option.mode) {
      case ServiceLocationMode.homeGroup:
        _cubit.selectHomeGroup();
        break;
      case ServiceLocationMode.nearby:
        _useNearby();
        break;
      case ServiceLocationMode.city:
        _cubit.selectCity(option.city!);
        break;
    }
  }
}

// ── Filter row (category + location-source pills) ──────────────────────────

class _LocationOption {
  final ServiceLocationMode mode;
  final String? city;
  final String label;
  const _LocationOption({required this.mode, this.city, required this.label});

  @override
  bool operator ==(Object other) =>
      other is _LocationOption && other.mode == mode && other.city == city;
  @override
  int get hashCode => Object.hash(mode, city);
}

class _FilterRow extends StatelessWidget {
  final ServicesState state;
  final ValueChanged<int?> onCategoryChanged;
  final ValueChanged<_LocationOption> onLocationChanged;

  const _FilterRow({
    required this.state,
    required this.onCategoryChanged,
    required this.onLocationChanged,
  });

  @override
  Widget build(BuildContext context) {
    final categoryOptions = <ServiceCategoryModel?>[null, ...state.categories];
    final selectedCategory = state.selectedCategoryId == null
        ? null
        : state.categories
            .where((c) => c.id == state.selectedCategoryId)
            .cast<ServiceCategoryModel?>()
            .firstWhere((c) => true, orElse: () => null);

    final locationOptions = <_LocationOption>[
      const _LocationOption(mode: ServiceLocationMode.homeGroup, label: 'Home group'),
      const _LocationOption(mode: ServiceLocationMode.nearby, label: 'Nearby me'),
      ...state.cities.map((c) => _LocationOption(
            mode: ServiceLocationMode.city,
            city: c,
            label: c,
          )),
    ];
    final selectedLocation = locationOptions.firstWhere(
      (o) =>
          o.mode == state.locationMode &&
          (o.mode != ServiceLocationMode.city || o.city == state.selectedCity),
      orElse: () => locationOptions.first,
    );

    return Row(
      children: [
        FilterDropdown<ServiceCategoryModel?>(
          placeholder: 'Select service category',
          value: selectedCategory,
          options: categoryOptions,
          labelBuilder: (c) => c?.name ?? 'All',
          onChanged: (c) => onCategoryChanged(c?.id),
          isFirst: true,
        ),
        Container(width: 1, height: 22, color: AppColors.borderGrey),
        FilterDropdown<_LocationOption>(
          placeholder: 'Select location',
          value: selectedLocation,
          options: locationOptions,
          labelBuilder: (o) => o.label,
          onChanged: onLocationChanged,
        ),
      ],
    );
  }
}

// NEW — compact circular tap target for provider-only actions next to the
// filter bar (currently just "My Services"). Height-matched to the 46px
// filter pill so the row stays visually aligned.
class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _CircleIconButton({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: AppColors.borderGrey)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, color: AppColors.primaryRed, size: 20),
          ),
        ),
      ),
    );
  }
}

// NEW — small pending/approved/rejected badge overlaid on each card in
// "My Services", so resubmission status is visible without opening
// anything.
class _StatusChip extends StatelessWidget {
  final String? status;
  const _StatusChip({required this.status});

  Color get _color {
    switch (status) {
      case 'approved':
        return const Color(0xFF2E7D32);
      case 'rejected':
        return const Color(0xFFC62828);
      default:
        return const Color(0xFFB26A00); // pending / unknown
    }
  }

  String get _label {
    if (status == null || status!.isEmpty) return 'Pending';
    return '${status![0].toUpperCase()}${status!.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _label,
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _LocationContextBanner extends StatelessWidget {
  final IconData icon;
  final String text;
  const _LocationContextBanner({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.primaryRed),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textGrey,
            ),
          ),
        ),
      ],
    );
  }
}