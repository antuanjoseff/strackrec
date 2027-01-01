import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:strack_rec/models/navigation_state.dart';
import 'package:strack_rec/models/track.dart';
import 'package:strack_rec/models/user_position.dart';
import 'package:strack_rec/notifiers/imported_track_notifier.dart';
import 'package:strack_rec/notifiers/location_notifier.dart';
import 'package:strack_rec/notifiers/navigation_notifier.dart';

class _TestLocation extends LocationNotifier {
  @override
  UserPosition? build() => null;

  void moveTo(double lat, double lon, int second) {
    state = UserPosition(
      position: LatLng(lat, lon),
      altitude: 100,
      isHgtFixed: false,
      timestamp: DateTime.utc(2027, 1, 1).add(Duration(seconds: second)),
      accuracy: 2,
      speed: 1.5,
      heading: 0,
    );
  }
}

class _TestNavigation extends NavigationNotifier {
  void startTestFollow() {
    state = NavigationState(isFollowing: true, mode: FollowMode.initializing);
  }
}

Track _buildStraightTrack(int pointCount) {
  final base = DateTime.utc(2027, 1, 1);
  // ~11 m north per point -> 200 points = ~2.2 km
  final points = List.generate(
    pointCount,
    (i) => UserPosition(
      position: LatLng(41.0 + i * 0.0001, 2.0),
      altitude: 100,
      isHgtFixed: false,
      timestamp: base.add(Duration(seconds: i * 5)),
      accuracy: 2,
      distanceAtPoint: i * 11.1,
    ),
  );
  return Track(points: points, recordingState: RecordingState.idle);
}

void main() {
  testWidgets(
    'resuming after pause while offTrack detects onTrack even beyond +-80 segments',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer(
        overrides: [
          locationProvider.overrideWith(_TestLocation.new),
          navigationProvider.overrideWith(_TestNavigation.new),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(importedTrackProvider.notifier)
          .setTrack(_buildStraightTrack(200));

      final nav = container.read(navigationProvider.notifier) as _TestNavigation;
      final loc = container.read(locationProvider.notifier) as _TestLocation;
      nav.startTestFollow();

      // 1. Enter onTrack near segment 2
      loc.moveTo(41.0002, 2.0, 1);
      expect(container.read(navigationProvider).mode, FollowMode.onTrack);

      // 2. Drift east > 35m over several fixes so trendingAway triggers offTrack
      for (var i = 1; i <= 6; i++) {
        loc.moveTo(41.0002, 2.0 + i * 0.0002, 1 + i);
      }
      expect(container.read(navigationProvider).mode, FollowMode.offTrack);
      expect(container.read(navigationProvider).isOffTrack, isTrue);

      // 3. Pause while offTrack
      nav.togglePause();
      expect(container.read(navigationProvider).isPaused, isTrue);

      // 4. While paused, move back onto the track at segment 150 (> 80 segments ahead)
      loc.moveTo(41.0150, 2.0, 20);
      expect(container.read(navigationProvider).mode, FollowMode.offTrack);

      // 5. Resume -> must immediately re-evaluate and detect onTrack
      nav.togglePause();
      final resumed = container.read(navigationProvider);
      expect(resumed.isPaused, isFalse);
      expect(resumed.mode, FollowMode.onTrack);
      expect(resumed.isOffTrack, isFalse);
      expect(resumed.showBackOnTrackSnackbar, isTrue);

      await tester.pump();
    },
  );
}
