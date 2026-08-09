import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../../core/api_exception.dart';
import '../../models/service.dart';
import '../../repositories/services_repository.dart';
import 'services_state.dart';

class ServicesCubit extends Cubit<ServicesState> {
  ServicesCubit({ServicesRepository? repository})
      : _repository = repository ?? ServicesRepository(),
        super(const ServicesState());

  final ServicesRepository _repository;

  Future<void> loadFilters() async {
    debugPrint('[ServicesCubit] loadFilters: fetching categories + cities…');
    emit(state.copyWith(isLoadingCategories: true, isLoadingCities: true));
    try {
      final categoriesFuture = _repository.getCategories();
      final citiesFuture = _repository.getCities();
      final categories = await categoriesFuture;
      final cities = await citiesFuture;
      debugPrint(
          '[ServicesCubit] loadFilters: ${categories.length} categories, ${cities.length} cities');
      emit(state.copyWith(
        categories: categories,
        isLoadingCategories: false,
        cities: cities,
        isLoadingCities: false,
      ));
    } catch (e) {
      debugPrint('[ServicesCubit] loadFilters: failed: $e');
      emit(state.copyWith(isLoadingCategories: false, isLoadingCities: false));
    }
  }

  void selectCategory(int? categoryId) {
    debugPrint('[ServicesCubit] selectCategory: $categoryId');
    if (categoryId == null) {
      emit(state.copyWith(clearSelectedCategoryId: true));
    } else {
      emit(state.copyWith(selectedCategoryId: categoryId));
    }
  }

  Future<void> selectHomeGroup() async {
    debugPrint('[ServicesCubit] selectHomeGroup: GET /services/home');
    emit(state.copyWith(
      isLoadingList: true,
      clearListError: true,
      locationMode: ServiceLocationMode.homeGroup,
      clearSelectedCity: true,
      clearNearbyLatitude: true,
      clearNearbyLongitude: true,
      clearNearbyLabel: true,
    ));
    try {
      final result = await _repository.getHomeGroupServices();
      debugPrint('[ServicesCubit] selectHomeGroup: ${result.services.length} service(s)');
      // CONFIRMED — /services/home returns no `meta` block at all (unlike
      // /services), so there's no group id/name anywhere in this response.
      // homeGroupLabel can only ever be set from outside this cubit — see
      // the TODO on ServiceProvidersScreen for wiring it to whatever already
      // tracks "my current group" elsewhere in the app.
      emit(state.copyWith(isLoadingList: false, services: result.services));
    } on ApiException catch (e) {
      debugPrint('[ServicesCubit] selectHomeGroup: API error: ${e.message}');
      emit(state.copyWith(isLoadingList: false, listError: e.message));
    } catch (e) {
      debugPrint('[ServicesCubit] selectHomeGroup: unexpected error: $e');
      emit(state.copyWith(
        isLoadingList: false,
        listError: 'Could not load services. Please try again.',
      ));
    }
  }

  Future<void> selectCity(String city) async {
    debugPrint('[ServicesCubit] selectCity: $city');
    emit(state.copyWith(
      isLoadingList: true,
      clearListError: true,
      locationMode: ServiceLocationMode.city,
      selectedCity: city,
      clearNearbyLatitude: true,
      clearNearbyLongitude: true,
      clearNearbyLabel: true,
      clearHomeGroupLabel: true,
    ));
    try {
      final result = await _repository.getServicesByCity(city);
      debugPrint('[ServicesCubit] selectCity: ${result.services.length} service(s)');
      emit(state.copyWith(isLoadingList: false, services: result.services));
    } on ApiException catch (e) {
      debugPrint('[ServicesCubit] selectCity: API error: ${e.message}');
      emit(state.copyWith(isLoadingList: false, listError: e.message));
    } catch (e) {
      debugPrint('[ServicesCubit] selectCity: unexpected error: $e');
      emit(state.copyWith(
        isLoadingList: false,
        listError: 'Could not load services. Please try again.',
      ));
    }
  }

  Future<void> selectNearby() async {
    debugPrint('[ServicesCubit] selectNearby: resolving device GPS position…');
    emit(state.copyWith(
      isLoadingList: true,
      clearListError: true,
      locationMode: ServiceLocationMode.nearby,
      clearSelectedCity: true,
      clearHomeGroupLabel: true,
      clearNearbyLatitude: true,
      clearNearbyLongitude: true,
      clearNearbyLabel: true,
    ));
    await _fetchUsingDeviceLocation(
      fetcher: (lat, lng) => _repository.getNearbyServices(latitude: lat, longitude: lng),
      logTag: 'selectNearby',
    );
  }

  Future<void> _fetchUsingDeviceLocation({
    required Future<ServicesListResult> Function(double lat, double lng) fetcher,
    required String logTag,
  }) async {
    double latitude, longitude;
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
      latitude = position.latitude;
      longitude = position.longitude;
      debugPrint('[ServicesCubit] $logTag: device position lat=$latitude lng=$longitude');
    } catch (e) {
      debugPrint('[ServicesCubit] $logTag: could not resolve device position: $e');
      emit(state.copyWith(
        isLoadingList: false,
        listError: e is String ? e : 'Could not determine your current location.',
      ));
      return;
    }

    emit(state.copyWith(nearbyLatitude: latitude, nearbyLongitude: longitude));

    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = <String>[
          if (p.locality != null && p.locality!.isNotEmpty) p.locality!,
          if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty)
            p.administrativeArea!,
          if (p.country != null && p.country!.isNotEmpty) p.country!,
        ];
        final label = parts.join(', ');
        debugPrint('[ServicesCubit] $logTag: reverse-geocoded to "$label"');
        emit(state.copyWith(nearbyLabel: label.isEmpty ? null : label));
      }
    } catch (e) {
      debugPrint('[ServicesCubit] $logTag: reverse geocoding failed (non-fatal): $e');
    }

    try {
      final result = await fetcher(latitude, longitude);
      debugPrint(
          '[ServicesCubit] $logTag: ${result.services.length} service(s), meta.context=${result.meta.context}');
      emit(state.copyWith(isLoadingList: false, services: result.services));
    } on ApiException catch (e) {
      debugPrint('[ServicesCubit] $logTag: API error: ${e.message}');
      emit(state.copyWith(isLoadingList: false, listError: e.message));
    } catch (e) {
      debugPrint('[ServicesCubit] $logTag: unexpected error: $e');
      emit(state.copyWith(
        isLoadingList: false,
        listError: 'Could not load services. Please try again.',
      ));
    }
  }

  Future<void> loadMyServices() async {
    debugPrint('[ServicesCubit] loadMyServices: GET /services/my');
    emit(state.copyWith(isLoadingMyServices: true, clearMyServicesError: true));
    try {
      final result = await _repository.getMyServices();
      debugPrint('[ServicesCubit] loadMyServices: ${result.services.length} service(s)');
      emit(state.copyWith(isLoadingMyServices: false, myServices: result.services));
    } on ApiException catch (e) {
      debugPrint('[ServicesCubit] loadMyServices: API error: ${e.message}');
      emit(state.copyWith(isLoadingMyServices: false, myServicesError: e.message));
    } catch (e) {
      debugPrint('[ServicesCubit] loadMyServices: unexpected error: $e');
      emit(state.copyWith(
        isLoadingMyServices: false,
        myServicesError: 'Could not load your services. Please try again.',
      ));
    }
  }

  // NEW ────────────────────────────────────────────────────────────────
  // Submit / Update service — backs AddEditServiceScreen. Both rethrow
  // ApiException/a generic Exception on failure (after recording the
  // error in state, mainly so any BlocBuilder watching isSubmittingService
  // updates too) so the screen's own try/catch can show a SnackBar without
  // duplicating error-message logic here.

  Future<ServiceModel> submitService({
    required int categoryId,
    required String name,
    required double latitude,
    required double longitude,
    required String city,
    required String contactPhone,
    required List<AvailabilitySlot> availability,
  }) async {
    debugPrint('[ServicesCubit] submitService: category=$categoryId name=$name');
    emit(state.copyWith(isSubmittingService: true, clearSubmitServiceError: true));
    try {
      final service = await _repository.submitService(
        categoryId: categoryId,
        name: name,
        latitude: latitude,
        longitude: longitude,
        city: city,
        contactPhone: contactPhone,
        availability: availability,
      );
      debugPrint('[ServicesCubit] submitService: success id=${service.id} status=${service.status}');
      emit(state.copyWith(
        isSubmittingService: false,
        myServices: [service, ...state.myServices],
      ));
      return service;
    } on ApiException catch (e) {
      debugPrint('[ServicesCubit] submitService: API error: ${e.message}');
      emit(state.copyWith(isSubmittingService: false, submitServiceError: e.message));
      rethrow;
    } catch (e) {
      debugPrint('[ServicesCubit] submitService: unexpected error: $e');
      const msg = 'Could not submit your service. Please try again.';
      emit(state.copyWith(isSubmittingService: false, submitServiceError: msg));
      throw const ApiException(msg);
    }
  }

  Future<ServiceModel> updateService({
    required int serviceId,
    int? categoryId,
    String? name,
    double? latitude,
    double? longitude,
    String? city,
    String? contactPhone,
    List<AvailabilitySlot>? availability,
  }) async {
    debugPrint('[ServicesCubit] updateService: id=$serviceId');
    emit(state.copyWith(isSubmittingService: true, clearSubmitServiceError: true));
    try {
      final service = await _repository.updateService(
        serviceId: serviceId,
        categoryId: categoryId,
        name: name,
        latitude: latitude,
        longitude: longitude,
        city: city,
        contactPhone: contactPhone,
        availability: availability,
      );
      debugPrint('[ServicesCubit] updateService: success id=${service.id} status=${service.status}');
      emit(state.copyWith(
        isSubmittingService: false,
        myServices:
            state.myServices.map((s) => s.id == service.id ? service : s).toList(),
      ));
      return service;
    } on ApiException catch (e) {
      debugPrint('[ServicesCubit] updateService: API error: ${e.message}');
      emit(state.copyWith(isSubmittingService: false, submitServiceError: e.message));
      rethrow;
    } catch (e) {
      debugPrint('[ServicesCubit] updateService: unexpected error: $e');
      const msg = 'Could not update your service. Please try again.';
      emit(state.copyWith(isSubmittingService: false, submitServiceError: msg));
      throw const ApiException(msg);
    }
  }
  // ────────────────────────────────────────────────────────────────────
}