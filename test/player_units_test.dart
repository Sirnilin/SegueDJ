import 'dart:math' as math;


import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segue/core/player/gain.dart';
import 'package:segue/core/player/remote_output.dart';
import 'package:segue/core/player/sleep_timer.dart';

void main() {
  group('Gain', () {
    test('level: unknown loudness stays as is', () {
      expect(Gain.level(null), 1);
      expect(Gain.level(Gain.targetDb), closeTo(1, 1e-9));
    });

    test('level: loud tracks come down, quiet ones up by 3 dB at most', () {
      expect(Gain.level(12), lessThan(1));
      expect(Gain.level(-30), closeTo(1.4125, 1e-3)); // +3 dB cap
      expect(Gain.level(40), closeTo(0.3548, 1e-3)); // -9 dB cap
    });

    test('edge: no fade when off or for short tracks', () {
      const total = Duration(minutes: 3);
      expect(
        Gain.edge(position: Duration.zero, fadeSeconds: 0, total: total),
        1,
      );
      expect(
        Gain.edge(
          position: Duration.zero,
          fadeSeconds: 5,
          total: const Duration(seconds: 15),
        ),
        1,
      );
    });

    test('edge: fades in at the start and out at the end', () {
      const total = Duration(minutes: 3);
      double at(Duration p) =>
          Gain.edge(position: p, fadeSeconds: 6, total: total);
      expect(at(Duration.zero), 0.05);
      expect(at(const Duration(milliseconds: 750)), closeTo(0.5, 1e-9));
      expect(at(const Duration(minutes: 1)), 1);
      expect(at(const Duration(minutes: 2, seconds: 57)), closeTo(0.5, 1e-9));
      expect(at(total), 0);
    });

    test('edge: a trimmed start fades in from the trim', () {
      final g = Gain.edge(
        position: const Duration(seconds: 10),
        fadeSeconds: 6,
        total: const Duration(minutes: 3),
        start: const Duration(seconds: 10),
      );
      expect(g, 0.05);
    });

    // mpv: gain = (volume / 100)³.
    double heard(double v, double gain) =>
        math.pow(Gain.mpvVolume(v, gain) / 100, 3).toDouble();

    test('mpvVolume: gains come out as the amplitude they are', () {
      expect(Gain.mpvVolume(1, 1), closeTo(100, 1e-9));
      expect(Gain.mpvVolume(0.5, 1), closeTo(50, 1e-9)); // the slider as is
      expect(heard(1, 0.5), closeTo(0.5, 1e-9));
      expect(heard(1, Gain.level(12)), closeTo(Gain.level(12), 1e-9));
      expect(Gain.mpvVolume(1, 0), 0);
      expect(Gain.mpvVolume(1, -0.1), 0);
    });

    test('mpvVolume: an equal-power crossfade keeps its power', () {
      for (var x = 0.0; x <= 1; x += 0.1) {
        final a = heard(1, math.sin(x * math.pi / 2));
        final b = heard(1, math.cos(x * math.pi / 2));
        expect(a * a + b * b, closeTo(1, 1e-9));
      }
    });
  });

  group('RemoteOutput', () {
    final t0 = DateTime(2026, 1, 1, 12);

    test('moves on between reports while playing', () {
      final r = RemoteOutput('id', (op, [args]) async {})
        ..report(playing: true, positionMs: 1000, at: t0);
      expect(
        r.position(null, now: t0.add(const Duration(seconds: 2))),
        const Duration(seconds: 3),
      );
    });

    test('stands still while paused and never passes the end', () {
      final r = RemoteOutput('id', (op, [args]) async {})
        ..report(playing: false, positionMs: 1000, at: t0);
      expect(
        r.position(null, now: t0.add(const Duration(minutes: 1))),
        const Duration(seconds: 1),
      );
      r.report(playing: true, positionMs: 1000, at: t0);
      expect(
        r.position(
          const Duration(seconds: 5),
          now: t0.add(const Duration(minutes: 1)),
        ),
        const Duration(seconds: 5),
      );
    });

    test('pausing keeps the position reached', () {
      final r = RemoteOutput('id', (op, [args]) async {})
        ..report(playing: true, positionMs: 0, at: t0);
      r.setPlaying(false, null, now: t0.add(const Duration(seconds: 4)));
      expect(r.playing, isFalse);
      expect(
        r.position(null, now: t0.add(const Duration(minutes: 1))),
        const Duration(seconds: 4),
      );
    });
  });

  group('SleepTimer', () {
    test('fades out over the last ten seconds, then stops', () {
      fakeAsync((async) {
        var stopped = 0;
        final gains = <double>[];
        late final SleepTimer t;
        t = SleepTimer(
          onGain: () => gains.add(t.gain),
          onStop: () => stopped++,
        );
        t.set(const Duration(minutes: 1));
        expect(t.at.value, isNotNull);
        async.elapse(const Duration(seconds: 49));
        expect(gains.where((g) => g < 1), isEmpty);
        async.elapse(const Duration(seconds: 5));
        expect(t.gain, lessThan(1));
        expect(stopped, 0);
        async.elapse(const Duration(seconds: 6));
        expect(stopped, 1);
        expect(t.gain, 1);
        expect(t.at.value, isNull);
      });
    });

    test('cancelling restores the volume and never stops', () {
      fakeAsync((async) {
        var stopped = 0;
        final t = SleepTimer(onGain: () {}, onStop: () => stopped++);
        t.set(const Duration(seconds: 30));
        async.elapse(const Duration(seconds: 25));
        t.set(null);
        async.elapse(const Duration(minutes: 1));
        expect(stopped, 0);
        expect(t.gain, 1);
        expect(t.at.value, isNull);
      });
    });

    test('end of track is a flag, not a timer', () {
      final t = SleepTimer(onGain: () {}, onStop: () {});
      t.set(null, endOfTrack: true);
      expect(t.afterTrack.value, isTrue);
      expect(t.at.value, isNull);
    });
  });
}
