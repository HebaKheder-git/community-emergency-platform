import 'package:equatable/equatable.dart';
import '../../models/emergency_case.dart';
import '../emergency_list/emergency_list_state.dart'; // NEW — reuses EmergencyStatusFilter
// so Received Requests filters by case status exactly the same way
// My Reports / My Participations / Explore do.

abstract class RescueRequestsState extends Equatable {
  const RescueRequestsState();
  @override
  List<Object?> get props => [];
}

class RescueRequestsInitial extends RescueRequestsState {
  const RescueRequestsInitial();
}

class RescueRequestsLoading extends RescueRequestsState {
  const RescueRequestsLoading();
}

class RescueRequestsLoaded extends RescueRequestsState {
  final List<EmergencyCase> items;
  final PaginationMeta meta;
  final bool pendingOnly;
  final EmergencyStatusFilter filter; // NEW
  final bool isLoadingMore;
  /// id of the request currently being accepted/rejected, if any — lets the
  /// UI show a spinner on just that row's buttons instead of the whole list.
  final int? respondingId;
  const RescueRequestsLoaded({
    required this.items,
    required this.meta,
    required this.pendingOnly,
    this.filter = EmergencyStatusFilter.all, // NEW
    this.isLoadingMore = false,
    this.respondingId,
  });

  RescueRequestsLoaded copyWith({
    List<EmergencyCase>? items,
    PaginationMeta? meta,
    bool? pendingOnly,
    EmergencyStatusFilter? filter, // NEW
    bool? isLoadingMore,
    int? respondingId,
    bool clearRespondingId = false,
  }) =>
      RescueRequestsLoaded(
        items: items ?? this.items,
        meta: meta ?? this.meta,
        pendingOnly: pendingOnly ?? this.pendingOnly,
        filter: filter ?? this.filter, // NEW
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        respondingId: clearRespondingId ? null : (respondingId ?? this.respondingId),
      );

  @override
  List<Object?> get props => [items, meta, pendingOnly, filter, isLoadingMore, respondingId];
}

class RescueRequestsError extends RescueRequestsState {
  final String message;
  const RescueRequestsError(this.message);
  @override
  List<Object?> get props => [message];
}

/// Emitted transiently right after a failed accept/reject, then followed
/// by [previous] again — listen for this with a `BlocListener` to show a
/// toast (e.g. EMERGENCY_QUOTA_COMPLETED / USER_HAS_ACTIVE_EMERGENCY)
/// without ever losing the list underneath.
class RescueRequestActionError extends RescueRequestsState {
  final String message;
  final String? errorCode;
  final RescueRequestsLoaded previous;
  const RescueRequestActionError(this.message, this.previous, {this.errorCode});
  @override
  List<Object?> get props => [message, errorCode, previous];
}