import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:strack_rec/models/user_position.dart';
import 'package:strack_rec/notifiers/helpers/thresholds.dart';
import 'package:strack_rec/utils/geo_utils.dart';

double selectMaxSpeed({
  required double sustained,
  required double smoothed,
  required double threshold,
}) => smoothed > threshold ? smoothed : sustained;

/// Suavitza la velocitat punt a punt amb un filtre unificat:
/// - filtre de precisió GPS (`minAccuracy` inicial, `establishedMinAccuracy` després),
/// - filtre de salts anòmals i acceleració màxima plausible,
/// - mediana mòbil dels últims [windowSize] segments vàlids (resistent a pics aïllats).
class SpeedSmoother {
  SpeedSmoother({
    this.windowSize = TrackThresholds.speedSmoothingWindow,
    this.minAccuracy = TrackThresholds.speedMinAccuracyMeters,
    this.establishedMinAccuracy =
        TrackThresholds.speedEstablishedMinAccuracyMeters,
    this.maxAccelerationKmhPerSecond =
        TrackThresholds.speedMaxAccelerationKmhPerSecond,
    this.maxStepMeters = 200.0,
    this.maxSpeedKmh = 130.0,
  });

  final int windowSize;
  final double minAccuracy;
  final double establishedMinAccuracy;
  final double maxAccelerationKmhPerSecond;
  final double maxStepMeters;
  final double maxSpeedKmh;

  final List<double> _recentValidSpeeds = [];
  UserPosition? _lastPoint;
  double? _lastValidSegmentSpeed;
  int _pointCount = 0;

  void reset() {
    _recentValidSpeeds.clear();
    _lastPoint = null;
    _lastValidSegmentSpeed = null;
    _pointCount = 0;
  }

  /// Restaura l'estat intern després de recuperar punts de la caché.
  void restore(List<UserPosition> points) {
    reset();
    if (points.isEmpty) return;
    _pointCount = points.length;
    _lastPoint = points.last;
    for (final point in points) {
      if (point.speed.isFinite && point.speed > 0.0) {
        _recentValidSpeeds.add(point.speed);
        if (_recentValidSpeeds.length > windowSize) {
          _recentValidSpeeds.removeAt(0);
        }
        _lastValidSegmentSpeed = point.speed;
      }
    }
  }

  double add(UserPosition point) {
    _pointCount += 1;
    final previousPoint = _lastPoint;
    _lastPoint = point;

    if (previousPoint != null) {
      final accuracyLimit = _pointCount <= windowSize
          ? minAccuracy
          : establishedMinAccuracy;
      if (previousPoint.accuracy < accuracyLimit &&
          point.accuracy < accuracyLimit) {
        final dtSeconds =
            point.timestamp.difference(previousPoint.timestamp).inMilliseconds /
            1000.0;
        final meters = distanceBetween(
          previousPoint.position.latitude,
          previousPoint.position.longitude,
          point.position.latitude,
          point.position.longitude,
        );

        if (dtSeconds > 0.0 && meters.isFinite && meters > 0.0) {
          final candidateSpeed = (meters / dtSeconds) * 3.6;
          final isAnomalousJump =
              meters >= maxStepMeters || candidateSpeed > maxSpeedKmh;
          if (isAnomalousJump) {
            _recentValidSpeeds.clear();
          } else {
            final maxPlausibleSpeed = _lastValidSegmentSpeed == null
                ? double.infinity
                : _lastValidSegmentSpeed! +
                      maxAccelerationKmhPerSecond * dtSeconds;
            if (candidateSpeed <= maxPlausibleSpeed) {
              _lastValidSegmentSpeed = candidateSpeed;
              _recentValidSpeeds.add(candidateSpeed);
              if (_recentValidSpeeds.length > windowSize) {
                _recentValidSpeeds.removeAt(0);
              }
            }
          }
        }
      }
    }

    if (_recentValidSpeeds.isEmpty) return 0.0;
    return median(_recentValidSpeeds);
  }

  static double median(List<double> values) {
    if (values.isEmpty) return 0.0;
    final sorted = List<double>.of(values)..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) {
      return sorted[mid];
    }
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }
}

class MaxSpeedAccumulator {
  MaxSpeedAccumulator({
    this.windowSeconds = TrackThresholds.maxSustainedSpeedWindowSeconds,
    this.peakWindowSeconds = TrackThresholds.maxPeakSpeedWindowSeconds,
    this.minWindowDistanceMeters =
        TrackThresholds.maxSpeedMinWindowDistanceMeters,
    this.minNetDisplacementRatio =
        TrackThresholds.maxSpeedMinNetDisplacementRatio,
  });

  final int windowSeconds;
  final int peakWindowSeconds;
  final double minWindowDistanceMeters;
  final double minNetDisplacementRatio;
  final List<
    ({
      DateTime time,
      double speed,
      LatLng? position,
      double cumulativeDistance,
    })
  >
  _recent = [];
  double sustained = 0;
  double smoothed = 0;

  void add(DateTime time, double speed, {LatLng? position}) {
    if (!speed.isFinite || speed < 0) {
      _recent.clear();
      return;
    }
    if (_recent.isNotEmpty && time.isBefore(_recent.last.time)) {
      _recent.clear();
    }

    var stepDistance = 0.0;
    if (_recent.isNotEmpty) {
      final prev = _recent.last;
      if (position != null && prev.position != null) {
        final meters = distanceBetween(
          prev.position!.latitude,
          prev.position!.longitude,
          position.latitude,
          position.longitude,
        );
        if (meters.isFinite && meters > 0.0) {
          stepDistance = meters;
        }
      } else {
        final dtSeconds =
            time.difference(prev.time).inMilliseconds / 1000.0;
        if (dtSeconds > 0.0) {
          stepDistance = ((prev.speed + speed) / 2.0 / 3.6) * dtSeconds;
        }
      }
    }

    final cumulativeDistance =
        (_recent.isEmpty ? 0.0 : _recent.last.cumulativeDistance) +
        stepDistance;

    _recent.add((
      time: time,
      speed: speed,
      position: position,
      cumulativeDistance: cumulativeDistance,
    ));

    if (peakWindowSeconds <= 0) {
      if (speed > smoothed) smoothed = speed;
    } else {
      final adaptiveMinimum = _minimumOverAdaptiveWindow(time);
      if (adaptiveMinimum != null && adaptiveMinimum > smoothed) {
        smoothed = adaptiveMinimum;
      }
    }

    final sustainedMinimum = _minimumOverWindow(time, windowSeconds);
    if (sustainedMinimum != null && sustainedMinimum > sustained) {
      sustained = sustainedMinimum;
    }

    final retentionSeconds = windowSeconds >= peakWindowSeconds
        ? windowSeconds
        : peakWindowSeconds;
    final retentionStart = time.subtract(Duration(seconds: retentionSeconds));
    while (_recent.length > 1 && !_recent[1].time.isAfter(retentionStart)) {
      _recent.removeAt(0);
    }
  }

  double? _minimumOverAdaptiveWindow(DateTime time) {
    final latest = _recent.last;
    final minDurationMs = peakWindowSeconds * 1000;
    final maxDurationMs = windowSeconds * 1000;

    var startIndex = -1;
    for (var i = _recent.length - 1; i >= 0; i--) {
      final elapsedMs = time.difference(_recent[i].time).inMilliseconds;
      if (elapsedMs < minDurationMs) continue;
      final windowDistance =
          latest.cumulativeDistance - _recent[i].cumulativeDistance;
      if (windowDistance >= minWindowDistanceMeters ||
          elapsedMs >= maxDurationMs) {
        startIndex = i;
        break;
      }
    }
    if (startIndex < 0) return null;

    final left = _recent[startIndex];
    final windowDistance = latest.cumulativeDistance - left.cumulativeDistance;

    // Comprovació anti-rebot (zig-zag GPS): la distància en línia recta ha de
    // ser coherent amb la distància recorreguda dins la finestra.
    if (left.position != null &&
        latest.position != null &&
        windowDistance > 0.0) {
      final netDistance = distanceBetween(
        left.position!.latitude,
        left.position!.longitude,
        latest.position!.latitude,
        latest.position!.longitude,
      );
      if (netDistance.isFinite &&
          netDistance / windowDistance < minNetDisplacementRatio) {
        return null;
      }
    }

    // Si la finestra està limitada pel temps mínim (velocitats altes),
    // interpola el punt d'inici exacte com a _minimumOverWindow.
    final minWindowStart = time.subtract(Duration(seconds: peakWindowSeconds));
    var minimum = left.speed;
    if (left.time.isBefore(minWindowStart) &&
        startIndex + 1 < _recent.length &&
        _recent[startIndex + 1].time.isAfter(minWindowStart)) {
      final right = _recent[startIndex + 1];
      final totalMs = right.time.difference(left.time).inMilliseconds;
      if (totalMs > 0) {
        final elapsedMs = minWindowStart.difference(left.time).inMilliseconds;
        final ratio = elapsedMs / totalMs;
        final distAtMinWindowStart =
            left.cumulativeDistance +
            (right.cumulativeDistance - left.cumulativeDistance) * ratio;
        if (latest.cumulativeDistance - distAtMinWindowStart >=
            minWindowDistanceMeters) {
          minimum = left.speed + (right.speed - left.speed) * ratio;
        }
      }
    }

    for (var i = startIndex + 1; i < _recent.length; i++) {
      if (_recent[i].speed < minimum) minimum = _recent[i].speed;
    }
    return minimum;
  }

  double? _minimumOverWindow(DateTime time, int seconds) {
    final windowStart = time.subtract(Duration(seconds: seconds));
    var startIndex = -1;
    for (var i = _recent.length - 1; i >= 0; i--) {
      if (!_recent[i].time.isAfter(windowStart)) {
        startIndex = i;
        break;
      }
    }
    if (startIndex < 0) return null;

    final left = _recent[startIndex];
    var minimum = left.speed;
    if (left.time != windowStart && startIndex + 1 < _recent.length) {
      final right = _recent[startIndex + 1];
      final totalMs = right.time.difference(left.time).inMilliseconds;
      if (totalMs > 0) {
        final elapsedMs = windowStart.difference(left.time).inMilliseconds;
        minimum += (right.speed - minimum) * elapsedMs / totalMs;
      }
    }
    for (var i = startIndex + 1; i < _recent.length; i++) {
      if (_recent[i].speed < minimum) minimum = _recent[i].speed;
    }
    return minimum;
  }

  double maximum(double threshold) => selectMaxSpeed(
    sustained: sustained,
    smoothed: smoothed,
    threshold: threshold,
  );
}
