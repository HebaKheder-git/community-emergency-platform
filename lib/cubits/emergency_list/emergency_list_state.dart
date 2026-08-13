import 'package:equatable/equatable.dart';
import '../../models/emergency_case.dart';

enum EmergencyListSource { myReports, myParticipations, explore }

/// The sub-filter chips from the spec: NEW / IN_PROGRESS / CAPACITY_REACHED
/// / FINISHED, plus an "All" chip. FINISHED maps to `status_group=closed`
/// (covers both `resolved` and `false`, since the backend doesn't have a
/// single literal status for "finished").
/// The sub-filter chips from the spec: NEW / IN_PROGRESS / CAPACITY_REACHED
/// / FINISHED, plus an "All" chip. FINISHED maps to `status_group=closed`
/// (covers both `resolved` and `false`, since the backend doesn't have a
/// single literal status for "finished"). Each case within Finished shows
/// its own Resolved / CancelledByAdmin indicator via EmergencyStatusBadge
/// (see emergency_status_widgets.dart) — there is no separate chip for it.
enum EmergencyStatusFilter { all, isNew, inProgress, completedQuota, finished }

extension EmergencyStatusFilterX on EmergencyStatusFilter {
  /// Value sent as `?status=` — null means "don't send that param".
  String? get statusValue {
    switch (this) {
      case EmergencyStatusFilter.isNew:
        return 'new';
      case EmergencyStatusFilter.inProgress:
        return 'in_progress';
      case EmergencyStatusFilter.completedQuota:
        return 'completed_quota';
      case EmergencyStatusFilter.all:
      case EmergencyStatusFilter.finished:
        return null;
    }
  }

  /// Value sent as `?status_group=` — only "finished" uses this.
  String? get statusGroupValue => this == EmergencyStatusFilter.finished ? 'closed' : null;

  String get label {
    switch (this) {
      case EmergencyStatusFilter.all:
        return 'All';
      case EmergencyStatusFilter.isNew:
        return 'New';
      case EmergencyStatusFilter.inProgress:
        return 'In Progress';
      case EmergencyStatusFilter.completedQuota:
        return 'Capacity Reached';
      case EmergencyStatusFilter.finished:
        return 'Finished';
    }
  }
}

abstract class EmergencyListState extends Equatable {
  const EmergencyListState();
  @override
  List<Object?> get props => [];
}

class EmergencyListInitial extends EmergencyListState {
  const EmergencyListInitial();
}

class EmergencyListLoading extends EmergencyListState {
  const EmergencyListLoading();
}

class EmergencyListLoaded extends EmergencyListState {
  final List<EmergencyCase> items;
  final PaginationMeta meta;
  final EmergencyStatusFilter filter;
  final bool isLoadingMore;
  const EmergencyListLoaded({
    required this.items,
    required this.meta,
    required this.filter,
    this.isLoadingMore = false,
  });

  EmergencyListLoaded copyWith({
    List<EmergencyCase>? items,
    PaginationMeta? meta,
    EmergencyStatusFilter? filter,
    bool? isLoadingMore,
  }) =>
      EmergencyListLoaded(
        items: items ?? this.items,
        meta: meta ?? this.meta,
        filter: filter ?? this.filter,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      );

  @override
  List<Object?> get props => [items, meta, filter, isLoadingMore];
}

class EmergencyListError extends EmergencyListState {
  final String message;
  const EmergencyListError(this.message);
  @override
  List<Object?> get props => [message];
}