import 'package:equatable/equatable.dart';
import '../../core/tracking/emergency_planned_route_service.dart';
import '../../models/tracking_snapshot.dart';

enum CaseTrackingStatus { initial, loading, ready, error }

class CaseTrackingState extends Equatable {
  final CaseTrackingStatus status;
  final TrackingSnapshot? snapshot;
  final PlannedRouteResult? route;
  final bool isRouteAvailable;
  final bool usingRealtime; // true = WebSocket confirmed; false = polling only
  final String? errorMessage;

  const CaseTrackingState({
    this.status = CaseTrackingStatus.initial,
    this.snapshot,
    this.route,
    this.isRouteAvailable = false,
    this.usingRealtime = false,
    this.errorMessage,
  });

  CaseTrackingState copyWith({
    CaseTrackingStatus? status,
    TrackingSnapshot? snapshot,
    PlannedRouteResult? route,
    bool? isRouteAvailable,
    bool? usingRealtime,
    String? errorMessage,
  }) =>
      CaseTrackingState(
        status: status ?? this.status,
        snapshot: snapshot ?? this.snapshot,
        route: route ?? this.route,
        isRouteAvailable: isRouteAvailable ?? this.isRouteAvailable,
        usingRealtime: usingRealtime ?? this.usingRealtime,
        errorMessage: errorMessage,
      );

  @override
  List<Object?> get props =>
      [status, snapshot, route, isRouteAvailable, usingRealtime, errorMessage];
}