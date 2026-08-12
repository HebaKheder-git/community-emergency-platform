import 'package:equatable/equatable.dart';
import '../../models/emergency_case.dart';

enum EmergencyListSource { myReports, myParticipations, explore }

/// The sub-filter chips from the spec: NEW / IN_PROGRESS / CAPACITY_REACHED
/// / FINISHED, plus an "All" chip. FINISHED maps to `status_group=closed`
/// (covers both `resolved` and `false`, since the backend doesn't have a
/// single literal status for "finished").
///
/// CHANGED — added [falseAlarm]. The backend also supports filtering by
/// the literal status value directly (`?status=false`, confirmed against
/// Yosef's Postman collection), so "false alarm / cancelled" cases can get
/// their own chip instead of only being reachable as part of the broader
/// "Finished" (`status_group=closed`) bucket. [finished] is left as-is
/// (still the closed-cases catch-all, so it still includes false alarms
/// too) — this is purely additive. If you'd rather "Finished" meant only
/// `resolved` now that false alarms have their own chip, that's a
/// one-line change (see [statusGroupValue] below) — just say the word.
enum EmergencyStatusFilter { all, isNew, inProgress, completedQuota, finished, falseAlarm }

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
      case EmergencyStatusFilter.falseAlarm: // NEW
        return 'false';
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
      case EmergencyStatusFilter.falseAlarm: // NEW — matches
        // emergencyStatusLabel('false') so the filter chip and the status
        // badge use the same word for the same thing.
        return 'False Alarm';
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