import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../models/emergency_paginated_response.dart';
import '../../repositories/emergency_repository.dart';
import 'emergency_list_state.dart';

/// Backs the "My Reports", "My Participations" and "Explore" tabs — they
/// share the exact same pagination + status/status_group filter shape, so
/// create one `EmergencyListCubit` instance per tab (each with a different
/// [source]) instead of three near-identical cubits.
///
/// Example (in the Emergency dashboard screen):
/// ```dart
/// MultiBlocProvider(
///   providers: [
///     BlocProvider(create: (_) => EmergencyListCubit(source: EmergencyListSource.myReports)..load()),
///     BlocProvider(create: (_) => EmergencyListCubit(source: EmergencyListSource.myParticipations)..load()),
///     BlocProvider(create: (_) => EmergencyListCubit(source: EmergencyListSource.explore)..load()),
///   ],
///   child: ...,
/// )
/// ```
class EmergencyListCubit extends Cubit<EmergencyListState> {
  EmergencyListCubit({
    required this.source,
    EmergencyRepository? repository,
  })  : _repository = repository ?? EmergencyRepository(),
        super(const EmergencyListInitial());

  final EmergencyListSource source;
  final EmergencyRepository _repository;

  static const _perPage = 15;

  Future<void> load({EmergencyStatusFilter filter = EmergencyStatusFilter.all}) async {
    emit(const EmergencyListLoading());
    try {
      final page = await _fetch(filter: filter, page: 1);
      emit(EmergencyListLoaded(items: page.data, meta: page.meta, filter: filter));
    } on ApiException catch (e) {
      emit(EmergencyListError(e.message));
    }
  }

  /// Switch the status chip — always restarts from page 1.
  Future<void> changeFilter(EmergencyStatusFilter filter) => load(filter: filter);

  Future<void> refresh() {
    final current = state;
    final filter = current is EmergencyListLoaded ? current.filter : EmergencyStatusFilter.all;
    return load(filter: filter);
  }

  Future<void> loadMore() async {
    final current = state;
    if (current is! EmergencyListLoaded) return;
    if (current.isLoadingMore || !current.meta.hasMore) return;

    emit(current.copyWith(isLoadingMore: true));
    try {
      final nextPage = current.meta.currentPage + 1;
      final page = await _fetch(filter: current.filter, page: nextPage);
      emit(current.copyWith(items: [...current.items, ...page.data], meta: page.meta, isLoadingMore: false));
    } on ApiException {
      // Keep the current items visible, just stop the spinner.
      emit(current.copyWith(isLoadingMore: false));
    }
  }

  Future<EmergencyPaginatedResponse> _fetch({required EmergencyStatusFilter filter, required int page}) {
    switch (source) {
      case EmergencyListSource.myReports:
        return _repository.getMyReports(
          status: filter.statusValue,
          statusGroup: filter.statusGroupValue,
          page: page,
          perPage: _perPage,
        );
      case EmergencyListSource.myParticipations:
        return _repository.getMyParticipations(
          status: filter.statusValue,
          statusGroup: filter.statusGroupValue,
          page: page,
          perPage: _perPage,
        );
      case EmergencyListSource.explore:
        return _repository.getExplore(
          status: filter.statusValue,
          statusGroup: filter.statusGroupValue,
          page: page,
          perPage: _perPage,
        );
    }
  }
}