import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:strack_rec/l10n/app_localizations.dart';
import 'package:strack_rec/models/navigation_state.dart';
import 'package:strack_rec/models/user_position.dart';
import 'package:strack_rec/notifiers/imported_track_notifier.dart';
import 'package:strack_rec/notifiers/live_follow_stats_notifier.dart';
import 'package:strack_rec/notifiers/location_notifier.dart';
import 'package:strack_rec/notifiers/navigation_notifier.dart';
import 'package:strack_rec/notifiers/recording_notifier.dart';
import 'package:strack_rec/notifiers/track_settings_notifier.dart';
import 'package:strack_rec/services/gpx_import_service.dart';
import 'package:strack_rec/screens/settings/tabs/track_settings_tab.dart';
import 'package:strack_rec/widgets/custom_settings_card.dart';

class TestLocation extends LocationNotifier {
  @override
  UserPosition? build() => null;

  void update(UserPosition position) => state = position;
}

class TestNavigation extends NavigationNotifier {
  @override
  NavigationState build() => NavigationState(isFollowing: true);
}

UserPosition position(int second, double longitude) => UserPosition(
  position: LatLng(0, longitude),
  altitude: 0,
  isHgtFixed: false,
  timestamp: DateTime.utc(2024).add(Duration(seconds: second)),
  accuracy: 1,
  speed: 5,
);

void main() {
  testWidgets('recording updates the maximum when the threshold changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [locationProvider.overrideWith(TestLocation.new)],
    );
    addTearDown(container.dispose);
    final recorder = container.read(trackRecordingProvider.notifier);
    await tester.pump();
    recorder.startRecording();
    final location = container.read(locationProvider.notifier) as TestLocation;
    location.update(position(0, 0));
    for (var s = 1; s <= 10; s++) {
      location.update(position(s, 0.00005 * s));
    }
    final peak = container.read(trackRecordingProvider).stats.maxSpeed;
    expect(peak, greaterThan(10));
    await container
        .read(trackSettingsProvider.notifier)
        .setMaxSpeedThreshold(30);
    expect(container.read(trackRecordingProvider).stats.maxSpeed, 0);
    await container
        .read(trackSettingsProvider.notifier)
        .setMaxSpeedThreshold(10);
    expect(container.read(trackRecordingProvider).stats.maxSpeed, peak);
    recorder.pauseRecording();
    await tester.pump();
  });

  testWidgets('live following responds to threshold changes without new GPS', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        locationProvider.overrideWith(TestLocation.new),
        navigationProvider.overrideWith(TestNavigation.new),
      ],
    );
    container.read(liveFollowStatsProvider);
    await tester.pump();
    final location = container.read(locationProvider.notifier) as TestLocation;
    location.update(position(0, 0));
    container.read(liveFollowStatsProvider);
    for (var s = 1; s <= 10; s++) {
      location.update(position(s, 0.00005 * s));
      container.read(liveFollowStatsProvider);
    }
    final peak = container.read(liveFollowStatsProvider).maxSpeedKmh;
    expect(peak, greaterThan(10));
    await container
        .read(trackSettingsProvider.notifier)
        .setMaxSpeedThreshold(30);
    expect(container.read(liveFollowStatsProvider).maxSpeedKmh, 0);
    await container
        .read(trackSettingsProvider.notifier)
        .setMaxSpeedThreshold(10);
    expect(container.read(liveFollowStatsProvider).maxSpeedKmh, peak);
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('restored recordings recover the speed maxima', (tester) async {
    SharedPreferences.setMockInitialValues({
      'temp_track_data': jsonEncode({
        'points': [
          for (var s = 0; s <= 10; s++)
            {
              'lat': 0.0,
              'lon': 0.00005 * s,
              'altitude': 0.0,
              'timestamp': '2024-01-01T00:00:${s.toString().padLeft(2, '0')}Z',
              'accuracy': 1.0,
              'speed': s == 0 ? 0.0 : 20.0,
            },
        ],
        'recordingState': 2,
      }),
    });
    final container = ProviderContainer(
      overrides: [locationProvider.overrideWith(TestLocation.new)],
    );
    addTearDown(container.dispose);
    final recorder = container.read(trackRecordingProvider.notifier);
    await recorder.loadFromCache();
    expect(container.read(trackRecordingProvider).stats.maxSpeed, 20);
    await container
        .read(trackSettingsProvider.notifier)
        .setMaxSpeedThreshold(30);
    expect(container.read(trackRecordingProvider).stats.maxSpeed, 0);
    await tester.pump();
  });

  testWidgets('imported tracks update when a saved threshold changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'max_speed_threshold_kmh': 30.0});
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Consumer(
            builder: (context, widgetRef, child) {
              ref = widgetRef;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    ref.read(trackSettingsProvider);
    await tester.pumpAndSettle();
    await GpxImportService.importGpx(ref, '''
      <gpx version="1.1" creator="test">
        <trk><trkseg>
          <trkpt lat="0" lon="0"><ele>0</ele><time>2024-01-01T00:00:00Z</time></trkpt>
          <trkpt lat="0" lon="0.00005"><ele>0</ele><time>2024-01-01T00:00:01Z</time></trkpt>
          <trkpt lat="0" lon="0.00010"><ele>0</ele><time>2024-01-01T00:00:02Z</time></trkpt>
          <trkpt lat="0" lon="0.00015"><ele>0</ele><time>2024-01-01T00:00:03Z</time></trkpt>
          <trkpt lat="0" lon="0.00020"><ele>0</ele><time>2024-01-01T00:00:04Z</time></trkpt>
          <trkpt lat="0" lon="0.00025"><ele>0</ele><time>2024-01-01T00:00:05Z</time></trkpt>
          <trkpt lat="0" lon="0.00030"><ele>0</ele><time>2024-01-01T00:00:06Z</time></trkpt>
          <trkpt lat="0" lon="0.00035"><ele>0</ele><time>2024-01-01T00:00:07Z</time></trkpt>
          <trkpt lat="0" lon="0.00040"><ele>0</ele><time>2024-01-01T00:00:08Z</time></trkpt>
          <trkpt lat="0" lon="0.00045"><ele>0</ele><time>2024-01-01T00:00:09Z</time></trkpt>
          <trkpt lat="0" lon="0.00050"><ele>0</ele><time>2024-01-01T00:00:10Z</time></trkpt>
        </trkseg></trk>
      </gpx>
    ''');
    expect(ref.read(importedTrackProvider)!.stats.maxSpeed, 0);
    await ref.read(trackSettingsProvider.notifier).setMaxSpeedThreshold(10);
    final track = ref.read(importedTrackProvider)!;
    expect(track.stats.maxSpeed, greaterThan(10));
    ref.read(importedTrackProvider.notifier).reverseTrack();
    await ref.read(trackSettingsProvider.notifier).setMaxSpeedThreshold(30);
    expect(ref.read(importedTrackProvider)!.stats.maxSpeed, 0);
  });

  testWidgets('track settings persist the threshold on a narrow screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          locale: Locale('de'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: TrackSettingsTab(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final card = find.widgetWithText(SettingsCard, 'Geschwindigkeitsgrenze');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.descendant(of: card, matching: find.text('10 km/h')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: card,
        matching: find.byIcon(Icons.add_circle_outline),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: card, matching: find.text('11 km/h')),
      findsOneWidget,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('max_speed_threshold_kmh'), 11);
  });
}
