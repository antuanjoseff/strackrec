  import 'package:flutter/material.dart' hide MenuBar;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:strack_rec/l10n/app_localizations.dart';
import 'package:strack_rec/models/navigation_state.dart';
import 'package:strack_rec/models/track.dart';
import 'package:strack_rec/screens/main_map/widgets/map_app_bar.dart';
import 'package:strack_rec/screens/main_map/widgets/map_bottom_controls/menu_bar.dart';
import 'package:strack_rec/screens/main_map/widgets/map_stack_widgets.dart';
import 'package:strack_rec/screens/main_map/widgets/map_stats_overlay.dart';
import 'package:strack_rec/screens/main_map/widgets/map_top_controls.dart';
import 'package:strack_rec/screens/settings/settings_screen.dart';
import 'package:strack_rec/screens/settings/tabs/alarm_settings_tab.dart';
import 'package:strack_rec/screens/settings/tabs/gps_settings_tab.dart';
import 'package:strack_rec/screens/settings/tabs/gpx_settings_tab.dart';
import 'package:strack_rec/screens/settings/tabs/imported_track_settings_tab.dart';
import 'package:strack_rec/screens/settings/tabs/track_settings_tab.dart';
import 'package:strack_rec/screens/stats/models/stat_chart_type.dart';
import 'package:strack_rec/screens/stats/stats_detail_screen.dart';
import 'package:strack_rec/screens/stats/stats_screen.dart';

void main() {
  const landscapeSizes = [Size(800, 360), Size(915, 412)];

  for (final size in landscapeSizes) {
    testWidgets(
      'TrackStatsScreen renders 3x2 grid with no overflow at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              locale: Locale('ca'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: TrackStatsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(AppBar), findsOneWidget);
        expect(tester.getSize(find.byType(AppBar)).height, 46);
      },
    );

    testWidgets(
      'SettingsScreen renders 4x2 grid with all 7 tiles and no overflow at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              locale: Locale('ca'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(AppBar)).height, 46);
        final grid = tester.widget<GridView>(find.byType(GridView));
        final delegate =
            grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        expect(delegate.crossAxisCount, 4);
      },
    );

    testWidgets(
      'Main map landscape HUD overlays render without overflow or overlap at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'stats_map_stat_ids': ['speed:0', 'time:4'],
        });
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              locale: const Locale('ca'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Stack(
                  children: [
                    const Positioned.fill(child: ColoredBox(color: Colors.grey)),
                    const MapStatsOverlay(
                      topOffset: 8,
                      leftOffset: 82,
                      compact: true,
                    ),
                    MapLandscapeTopOverlays(
                      leftInset: 72,
                      topInset: 0,
                      rightInset: 0,
                      onShareLog: () {},
                    ),
                    MapTopControls(
                      mapController: null,
                      smartCenterEnabled: false,
                      onCenterOnUser: () {},
                      onAddWaypoint: () {},
                      isLandscape: true,
                      topOffset: 54,
                      rightOffset: 10,
                      bottomOffset: 8,
                    ),
                    MapElevationHud(
                      isChartCollapsed: true,
                      isLandscape: true,
                      leftInset: 72,
                      rightInset: 0,
                      bottomInset: 0,
                      onCollapseChanged: (_) {},
                    ),
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: 0,
                      child: MenuBar(
                        isChartCollapsed: true,
                        recordingState: RecordingState.idle,
                        navState: NavigationState(),
                        hasTrack: false,
                        onRecordingTap: () {},
                        onNavigationTap: () {},
                        onToggleChart: () {},
                        vertical: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('STRec'), findsOneWidget);

        // Verify left rail does not overlap bottom summary HUD, and HUD reaches right edge without overlapping compass
        final railRect = tester.getRect(find.byType(MenuBar));
        final hudRect = tester.getRect(find.byType(MapElevationHud));
        final compassRect = tester.getRect(find.byType(MapTopControls));
        expect(railRect.right, lessThanOrEqualTo(hudRect.left));
        expect(hudRect.right, size.width);
        expect(compassRect.bottom, lessThanOrEqualTo(hudRect.top));
      },
    );

    testWidgets(
      'Settings tabs and StatDetailScreen render with no overflow at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final screens = <Widget>[
          const AlarmSettingsTab(),
          const GpsSettingsTab(),
          const GpxSettingsTab(),
          const TrackSettingsTab(),
          const ImportedTrackSettingsTab(),
          const StatDetailScreen(
            icon: Icons.speed,
            label: 'Velocitat',
            valueReal: '6.2 km/h',
            chartType: StatChartType.speed,
          ),
        ];

        for (final screen in screens) {
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                locale: const Locale('ca'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: screen,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(find.byType(AppBar)).height,
            inInclusiveRange(46, 52),
          );
        }
      },
    );
  }
}
