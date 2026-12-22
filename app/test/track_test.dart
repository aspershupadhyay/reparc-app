import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/domain/track.dart';

/// Metres per degree of latitude on the mean earth sphere.
const _mPerDeg = 6371008.8 * pi / 180;

void main() {
  final t0 = DateTime.utc(2026, 3, 2, 6);

  // A straight line north from Bengaluru at [speed] m/s, one fix a second.
  List<TrackPoint> line({
    required int seconds,
    required double speed,
    double accuracy = 5,
    int startSecond = 0,
    double startMetres = 0,
    int segment = 0,
    double Function(int s)? altitude,
  }) => [
    for (var s = 0; s <= seconds; s++)
      TrackPoint(
        at: t0.add(Duration(seconds: startSecond + s)),
        lat: 12.97 + (startMetres + s * speed) / _mPerDeg,
        lon: 77.59,
        accuracy: accuracy,
        altitude: altitude?.call(s),
        segment: segment,
      ),
  ];

  test('a steady 3 km run: distance, moving time, pace, and km splits', () {
    final s = trackStats(line(seconds: 1000, speed: 3), ActivityKind.run);
    expect(s.distance, closeTo(3000, 1));
    expect(s.moving.inSeconds, 1000);
    expect(fmtPace(s.paceSecPerKm), '5:33');
    // Smoothing lags by about a second, which can move a second between
    // splits; the total stays exact.
    for (final x in s.splits) {
      expect(x.time.inSeconds, closeTo(333, 1));
    }
    expect(s.maxSpeed, closeTo(3, 0.01));
  });

  test('standing still, GPS wander adds no distance and no moving time', () {
    final rnd = Random(1);
    final points = [
      for (var s = 0; s < 600; s++)
        TrackPoint(
          at: t0.add(Duration(seconds: s)),
          lat: 12.97 + (rnd.nextDouble() - 0.5) * 6 / _mPerDeg,
          lon: 77.59 + (rnd.nextDouble() - 0.5) * 6 / _mPerDeg,
          accuracy: 8,
        ),
    ];
    final s = trackStats(points, ActivityKind.walk);
    expect(s.distance, lessThan(15), reason: '10 minutes of wander within ±3 m');
    expect(s.moving.inSeconds, lessThan(30));
  });

  test('a GPS jump and imprecise fixes are dropped', () {
    final points = line(seconds: 200, speed: 3);
    points[100] = TrackPoint(at: points[100].at, lat: points[100].lat + 500 / _mPerDeg, lon: 77.59, accuracy: 5);
    points[150] = TrackPoint(at: points[150].at, lat: points[150].lat, lon: 77.59 + 0.01, accuracy: 60);
    final s = trackStats(points, ActivityKind.run);
    expect(s.distance, closeTo(600, 1));
    expect(s.used, hasLength(199));
  });

  test('no distance is counted across a pause', () {
    final first = line(seconds: 100, speed: 3);
    // After the pause the runner starts 2 km away (a bus ride).
    final second = line(seconds: 100, speed: 3, startSecond: 400, startMetres: 2300, segment: 1);
    final s = trackStats([...first, ...second], ActivityKind.run);
    expect(s.distance, closeTo(600, 1));
    expect(s.moving.inSeconds, 200);
  });

  test('a ride at car speed in town is kept; a car on the highway is a jump', () {
    expect(trackStats(line(seconds: 100, speed: 12), ActivityKind.ride).distance, closeTo(1200, 1));
    expect(trackStats(line(seconds: 100, speed: 30), ActivityKind.ride).distance, 0);
    expect(trackStats(line(seconds: 100, speed: 12), ActivityKind.run).distance, 0);
  });

  test('climbing counts real height and ignores altitude noise', () {
    final rnd = Random(3);
    // 60 m of climbing over 600 s, with ±1.5 m of noise on every fix.
    final s = trackStats(
      line(seconds: 600, speed: 2, altitude: (t) => 900 + t * 0.1 + (rnd.nextDouble() - 0.5) * 3),
      ActivityKind.walk,
    );
    expect(s.elevationGain, closeTo(60, 6));
    final flat = trackStats(
      line(seconds: 600, speed: 2, altitude: (t) => 900 + (rnd.nextDouble() - 0.5) * 3),
      ActivityKind.walk,
    );
    expect(flat.elevationGain, lessThan(3));
  });

  test('mile splits and the last part', () {
    final s = trackStats(line(seconds: 1200, speed: 3), ActivityKind.run, splitMetres: 1609.344);
    expect(s.splits, hasLength(3));
    expect(s.splits[0].time.inSeconds, closeTo(536, 1));
    expect(s.splits.last.metres, closeTo(3600 - 2 * 1609.344, 1));
    expect(fmtPace(s.paceSecPerKm, miles: true), '8:56');
  });

  test('current pace follows the last 30 seconds', () {
    final points = [
      ...line(seconds: 300, speed: 2.5),
      ...line(seconds: 60, speed: 4, startSecond: 301, startMetres: 752.5),
    ];
    expect(fmtPace(currentPace(points)), '4:10');
    expect(currentPace(points.take(1).toList()), isNull);
  });

  test('a noisy 1 km walk measures within 3 percent', () {
    for (final seed in [1, 2, 3, 4, 5]) {
      final rnd = Random(seed);
      double noise() => (rnd.nextDouble() + rnd.nextDouble() - 1) * 4;
      final points = [
        for (var s = 0; s <= 714; s++)
          TrackPoint(
            at: t0.add(Duration(seconds: s)),
            lat: 12.97 + (s * 1.4 + noise()) / _mPerDeg,
            lon: 77.59 + noise() / _mPerDeg,
            accuracy: 5,
          ),
      ];
      final d = trackStats(points, ActivityKind.walk).distance;
      expect(d, closeTo(1000, 30), reason: 'seed $seed: ${d.round()} m');
    }
  });

  test('smoothing keeps the corners of a square route', () {
    for (final seed in [1, 2, 3]) {
      final rnd = Random(seed);
      double noise() => (rnd.nextDouble() + rnd.nextDouble() - 1) * 4;
      // Four 250 m sides at 1.4 m/s.
      (double, double) at(double m) {
        final side = (m ~/ 250).clamp(0, 3);
        final r = m - side * 250;
        return switch (side) {
          0 => (r, 0.0),
          1 => (250.0, r),
          2 => (250 - r, 250.0),
          _ => (0.0, 250 - r),
        };
      }

      final points = [
        for (var s = 0; s <= 714; s++)
          () {
            final (n, e) = at(s * 1.4);
            return TrackPoint(
              at: t0.add(Duration(seconds: s)),
              lat: 12.97 + (n + noise()) / _mPerDeg,
              lon: 77.59 + (e + noise()) / (_mPerDeg * cos(12.97 * pi / 180)),
              accuracy: 5,
            );
          }(),
      ];
      final d = trackStats(points, ActivityKind.walk).distance;
      expect(d, closeTo(1000, 30), reason: 'seed $seed: ${d.round()} m');
    }
  });

  group('distance from steps', () {
    test('uses height, with 170 cm when it is missing or not sensible', () {
      expect(stepLength(ActivityKind.walk, 180), closeTo(0.747, 0.001));
      expect(stepLength(ActivityKind.run, null), closeTo(1.02, 0.001));
      expect(stepLength(ActivityKind.run, 20), closeTo(1.02, 0.001));
    });

    test('GPS wins when it measured at least half the step estimate', () {
      final gps = bestDistance(gpsMetres: 900, steps: 1200, kind: ActivityKind.walk, heightCm: 170);
      expect((gps.metres, gps.fromSteps), (900, false));
      final indoor = bestDistance(gpsMetres: 40, steps: 1200, kind: ActivityKind.walk, heightCm: 170);
      expect(indoor.fromSteps, isTrue);
      expect(indoor.metres, closeTo(1200 * 0.7055, 0.01));
    });

    test('rides and a few steps never use steps', () {
      expect(bestDistance(gpsMetres: 0, steps: 5000, kind: ActivityKind.ride).fromSteps, isFalse);
      expect(bestDistance(gpsMetres: 0, steps: 10, kind: ActivityKind.walk).fromSteps, isFalse);
      expect(bestDistance(gpsMetres: 0, steps: null, kind: ActivityKind.run).metres, 0);
    });
  });

  group('a track measured point by point', () {
    /// 40 minutes with noise, two pauses, a lost fix, and a jump.
    List<TrackPoint> rough(int seed) {
      final rnd = Random(seed), out = <TrackPoint>[];
      var m = 0.0;
      for (var s = 0; s < 2400; s++) {
        if (s > 600 && s < 690 || s > 1500 && s < 1560) continue;
        final pausedFor = (s > 900 && s < 1000) || (s > 1800 && s < 1830);
        if (pausedFor) continue;
        m += 2.4 + sin(s / 90);
        out.add(
          TrackPoint(
            at: t0.add(Duration(seconds: s)),
            lat: 12.97 + (m + (rnd.nextDouble() - 0.5) * 8 + (s == 1200 ? 900 : 0)) / _mPerDeg,
            lon: 77.59 + (rnd.nextDouble() - 0.5) * 8 / _mPerDeg,
            accuracy: 4 + rnd.nextDouble() * 6,
            altitude: 900 + 20 * sin(s / 200) + rnd.nextDouble(),
            segment: s < 900
                ? 0
                : s < 1800
                ? 1
                : 2,
          ),
        );
      }
      return out;
    }

    void same(TrackStats a, TrackStats b) {
      expect(a.distance, b.distance);
      expect(a.moving, b.moving);
      expect(a.elevationGain, b.elevationGain);
      expect(a.maxSpeed, b.maxSpeed);
      expect(a.used.length, b.used.length);
      expect(
        [for (final x in a.splits) (x.index, x.metres, x.time)],
        [
          for (final x in b.splits) (x.index, x.metres, x.time),
        ],
      );
    }

    test('gives the same numbers as all points at once, however often it is read', () {
      for (final split in [1000.0, 1609.344]) {
        final points = rough(split.round());
        final meter = TrackMeter(ActivityKind.run, splitMetres: split);
        for (final (i, p) in points.indexed) {
          meter.add(p);
          // Reading in between must not change what comes after.
          if (i % 97 == 0) {
            same(meter.stats(), trackStats(points.sublist(0, i + 1), ActivityKind.run, splitMetres: split));
          }
        }
        same(meter.stats(), trackStats(points, ActivityKind.run, splitMetres: split));
        same(meter.stats(), meter.stats());
      }
    });

    test('splits add up to the whole, in kilometres and in miles', () {
      for (final split in [1000.0, 1609.344]) {
        final s = trackStats(rough(7), ActivityKind.run, splitMetres: split);
        expect(s.splits.length, (s.distance / split).ceil());
        expect(s.splits.fold(0.0, (a, x) => a + x.metres), closeTo(s.distance, 10));
        expect(s.splits.fold(0, (a, x) => a + x.time.inMilliseconds), closeTo(s.moving.inMilliseconds, 5000));
        for (final x in s.splits.take(s.splits.length - 1)) {
          expect(x.metres, split);
          expect(x.time, greaterThan(Duration.zero));
        }
      }
    });
  });

  test('time without a fix is not moving time, but its distance counts', () {
    final s = trackStats([
      ...line(seconds: 200, speed: 3),
      ...line(seconds: 200, speed: 3, startSecond: 500, startMetres: 900),
    ], ActivityKind.run);
    expect(s.distance, closeTo(1500, 5));
    expect(s.moving.inSeconds, closeTo(400, 3), reason: 'The 5 minutes without a fix are left out');
  });

  test('no points, one point, and a few seconds give zero, not an error', () {
    for (final points in [<TrackPoint>[], line(seconds: 0, speed: 3), line(seconds: 3, speed: 1)]) {
      final s = trackStats(points, ActivityKind.run);
      expect(s.distance, lessThan(4));
      expect(s.paceSecPerKm, isNull);
      expect(s.splits, isEmpty);
      expect(trackSamples(s.used, ActivityKind.run, total: s.distance), isEmpty);
      expect(currentPace(s.used), isNull);
    }
  });

  test('midnight and a clock change do not change the numbers', () {
    // Instants are UTC: 29 March 2026, 01:00 UTC, clocks in Europe go from
    // 02:00 to 03:00; and 00:00 UTC is a new day.
    for (final start in [DateTime.utc(2026, 3, 29, 0, 50), DateTime.utc(2026, 3, 28, 23, 50)]) {
      final moved = [
        for (final p in line(seconds: 1200, speed: 3))
          TrackPoint(at: start.add(p.at.difference(t0)), lat: p.lat, lon: p.lon, accuracy: p.accuracy),
      ];
      final s = trackStats(moved, ActivityKind.run);
      expect(s.distance, closeTo(3600, 1));
      expect(s.moving.inSeconds, 1200);
    }
  });

  group('places along the way', () {
    test('show the speed and the height where they were', () {
      // 1 km at 4 m/s, a 5 minute stop, then 1 km at 2.5 m/s up a hill.
      final points = [
        ...line(seconds: 250, speed: 4, altitude: (_) => 900),
        for (var s = 1; s < 300; s++)
          TrackPoint(
            at: t0.add(Duration(seconds: 250 + s)),
            lat: 12.97 + 1000 / _mPerDeg,
            lon: 77.59,
            accuracy: 5,
          ),
        ...line(seconds: 400, speed: 2.5, startSecond: 550, startMetres: 1000, altitude: (s) => 900 + s / 10),
      ];
      final s = trackStats(points, ActivityKind.run);
      final at = trackSamples(s.used, ActivityKind.run, total: s.distance);
      expect(at.first.metres, 0);
      expect(at.last.metres, closeTo(s.distance, 0.001));
      for (var i = 1; i < at.length; i++) {
        expect(at[i].metres, greaterThan(at[i - 1].metres));
        expect(at[i].at.isBefore(at[i - 1].at), isFalse);
      }
      final fast = at.where((x) => x.metres > 200 && x.metres < 800).map((x) => x.speed!);
      final slow = at.where((x) => x.metres > 1200 && x.metres < 1800).map((x) => x.speed!);
      expect(fast, everyElement(closeTo(4, 0.15)));
      expect(slow, everyElement(closeTo(2.5, 0.15)), reason: 'The stop does not slow the pace after it');
      expect(at.first.altitude, closeTo(900, 1));
      expect(at.last.altitude, closeTo(938, 4));
    });

    test('leave out heights the phone was not sure of', () {
      final points = [
        for (final p in line(seconds: 200, speed: 3))
          TrackPoint(at: p.at, lat: p.lat, lon: p.lon, accuracy: 5, altitude: 900, altitudeAccuracy: 40),
      ];
      final s = trackStats(points, ActivityKind.run);
      expect(s.elevationGain, isNull, reason: 'Unknown is not zero');
      expect(trackSamples(s.used, ActivityKind.run, total: s.distance).map((x) => x.altitude), everyElement(isNull));
    });

    test('a five-hour ride stays quick and small', () {
      final points = line(seconds: 18000, speed: 7);
      final watch = Stopwatch()..start();
      final s = trackStats(points, ActivityKind.ride);
      final at = trackSamples(s.used, ActivityKind.ride, total: s.distance);
      expect(at.length, 73);
      expect(at.map((x) => x.speed!), everyElement(closeTo(7, 0.1)));
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });
  });
}
