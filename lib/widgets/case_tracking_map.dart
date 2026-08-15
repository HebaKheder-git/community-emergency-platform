// lib/widgets/case_tracking_map.dart

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../theme/app_theme.dart';
import '../cubits/case_tracking/case_tracking_cubit.dart';
import '../cubits/case_tracking/case_tracking_state.dart';

class CaseTrackingMap extends StatelessWidget {
  final double height;
  const CaseTrackingMap({super.key, this.height = 260});

  @override
Widget build(BuildContext context) {
  return BlocBuilder<CaseTrackingCubit, CaseTrackingState>(
    builder: (context, state) {
      if (state.status == CaseTrackingStatus.error && state.snapshot == null) {
        return _shell(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.map_outlined, color: Colors.grey, size: 28),
                  const SizedBox(height: 8),
                  Text(
                    state.errorMessage ?? 'Could not load the map.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (state.snapshot == null) {
        return _shell(child: const Center(child: CircularProgressIndicator()));
      }
      final snapshot = state.snapshot!;
      final incident = LatLng(snapshot.locationLat, snapshot.locationLng);

      final rescuerPoints = <LatLng>[];
      final markers = <Marker>[
        Marker(
          point: incident,
          width: 40,
          height: 40,
          alignment: Alignment.topCenter,
          child: const Icon(Icons.location_on, color: AppColors.primaryRed, size: 40),
        ),
      ];
      for (final r in snapshot.rescuers) {
        final p = r.bestPoint;
        if (p == null) continue;
        final point = LatLng(p.latitude, p.longitude);
        rescuerPoints.add(point);
        markers.add(Marker(
          point: point,
          width: 34,
          height: 34,
          alignment: Alignment.center,
          child: Container(
            decoration: BoxDecoration(
              color: r.isStale ? Colors.grey : const Color(0xFF27AE60),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const Icon(Icons.navigation, color: Colors.white, size: 16),
          ),
        ));
      }

      final boundsPoints = [
        ...rescuerPoints,
        incident,
        if (state.route != null) ...state.route!.polyline,
      ];

      // Guard against a degenerate (single-point / zero-area) bounds —
      // that's what was freezing the map when there are no rescuers yet.
      final hasSpread = boundsPoints.length > 1 &&
          boundsPoints.any((p) => p.latitude != incident.latitude || p.longitude != incident.longitude);

      final cameraFit = hasSpread
          ? CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(boundsPoints),
              padding: const EdgeInsets.all(48),
            )
          : null;

      return _shell(
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: incident,
                initialZoom: 15,
                initialCameraFit: cameraFit,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
                  subdomains: const ['a', 'b', 'c', 'd'],
                  userAgentPackageName: 'com.soteria.app',
                  maxZoom: 19,
                ),
                PolylineLayer(polylines: [
                  if (state.route != null)
                    Polyline(
                      points: state.route!.polyline,
                      strokeWidth: 4,
                      color: AppColors.primaryRed.withOpacity(0.55),
                      pattern: StrokePattern.dashed(segments: [8, 8]),
                    )
                  else if (rescuerPoints.isNotEmpty)
                    Polyline(
                      points: [rescuerPoints.first, incident],
                      strokeWidth: 2.5,
                      color: Colors.grey.withOpacity(0.6),
                      pattern: StrokePattern.dashed(segments: [4, 6]),
                    ),
                ]),
                MarkerLayer(markers: markers),
                RichAttributionWidget(
                  alignment: AttributionAlignment.bottomLeft,
                  attributions: [TextSourceAttribution('© OpenStreetMap contributors, © CARTO')],
                ),
              ],
            ),
            Positioned(top: 10, left: 10, child: _StatusPill(usingRealtime: state.usingRealtime)),
            if (state.route != null)
              Positioned(bottom: 10, left: 10, right: 10, child: _EtaBanner(state: state)),
          ],
        ),
      );
    },
  );
}

  Widget _shell({required Widget child}) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(height: height, width: double.infinity, child: child),
      );
}

class _StatusPill extends StatelessWidget {
  final bool usingRealtime;
  const _StatusPill({required this.usingRealtime});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 6)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: usingRealtime ? const Color(0xFF27AE60) : Colors.orange),
          const SizedBox(width: 6),
          Text(usingRealtime ? 'Live' : 'Updating…',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.textDark)),
        ],
      ),
    );
  }
}

class _EtaBanner extends StatelessWidget {
  final CaseTrackingState state;
  const _EtaBanner({required this.state});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          const Icon(Icons.directions_car_filled, size: 16, color: AppColors.primaryRed),
          const SizedBox(width: 8),
          Text(state.route!.combinedLabel,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textDark)),
        ],
      ),
    );
  }
}