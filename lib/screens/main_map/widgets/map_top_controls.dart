// lib/screens/main_map/widgets/map_top_controls.dart (Bloc 1 de 2)
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:strack_rec/models/track.dart';
import 'package:strack_rec/notifiers/elevation_selection_provider.dart';
import 'package:strack_rec/notifiers/helpers/elevation_magnet_helper.dart';
import 'package:strack_rec/notifiers/imported_track_notifier.dart';
import 'package:strack_rec/notifiers/location_notifier.dart';
import 'package:strack_rec/notifiers/recording_notifier.dart';
import 'package:strack_rec/screens/main_map/widgets/map_square_button.dart';
import 'package:strack_rec/screens/stats/stats_screen.dart';
import 'package:strack_rec/theme/app_colors.dart';
import 'package:strack_rec/theme/app_dimensions.dart';
import 'package:strack_rec/widgets/compass_widget.dart';

class MapTopControls extends ConsumerWidget {
  final MapLibreMapController? mapController;
  final bool smartCenterEnabled;
  final VoidCallback onCenterOnUser;
  final VoidCallback onAddWaypoint;
  final bool isLandscape;
  final double topOffset;
  final double rightOffset;
  final double bottomOffset;
  final ValueChanged<bool>? onCollapseChanged;

  const MapTopControls({
    super.key,
    required this.mapController,
    required this.smartCenterEnabled,
    required this.onCenterOnUser,
    required this.onAddWaypoint,
    this.isLandscape = false,
    this.topOffset = 10,
    this.rightOffset = 12,
    this.bottomOffset = 8,
    this.onCollapseChanged,
  });

  static List<Widget> buildLandscapeActionButtons({
    required BuildContext context,
    required WidgetRef ref,
    required MapLibreMapController? mapController,
    required bool smartCenterEnabled,
    required VoidCallback onCenterOnUser,
    required VoidCallback onAddWaypoint,
    ValueChanged<bool>? onCollapseChanged,
  }) {
    final isRecording =
        ref.watch(trackRecordingProvider).recordingState ==
        RecordingState.recording;
    final sel = ref.watch(elevationSelectionProvider);
    final importedCount = ref.watch(importedTrackProvider)?.points.length ?? 0;
    final recordingCount = ref.watch(trackRecordingProvider).points.length;
    final showScissors =
        importedCount >= AppDimensions.minCoordinatesForSelection ||
        recordingCount >= AppDimensions.minCoordinatesForSelection;
    final isToolActive = sel.mapToolState != MapSelectionToolState.off;

    return [
      MapSquareButton(
        icon: Icons.bar_chart,
        size: 38,
        circular: true,
        style: MapButtonStyle.control,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const TrackStatsScreen()),
        ),
      ),
      if (isRecording)
        MapSquareButton(
          icon: Icons.add_location_alt_outlined,
          size: 38,
          circular: true,
          style: MapButtonStyle.control,
          onTap: onAddWaypoint,
        ),
      if (!smartCenterEnabled)
        MapSquareButton(
          icon: Icons.gps_fixed,
          size: 38,
          circular: true,
          style: MapButtonStyle.control,
          onTap: onCenterOnUser,
        ),
      if (showScissors)
        Material(
          color: isToolActive ? AppColors.logoGreen : AppColors.primary,
          elevation: 4,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              if (isToolActive) {
                ref
                    .read(elevationSelectionProvider.notifier)
                    .deactivateMapSelectionTool();
              } else {
                ref
                    .read(elevationSelectionProvider.notifier)
                    .activateReticleMode();
                if (mapController != null) {
                  ElevationMagnetHelper.recalcularIActualitzar(
                    ref: ref,
                    mapController: mapController,
                  );
                }
                onCollapseChanged?.call(true);
              }
            },
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: isToolActive
                    ? const Icon(Icons.close, size: 18, color: Colors.white)
                    : SizedBox(
                        width: 26,
                        height: 26,
                        child: Stack(
                          children: [
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 3,
                              child: Container(
                                height: 2.5,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            const Positioned(
                              left: -1,
                              bottom: 4,
                              child: Icon(
                                Icons.location_on,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                            const Positioned(
                              right: -1,
                              bottom: 4,
                              child: Icon(
                                Icons.location_on,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRecording =
        ref.watch(trackRecordingProvider).recordingState ==
        RecordingState.recording;

    if (isLandscape) {
      return Positioned(
        top: topOffset,
        right: rightOffset,
        child: CompassScalePanel(
          onTapCompass: () =>
              mapController?.animateCamera(CameraUpdate.bearingTo(0)),
        ),
      );
    }

    return Stack(
      children: [
        Positioned(
          top: 10,
          right: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // El panell de la brúixola ara amida 48px concrets i té vora vermella elèctrica
              CompassScalePanel(
                onTapCompass: () =>
                    mapController?.animateCamera(CameraUpdate.bearingTo(0)),
              ),
              const SizedBox(height: 8),

              // Botó d'Estadístiques (Tipus 2: Control Tècnic Vermell)
              MapSquareButton(
                icon: Icons.bar_chart,
                style: MapButtonStyle
                    .control, // 🔥 Força l'estat elèctric de vora vermella
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const TrackStatsScreen(),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Botó d'afegir fita (Només visible si es grava, Tipus 2 Control Vermell)
              if (isRecording) ...[
                MapSquareButton(
                  icon: Icons.add_location_alt_outlined,
                  style: MapButtonStyle
                      .control, // 🔥 Força l'estat elèctric de vora vermella
                  onTap: onAddWaypoint,
                ),
                const SizedBox(height: 8),
              ],

              // Botó de recentrat GPS (Tipus 2 Control Vermell)
              if (!smartCenterEnabled)
                MapSquareButton(
                  icon: Icons.gps_fixed,
                  style: MapButtonStyle
                      .control, // 🔥 Força l'estat elèctric de vora vermella
                  onTap: onCenterOnUser,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAltitudeCapsule(BuildContext context, WidgetRef ref) {
    final userPos = ref.watch(locationProvider);
    final double? altitude = userPos?.altitude;
    final bool isFixed = userPos?.isHgtFixed ?? false;

    return Container(
      height:
          48, // 🎯 Manté exactament la mateixa alçada simètrica de la graella de botons (48px)
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
      ), // Marge lateral perquè el text respiri [INDEX]
      decoration: BoxDecoration(
        color: AppColors
            .primary, // 🟢 Fons sòlid corporatiu exactament igual que els botons de dalt [INDEX]
        borderRadius: BorderRadius.circular(
          12,
        ), // Mateix arrodoniment dels botons superiors [INDEX]
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize
            .min, // 🚀 CRÍTIC: Fa que el contenidor s'estiri horitzontalment de forma elàstica
        children: [
          Icon(
            Icons.filter_hdr_rounded,
            // Si la cota encara no és fixa o és estimada, usem el vermell d'alerta per contrastar sobre el blau
            color: isFixed ? Colors.white : AppColors.redAlert,
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(
            altitude != null ? "${altitude.toStringAsFixed(0)} m" : "--- m",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
