import 'package:equatable/equatable.dart';
import '../../models/service.dart';

enum ServiceLocationMode { homeGroup, nearby, city }

class ServicesState extends Equatable {
  final bool isLoadingList;
  final String? listError;
  final List<ServiceModel> services;

  final List<ServiceCategoryModel> categories;
  final bool isLoadingCategories;

  final List<String> cities;
  final bool isLoadingCities;

  final ServiceLocationMode locationMode;
  final String? selectedCity;
  final int? selectedCategoryId;

  // NEW — device-detected GPS coords + reverse-geocoded label backing the
  // Nearby/Discover filters. Display-only: nothing in the UI can set
  // these manually.
  final double? nearbyLatitude;
  final double? nearbyLongitude;
  final String? nearbyLabel;

  // NEW — best-effort label for which home group is being searched.
  // Populated only if the backend attaches group info to each service
  // resource under /services/home; otherwise null, UI falls back to a
  // generic caption.
  final String? homeGroupLabel;

  final bool isLoadingMyServices;
  final String? myServicesError;
  final List<ServiceModel> myServices;

  // NEW — backs the "Add / Edit Service" screen (POST /services and
  // PATCH /services/{id}). Shared between submit and update since the two
  // never run concurrently (one form on screen at a time).
  final bool isSubmittingService;
  final String? submitServiceError;

  const ServicesState({
    this.isLoadingList = false,
    this.listError,
    this.services = const [],
    this.categories = const [],
    this.isLoadingCategories = false,
    this.cities = const [],
    this.isLoadingCities = false,
    this.locationMode = ServiceLocationMode.homeGroup,
    this.selectedCity,
    this.selectedCategoryId,
    this.nearbyLatitude,
    this.nearbyLongitude,
    this.nearbyLabel,
    this.homeGroupLabel,
    this.isLoadingMyServices = false,
    this.myServicesError,
    this.myServices = const [],
    this.isSubmittingService = false, // NEW
    this.submitServiceError, // NEW
  });

  List<ServiceModel> get filteredServices {
    if (selectedCategoryId == null) return services;
    return services.where((s) => s.categoryId == selectedCategoryId).toList();
  }

  ServicesState copyWith({
    bool? isLoadingList,
    String? listError,
    bool clearListError = false,
    List<ServiceModel>? services,
    List<ServiceCategoryModel>? categories,
    bool? isLoadingCategories,
    List<String>? cities,
    bool? isLoadingCities,
    ServiceLocationMode? locationMode,
    String? selectedCity,
    bool clearSelectedCity = false,
    int? selectedCategoryId,
    bool clearSelectedCategoryId = false,
    double? nearbyLatitude,
    bool clearNearbyLatitude = false,
    double? nearbyLongitude,
    bool clearNearbyLongitude = false,
    String? nearbyLabel,
    bool clearNearbyLabel = false,
    String? homeGroupLabel,
    bool clearHomeGroupLabel = false,
    bool? isLoadingMyServices,
    String? myServicesError,
    bool clearMyServicesError = false,
    List<ServiceModel>? myServices,
    bool? isSubmittingService, // NEW
    String? submitServiceError, // NEW
    bool clearSubmitServiceError = false, // NEW
  }) {
    return ServicesState(
      isLoadingList: isLoadingList ?? this.isLoadingList,
      listError: clearListError ? null : (listError ?? this.listError),
      services: services ?? this.services,
      categories: categories ?? this.categories,
      isLoadingCategories: isLoadingCategories ?? this.isLoadingCategories,
      cities: cities ?? this.cities,
      isLoadingCities: isLoadingCities ?? this.isLoadingCities,
      locationMode: locationMode ?? this.locationMode,
      selectedCity: clearSelectedCity ? null : (selectedCity ?? this.selectedCity),
      selectedCategoryId: clearSelectedCategoryId
          ? null
          : (selectedCategoryId ?? this.selectedCategoryId),
      nearbyLatitude:
          clearNearbyLatitude ? null : (nearbyLatitude ?? this.nearbyLatitude),
      nearbyLongitude:
          clearNearbyLongitude ? null : (nearbyLongitude ?? this.nearbyLongitude),
      nearbyLabel: clearNearbyLabel ? null : (nearbyLabel ?? this.nearbyLabel),
      homeGroupLabel:
          clearHomeGroupLabel ? null : (homeGroupLabel ?? this.homeGroupLabel),
      isLoadingMyServices: isLoadingMyServices ?? this.isLoadingMyServices,
      myServicesError:
          clearMyServicesError ? null : (myServicesError ?? this.myServicesError),
      myServices: myServices ?? this.myServices,
      isSubmittingService: isSubmittingService ?? this.isSubmittingService, // NEW
      submitServiceError: clearSubmitServiceError // NEW
          ? null
          : (submitServiceError ?? this.submitServiceError),
    );
  }

  @override
  List<Object?> get props => [
        isLoadingList,
        listError,
        services,
        categories,
        isLoadingCategories,
        cities,
        isLoadingCities,
        locationMode,
        selectedCity,
        selectedCategoryId,
        nearbyLatitude,
        nearbyLongitude,
        nearbyLabel,
        homeGroupLabel,
        isLoadingMyServices,
        myServicesError,
        myServices,
        isSubmittingService, // NEW
        submitServiceError, // NEW
      ];
}