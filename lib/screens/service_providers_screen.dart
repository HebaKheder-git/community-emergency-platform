import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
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


/// ⚠️ CONFIRM WITH BACKEND — this is NOT "ServicesMgr" (that's the
/// dashboard/staff role for reviewing submissions, per the Postman
/// collection: "Dashboard (admin|ServicesMgr)"). This should be whatever
/// role Yosef's backend actually assigns to a user once their own service
/// submission is approved. Ask Yosef, then fix this one line.
const String provider = 'provider'; // <-- confirmed with backend

const String _kServiceCreationUrl = 'https://emergency-website1221.netlify.app/';

class ServiceProvidersScreen extends StatefulWidget {
  const ServiceProvidersScreen({super.key});

  @override
  State<ServiceProvidersScreen> createState() => _ServiceProvidersScreenState();
}

class _ServiceProvidersScreenState extends State<ServiceProvidersScreen>
    with WidgetsBindingObserver {
  late final ServicesCubit _cubit;
  // late final LocationCubit _locationCubit;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cubit = ServicesCubit()
      ..loadFilters()
      ..selectHomeGroup(); // default source shown on first open
    // _locationCubit = LocationCubit()..loadLocation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cubit.close();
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

  Future<void> _openServiceCreationSite() async {
    final uri = Uri.parse(_kServiceCreationUrl);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the website. Please check your connection.'),
        ),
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
                      padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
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
                            itemBuilder: (context, index) =>
                                ServiceProviderCard(provider: providers[index]),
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

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: Container(
        color: const Color(0xFFF0F0F0),
        child: BlocBuilder<AuthCubit, AuthState>(
          builder: (context, authState) {
            final verified = authState.isTrusted;
            if (!verified) return const UnverifiedAccessNotice();

            // ⚠️ NEEDS YOUR CONFIRMATION — I don't have auth_state.dart, so
            // I don't know if `hasRole` exists on AuthState the way it
            // does on MeResult. If this line doesn't compile, replace it
            // with whatever field actually holds the roles, e.g.
            //   authState.me?.hasRole(provider) ?? false
            //   authState.roles.contains(provider)
            final isProvider = authState.roles.contains(provider);

            return Stack(
              children: [
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                          ],
                        ),
                      ),
                      if (isProvider)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                          child: SizedBox(
                            height: 44,
                            child: OutlinedButton.icon(
                              onPressed: _openMyServices,
                              icon: const Icon(Icons.badge_outlined, size: 18),
                              label: const Text('My Services'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primaryRed,
                                side: const BorderSide(color: AppColors.primaryRed),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(23),
                                ),
                              ),
                            ),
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
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      if (state.locationMode == ServiceLocationMode.nearby )
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                                          child: _LocationContextBanner(
                                            icon: Icons.my_location,
                                            text: state.nearbyLabel ??
                                                (state.nearbyLatitude != null && state.nearbyLongitude != null
                                                    ? '${state.nearbyLatitude!.toStringAsFixed(4)}, ${state.nearbyLongitude!.toStringAsFixed(4)}'
                                                    : 'Detecting your location…'),
                                          ),
                                        ),
                                      if (state.locationMode == ServiceLocationMode.homeGroup)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                                          child: _LocationContextBanner(
                                            icon: Icons.groups_outlined,
                                            text: state.homeGroupLabel != null
                                                ? 'Home group: ${state.homeGroupLabel}'
                                                : 'Showing services in your home group',
                                          ),
                                        ),
                                      RichText(
                                        text: TextSpan(
                                          style: const TextStyle(
                                            fontSize: 14,
                                            color: AppColors.textGrey,
                                            // ...
                                          ),
                                          // ...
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
                                                    style: TextStyle(
                                                        color: AppColors.textGrey),
                                                  ),
                                                )
                                              : ListView.separated(
                                                  padding: const EdgeInsets.fromLTRB(
                                                      20, 16, 20, 100),
                                                  itemCount: providers.length,
                                                  separatorBuilder: (_, __) =>
                                                      const SizedBox(height: 16),
                                                  itemBuilder: (context, index) =>
                                                      ServiceProviderCard(
                                                          provider: providers[index]),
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
                // Persistent CTA — stays fixed bottom-right regardless of
                // scroll, and stays visible even for existing providers
                // (per your requirement: it's for adding ANOTHER service).
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: _AddServiceCta(onTap: _openServiceCreationSite),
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

// ── Persistent CTA ───────────────────────────────────────────────────────

class _AddServiceCta extends StatelessWidget {
  final VoidCallback onTap;
  const _AddServiceCta({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          constraints: const BoxConstraints(maxWidth: 210),
          decoration: BoxDecoration(
            color: AppColors.disabledRed,
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4)),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_business_outlined, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  "Do you have a useful service you'd like to add?",
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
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