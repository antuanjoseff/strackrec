import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:strack_rec/models/track.dart';
import 'package:strack_rec/models/user_position.dart';
import 'package:strack_rec/utils/max_speed.dart';
import 'package:xml/xml.dart';

void main() {
  group('maximum speed', () {
    final start = DateTime.utc(2024);

    test('requires 30 seconds at or below the threshold', () {
      final maximum = MaxSpeedAccumulator();
      maximum.add(start, 8);
      maximum.add(start.add(const Duration(seconds: 29)), 10);
      expect(maximum.maximum(10), 0);
      maximum.add(start.add(const Duration(seconds: 30)), 10);
      expect(maximum.maximum(10), 8);
      maximum.add(start.add(const Duration(seconds: 60)), 10);
      expect(maximum.maximum(10), 10);
    });

    test(
      'adaptive peak window requires both >= 6s and >= 50m (running vs cycling)',
      () {
        // Running at 12 km/h (3.33 m/s): 6 s is only 20 m (< 50 m), needs 15 s.
        final runner = MaxSpeedAccumulator();
        runner.add(start, 12);
        runner.add(start.add(const Duration(seconds: 6)), 12);
        expect(runner.maximum(10), 0);
        runner.add(start.add(const Duration(seconds: 12)), 12);
        expect(runner.maximum(10), 0);
        runner.add(start.add(const Duration(seconds: 15)), 12);
        expect(runner.maximum(10), 12);

        // Cycling at 36 km/h (10 m/s): 6 s covers 60 m (>= 50 m) -> valid in 6 s.
        final cyclist = MaxSpeedAccumulator();
        cyclist.add(start, 36);
        cyclist.add(start.add(const Duration(seconds: 4)), 36);
        expect(cyclist.maximum(10), 0);
        cyclist.add(start.add(const Duration(seconds: 6)), 36);
        expect(cyclist.maximum(10), 36);
      },
    );

    test('rejects GPS zig-zag bounce even if path distance exceeds 50m', () {
      final maximum = MaxSpeedAccumulator();
      // Bounce back and forth by ~11 m every second (40 km/h raw), net displacement ~0 m.
      for (var s = 0; s <= 10; s++) {
        final lon = s.isEven ? 0.0 : 0.0001;
        maximum.add(
          start.add(Duration(seconds: s)),
          40,
          position: LatLng(0, lon),
        );
      }
      expect(maximum.smoothed, 0);
      expect(maximum.maximum(10), 0);
    });

    test('accepts genuine forward cycling movement over 6 seconds', () {
      final maximum = MaxSpeedAccumulator();
      // Moving east at ~11.1 m/s (~40 km/h) for 6 seconds (~66.7 m straight line).
      for (var s = 0; s <= 6; s++) {
        maximum.add(
          start.add(Duration(seconds: s)),
          40,
          position: LatLng(0, 0.0001 * s),
        );
      }
      expect(maximum.smoothed, 40);
      expect(maximum.maximum(10), 40);
    });

    test('interpolates the start of an irregular 30-second window', () {
      final maximum = MaxSpeedAccumulator();
      maximum.add(start, 4);
      maximum.add(start.add(const Duration(seconds: 10)), 8);
      maximum.add(start.add(const Duration(seconds: 35)), 8);
      expect(maximum.maximum(10), 6);
    });

    test('invalid samples cannot bridge a sustained window', () {
      final maximum = MaxSpeedAccumulator();
      maximum.add(start, 8);
      maximum.add(start.add(const Duration(seconds: 15)), double.nan);
      maximum.add(start.add(const Duration(seconds: 30)), 8);
      expect(maximum.maximum(10), 0);
    });
  });

  group('speed metrics', () {
    test('median of five samples ignores an isolated GPS speed spike', () {
      expect(SpeedSmoother.median([5.8, 6.1, 25.0, 6.0, 5.9]), 6.0);
    });

    test(
      'five valid samples produce a median of the corrected speed',
      () {
        final now = DateTime.utc(2024, 1, 1, 12, 0, 0);
        final points = <UserPosition>[
          UserPosition(
            position: const LatLng(0, 0),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now,
            accuracy: 0,
            distanceAtPoint: 0,
          ),
          UserPosition(
            position: const LatLng(0, 0.0001),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 1)),
            accuracy: 0,
            distanceAtPoint: 10,
          ),
          UserPosition(
            position: const LatLng(0, 0.0002),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 2)),
            accuracy: 0,
            distanceAtPoint: 20,
          ),
          UserPosition(
            position: const LatLng(0, 0.0003),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 3)),
            accuracy: 0,
            distanceAtPoint: 30,
          ),
          UserPosition(
            position: const LatLng(0, 0.0004),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 4)),
            accuracy: 0,
            distanceAtPoint: 40,
          ),
        ];

        final corrected = Track.computeSmoothedSpeeds(points);

        expect(corrected[1], closeTo(40.03, 1.0));
        expect(corrected[4], closeTo(40.03, 1.0));
      },
    );

    test(
      'poor accuracy points are excluded from the 5-point median',
      () {
        final now = DateTime.utc(2024, 1, 1, 12, 0, 0);
        final points = <UserPosition>[
          UserPosition(
            position: const LatLng(0, 0),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now,
            accuracy: 0,
            distanceAtPoint: 0,
          ),
          UserPosition(
            position: const LatLng(0, 0.0001),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 1)),
            accuracy: 0,
            distanceAtPoint: 10,
          ),
          UserPosition(
            position: const LatLng(0, 0.0002),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 2)),
            accuracy: 15,
            distanceAtPoint: 20,
          ),
          UserPosition(
            position: const LatLng(0, 0.0003),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 3)),
            accuracy: 0,
            distanceAtPoint: 30,
          ),
          UserPosition(
            position: const LatLng(0, 0.0004),
            altitude: 0,
            isHgtFixed: false,
            timestamp: now.add(const Duration(seconds: 4)),
            accuracy: 0,
            distanceAtPoint: 40,
          ),
        ];

        final corrected = Track.computeSmoothedSpeeds(points);

        expect(corrected[1], closeTo(40.03, 1.0));
        expect(corrected[4], closeTo(40.03, 1.0));
      },
    );

    test(
      'real hiking track.gpx produces realistic hiking max speed (~6.4 km/h)',
      () {
        final file = File('track.gpx');
        if (!file.existsSync()) return;

        final doc = XmlDocument.parse(file.readAsStringSync());
        final points = <UserPosition>[];
        for (final pt in doc.findAllElements('trkpt')) {
          final lat = double.parse(pt.getAttribute('lat')!);
          final lon = double.parse(pt.getAttribute('lon')!);
          final ele = double.tryParse(pt.getElement('ele')?.innerText ?? '') ?? 0;
          final time = DateTime.parse(pt.getElement('time')!.innerText);
          points.add(
            UserPosition(
              position: LatLng(lat, lon),
              altitude: ele,
              isHgtFixed: false,
              timestamp: time,
              accuracy: 0,
            ),
          );
        }

        final smoothed = Track.computeSmoothedSpeeds(points);
        final acc = MaxSpeedAccumulator();
        for (var i = 0; i < points.length; i++) {
          acc.add(
            points[i].timestamp,
            smoothed[i],
            position: points[i].position,
          );
        }

        final maxKmh = acc.maximum(10);
        expect(maxKmh, greaterThan(5.5));
        expect(maxKmh, lessThan(7.0));
      },
    );
  });
}
