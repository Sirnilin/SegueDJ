part of 'player_handler.dart';

/// DJ mix: two players crossfading, beat-matched when the tempos meet.
extension HandlerMix on SegueAudioHandler {
  /// The current song as a whole file, once playing it fetched every byte
  /// (see ChunkProxy.teeDir); null if it won't be. For the offline cache.
  Future<File?> keptFile(Track t) {
    final u = _currentUri;
    if (t.key != current?.key ||
        u == null ||
        !u.startsWith('http://127.0.0.1')) {
      return Future.value(null);
    }
    return ChunkProxy.instance.kept(Uri.parse(u));
  }

  Future<void> _setTempo(double t) async {
    // With a pitch shift on, the tempo can't change without the pitch:
    // the mix then keeps each song's own tempo.
    if (!_fx.plainPitch) t = 1;
    _tempo = t;
    await _mpv('speed', _fx.mpvSpeedAt(t).toStringAsFixed(6));
  }

  void _maybeMix(Duration pos) {
    if (fadeSeconds < 1 ||
        _mix != null ||
        _gapless != null ||
        _mixStarting ||
        _mixFailedToken == _loadToken ||
        _loading ||
        sleepAfterTrack.value ||
        _index >= _tracks.length - 1 ||
        !_player.state.playing) {
      return;
    }
    final end = _trimEnd ?? mediaItem.value?.duration;
    if (end == null || end < const Duration(seconds: 30)) return;
    final left = end - pos;
    // The hand-over takes ~3-4 s to prepare (see _startMix), more on a
    // slow network: begin early, so the crossfade keeps its full length.
    if (left > Duration(milliseconds: (fadeSeconds * 1000).round() + 6000) ||
        left < const Duration(seconds: 4)) {
      return;
    }
    unawaited(_startMix(pos));
  }

  /// The outgoing song moves to a second player (same moment, same
  /// sound), the main player starts the next one silently, and [_runMix]
  /// crosses them over.
  Future<void> _startMix(Duration pos, {int attempt = 0}) async {
    final uri = _currentUri;
    if (uri == null) return;
    _mixStarting = true;
    final token = _loadToken;
    final sw = Stopwatch()..start();
    final songEnd = _trimEnd ?? mediaItem.value?.duration;
    debugPrint(
      'mix start at ${SegueAudioHandler._fmt(pos)} of ${SegueAudioHandler._fmt(songEnd)}'
      '${attempt > 0 ? ' (again)' : ''}, fade ${fadeSeconds}s',
    );
    var retry = false;
    try {
      // Tempo first (usually known already): the hand-over below must not
      // wait for anything.
      _mixTempo = 1;
      _beatPlan = await _makeBeatPlan();
      if (token != _loadToken) return;
      final bpm = bpmFor;
      if (_beatPlan != null) {
        _mixTempo = _beatPlan!.speed;
      } else if (matchTempo && _fx.plainPitch && bpm != null) {
        final next = _tracks[_index + 1];
        final both =
            await (
              bpm(_tracks[_index]).catchError((Object _) => null),
              bpm(next).catchError((Object _) => null),
            ).wait.timeout(
              // Fetched when the song started; if it isn't known by now,
              // the mix goes on at the song's own tempo.
              const Duration(milliseconds: 400),
              onTimeout: () => (null, null),
            );
        final (a, b) = both;
        if (a != null && b != null) {
          // Half or double time counts as the same beat; tempos that are
          // simply far apart stay as they are (a push toward a tempo it
          // can't come near only bends the sound).
          var r = a * _tempo / b;
          while (r > 1.4) {
            r /= 2;
          }
          while (r < 0.7) {
            r *= 2;
          }
          if ((r - 1).abs() <= 0.1) _mixTempo = r.clamp(0.96, 1.04);
        }
      }
      if (token != _loadToken) return;

      final tail = _tailPlayer();
      final native = tail.platform;
      if (native is NativePlayer) {
        await native.setProperty('cache-on-disk', 'no');
        await native.setProperty(
          'audio-pitch-correction',
          _fx.plainPitch ? 'yes' : 'no',
        );
        await native.setProperty(
          'demuxer-lavf-o',
          _currentHls ? 'http_persistent=0' : '',
        );
        await native.setProperty(
          'speed',
          _fx.mpvSpeedAt(_tempo).toStringAsFixed(6),
        );
        await native.setProperty('af', _fx.mpvAf);
        // Not 'ao': two AudioTrack outputs at once crash this libmpv (one
        // reopening frees what the other's thread still uses), so the
        // second player stays on its default output.
      }
      _tailNormGain = _normGain;
      // The second player waits, silent and paused, a little ahead of this
      // one; when this one reaches that moment, they swap in one go. (Both
      // playing the song at once, slightly apart, sounded doubled.)
      final at =
          _player.state.position +
          Duration(milliseconds: attempt == 0 ? 2500 : 4500);
      await tail.setVolume(0);
      await tail.open(Media(uri, start: at), play: false);
      await tail.stream.duration
          .firstWhere((d) => d > Duration.zero)
          .timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 300)); // buffer
      if (token != _loadToken) return;
      if (_player.state.position >= at) {
        throw StateError('the second player was too slow');
      }
      // Its sound device takes a moment to start (about as long as last
      // time): started that much early, it is nearly level already.
      final lead = Duration(
        milliseconds: (lastMixTailLag?.inMilliseconds ?? 200).clamp(0, 400),
      );
      await _player.stream.position
          .firstWhere((p) => p >= at - lead - const Duration(milliseconds: 25))
          .timeout(Duration(seconds: attempt == 0 ? 4 : 7));
      if (token != _loadToken) return;
      final started = Stopwatch()..start();
      unawaited(tail.play());
      lastMixSlip = _player.state.position - (at - lead);
      // Silent until it really plays (its sound device may take a moment
      // to start): only then does it take over, so there's no gap.
      await tail.stream.position
          .firstWhere((p) => p >= at + const Duration(milliseconds: 20))
          .timeout(const Duration(seconds: 2));
      lastMixTailLag = started.elapsed - const Duration(milliseconds: 20);
      if (lastMixTailLag! < Duration.zero) lastMixTailLag = Duration.zero;
      if (token != _loadToken) return;
      // It started a little late, so it is behind by that much: swapping
      // now would play that bit twice (a stutter and a click). Still
      // silent, it catches up first.
      await _alignTail(tail);
      if (token != _loadToken) return;
      // From here the tail carries the old song; the main one goes on.
      // Both play the same sound now, so the volume moves across in many
      // small steps: each player applies a change at its own next block,
      // a moment apart, and a small step leaves no audible dip or bump.
      // The tail goes up before the main one comes down each time.
      // On phones a change reaches the speaker only after the sound
      // output's buffer, and each player gets there at its own moment: a
      // quick swap could have both at full for a moment, the same song
      // twice as loud. Spread over most of a second, they stay level.
      final edge = _edgeGain;
      final mobile = Platform.isAndroid || Platform.isIOS;
      final steps = mobile ? 24 : 16;
      final pause = Duration(milliseconds: mobile ? 30 : 12);
      for (var k = 1; k <= steps; k++) {
        await _tailVolume(tail, k / steps);
        _edgeGain = edge * (1 - k / steps);
        await _applyVolume();
        if (k < steps) await Future<void>.delayed(pause);
      }
      _mixOldEnd = _trimEnd ?? mediaItem.value?.duration;
      if (token != _loadToken) return;
      final plan = _beatPlan;
      debugPrint(
        'mix hand-over in ${sw.elapsedMilliseconds} ms (slip '
        '${lastMixSlip?.inMilliseconds} ms, tail lag '
        '${lastMixTailLag?.inMilliseconds} ms, aligned to '
        '${((lastMixAlign ?? 0) * 1000).toStringAsFixed(2)} ms), beat plan '
        '${plan == null ? 'none' : '${plan.speed.toStringAsFixed(3)}x from ${plan.newStart.toStringAsFixed(2)}s'}',
      );
      _handedOver = true;
      await _playIndex(
        _index + 1,
        mixing: true,
        startAt: plan == null
            ? null
            : Duration(microseconds: (plan.newStart * 1e6).round()),
        hold: plan != null,
      );
    } catch (e) {
      debugPrint('mix failed after ${sw.elapsedMilliseconds} ms: $e');
      _stopMix();
      final left = songEnd == null
          ? Duration.zero
          : songEnd - _player.state.position;
      if (token == _loadToken &&
          attempt == 0 &&
          _player.state.playing &&
          left > const Duration(seconds: 7)) {
        // The second player was slow to start (a busy network): once more,
        // with more time to get ready, before giving up on the crossfade.
        retry = true;
      } else if (token == _loadToken) {
        // No mix this time: at least no pause, the next song follows
        // straight on (gapless) instead of after the old one has ended.
        _mixFailedToken = token;
        debugPrint('mix: gapless instead');
      }
    } finally {
      _mixStarting = false;
    }
    if (retry) {
      unawaited(_startMix(_player.state.position, attempt: 1));
    }
  }

  @visibleForTesting
  Duration? get debugMixOldEnd => _mixOldEnd;

  /// Where the outgoing song is during a mix (the second player once it
  /// carries it), and the incoming one (tests look for stalls).
  @visibleForTesting
  ({Duration old, Duration incoming, bool handedOver}) get debugMixPositions {
    final t = _tail;
    final over = t != null && t.state.playing;
    return (
      old: over ? t.state.position : _player.state.position,
      incoming: _player.state.position,
      handedOver: over,
    );
  }

  /// Brings the (silent) second player level with the main one: a little
  /// faster or slower for a moment, so both are at the same sample.
  ///
  /// The second player runs faster (or slower) for exactly as long as it
  /// takes, then it's measured again.
  Future<void> _alignTail(Player tail) async {
    final main = _player.platform;
    final second = tail.platform;
    if (main is! NativePlayer || second is! NativePlayer) return;
    final base = _fx.mpvSpeedAt(_tempo);
    // audio-pts follows the sound itself, to a fraction of a millisecond
    // (time-pos moves in whole audio blocks). The first readings after a
    // speed change are left out: it takes a moment to settle.
    Future<double?> gap() async {
      final seen = <double>[];
      for (var i = 0; i < 7; i++) {
        final a = double.tryParse(await main.getProperty('audio-pts'));
        final b = double.tryParse(await second.getProperty('audio-pts'));
        if (a == null || b == null) return null;
        if (i >= 2) seen.add(a - b); // > 0: the second one is behind
        await Future<void>.delayed(const Duration(milliseconds: 12));
      }
      seen.sort();
      return seen[seen.length ~/ 2];
    }

    // Silent, so its pitch doesn't matter: plain resampling, no tempo
    // filter whose own delay would change with every speed change.
    final pitch = _fx.plainPitch ? 'yes' : 'no';
    await second.setProperty('audio-pitch-correction', 'no');
    try {
      for (var round = 0; round < 5; round++) {
        final g = await gap();
        if (g == null) return;
        lastMixAlign = g;
        if (g.abs() > 1.5) {
          // It opened somewhere else in the song: taking over would jump.
          throw StateError(
            'the second player is ${g.toStringAsFixed(1)} s off',
          );
        }
        if (g.abs() < 0.0005) return;
        // Time is short (the song was moved near its end): the crossfade
        // matters more than the last few milliseconds.
        final end = _trimEnd ?? mediaItem.value?.duration;
        if (round > 0 &&
            end != null &&
            end - _player.state.position < const Duration(seconds: 5)) {
          return;
        }
        // Big gaps quickly, the last bit gently.
        final f = g.abs() > 0.02 ? 0.25 : 0.05;
        final nudge = g > 0 ? f : -f;
        await second.setProperty(
          'speed',
          (base * (1 + nudge)).toStringAsFixed(6),
        );
        await Future<void>.delayed(
          Duration(microseconds: (g / (base * nudge) * 1e6).round()),
        );
        await second.setProperty('speed', base.toStringAsFixed(6));
        // What was already queued for the sound device plays out first:
        // only then does the change show.
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      lastMixAlign = await gap();
    } finally {
      await second.setProperty('speed', base.toStringAsFixed(6));
      await second.setProperty('audio-pitch-correction', pitch);
    }
  }

  /// Equal-power crossfade: the new song rises while the old one falls.
  void _runMix() {
    final tail = _tail;
    if (tail == null) return;
    final plan = _beatPlan;
    if (plan != null) {
      unawaited(_runBeatMix(tail, plan, _loadToken));
      return;
    }
    unawaited(_runPlainMix(tail, _loadToken));
  }

  Future<void> _runPlainMix(Player tail, int token) async {
    // The new song has only been opened: its sound may still be on the
    // way (a stream buffering). Fading the old one out meanwhile left a
    // hole, then the new one came in at once, loud. The crossfade starts
    // when it really plays.
    final wait = Stopwatch()..start();
    final main = _player.platform;
    if (main is NativePlayer) {
      double? first;
      while (wait.elapsedMilliseconds < 5000) {
        if (token != _loadToken || _tail != tail) return;
        final p = double.tryParse(await main.getProperty('audio-pts'));
        if (p != null) {
          first ??= p;
          if (p > first + 0.04) break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
    }
    if (token != _loadToken || _tail != tail) return;
    lastMixNewLag = wait.elapsed;
    debugPrint('mix: the new song sounds after ${wait.elapsedMilliseconds} ms');
    // Started late (slow network)? The fade is shortened so the old song
    // doesn't run out while the new one is still quiet.
    var total = fadeSeconds * 1000.0;
    final end = _mixOldEnd;
    if (end != null) {
      final left = (end - tail.state.position).inMilliseconds.toDouble();
      if (left < total) total = math.max(1500, left);
    }
    final clock = Stopwatch()..start();
    _mix?.cancel();
    _mix = Timer.periodic(const Duration(milliseconds: 50), (t) {
      final x = (clock.elapsedMilliseconds / total).clamp(0.0, 1.0);
      _mixProgress = x;
      _edgeGain = math.sin(x * math.pi / 2);
      _applyVolume();
      _tailVolume(tail, math.cos(x * math.pi / 2));
      if (x >= 1) {
        _mixProgress = 0;
        t.cancel();
        _mix = null;
        _handedOver = false;
        tail.stop();
        _easeTempo();
      }
    });
  }

  Future<BeatPlan?> _makeBeatPlan() async {
    final svc = beats;
    if (svc == null || !matchTempo || !_fx.plainPitch) return null;
    if (_index + 1 >= _tracks.length) return null;
    final cur = _tracks[_index];
    final next = _tracks[_index + 1];
    final end = _trimEnd ?? mediaItem.value?.duration;
    if (end == null) return null;
    try {
      final start = await _startOf(next).timeout(
        const Duration(milliseconds: 400),
        onTimeout: () => Duration.zero,
      );
      // Analysed when the song started; not known by now, no beat match.
      final (o, n) = await (svc.outro(cur, end), svc.intro(next, start)).wait
          .timeout(
            const Duration(milliseconds: 800),
            onTimeout: () => (null, null),
          );
      debugPrint('beat plan: out $o, in $n (from $start)');
      if (o == null || n == null || !o.reliable || !n.reliable) return null;
      final plan = BeatPlan.make(
        old: o,
        incoming: n,
        oldSpeed: _tempo,
        from: start.inMicroseconds / 1e6,
      );
      if (plan == null) debugPrint('beat plan: tempos too far apart');
      return plan;
    } catch (_) {
      return null;
    }
  }

  /// The next song waits on the first beat of a bar; when the old one
  /// reaches a bar, it starts, and through the crossfade its speed is
  /// nudged (a few per cent at most) to keep the two songs' beats together.
  Future<void> _runBeatMix(Player tail, BeatPlan plan, int token) async {
    double secs(Duration d) => d.inMicroseconds / 1e6;
    lastMixWasBeatMatched = false;
    try {
      // The old song's next bar, far enough ahead to be on time for it.
      final oldSpeed = plan.oldSpeed;
      final bar = plan.old.barAtOrAfter(secs(tail.state.position) + 0.3);
      // Starting takes a moment: ask that much early (learnt from the
      // previous mixes).
      final lead = _beatLead;
      await tail.stream.position
          .firstWhere((p) => secs(p) >= bar - lead * oldSpeed)
          .timeout(const Duration(seconds: 12));
      if (token != _loadToken) return;
      await _player.play();
      _beatHold = false;
      // Its "playing" passed while held: the system hears it now.
      _broadcastState();
      lastMixWasBeatMatched = true;
      final end = _mixOldEnd;
      debugPrint(
        'beat mix: in on the bar at ${bar.toStringAsFixed(2)}s, old music '
        'left ${end == null ? '?' : (secs(end) - secs(tail.state.position)).toStringAsFixed(1)}s',
      );
    } catch (e) {
      debugPrint('beat mix: $e');
      _beatHold = false;
      if (token != _loadToken) return;
      await _player.play();
      _broadcastState();
    }
    // The crossfade lasts whole bars (at least two).
    final barWall = 4 * plan.old.period / plan.oldSpeed;
    final bars = math.max(2, (fadeSeconds / barWall).round());
    var total = bars * barWall * 1000;
    final end = _mixOldEnd;
    if (end != null) {
      final left = (end - tail.state.position).inMilliseconds / plan.oldSpeed;
      if (left < total) total = math.max(1500, left);
    }
    final clock = Stopwatch()..start();
    var speed = plan.speed;
    var worst = 0.0;
    double? smooth;
    var first = true;
    // mpv reports positions in steps; between them each song moves on at
    // its speed, so the reading is carried forward by the clock.
    final oldPos = TrackedPosition(tail, () => plan.oldSpeed);
    final newPos = TrackedPosition(_player, () => speed);
    // Where each song really sounds: audio-pts, read from both players at
    // the same moment (time-pos moves in whole audio blocks and arrives
    // late, which alone made the beats look 100 ms apart).
    final mainNp = _player.platform;
    final tailNp = tail.platform;
    ({double old, double neu})? pts;
    var reading = false;
    void readPts() {
      if (reading || mainNp is! NativePlayer || tailNp is! NativePlayer) {
        return;
      }
      reading = true;
      () async {
        try {
          final o = double.tryParse(await tailNp.getProperty('audio-pts'));
          final n = double.tryParse(await mainNp.getProperty('audio-pts'));
          pts = o == null || n == null ? null : (old: o, neu: n);
        } catch (_) {
          pts = null;
        } finally {
          reading = false;
        }
      }();
    }

    debugMixBeatTrace.clear();
    _mix?.cancel();
    _mix = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (token != _loadToken) {
        t.cancel();
        return;
      }
      final x = (clock.elapsedMilliseconds / total).clamp(0.0, 1.0);
      _mixProgress = x;
      _edgeGain = math.sin(x * math.pi / 2);
      _applyVolume();
      _tailVolume(tail, math.cos(x * math.pi / 2));
      // Beat lock: where each song is within its beat.
      final heard = pts;
      readPts();
      final po = plan.old.phaseAt(heard?.old ?? oldPos.now);
      final xn =
          ((heard?.neu ?? newPos.now) - plan.incoming.firstBeat) /
          plan.newPeriod;
      var raw = (xn - xn.floorToDouble()) - po;
      if (raw > 0.5) raw -= 1;
      if (raw < -0.5) raw += 1;
      final d = smooth = smooth == null ? raw : smooth! * 0.6 + raw * 0.4;
      final ms = d * plan.old.period / plan.oldSpeed * 1000;
      debugMixBeatTrace.add(ms);
      if (first && clock.elapsedMilliseconds > 400) {
        // How late the start really was teaches the next mix's lead.
        first = false;
        _beatLead = (_beatLead + d * plan.old.period / plan.oldSpeed).clamp(
          0.0,
          0.25,
        );
      }
      // Judged while both are heard (not as the old one fades out).
      if (x > 0.4 && x < 0.9 && ms.abs() > worst) worst = ms.abs();
      // Ahead: a little slower; behind: a little faster.
      final want = plan.speed * (1 - (d * 0.15).clamp(-0.025, 0.025));
      if ((want - speed).abs() > 0.0008) {
        speed = want;
        _mpv('speed', _fx.mpvSpeedAt(speed).toStringAsFixed(6));
      }
      if (x >= 1) {
        _mixProgress = 0;
        t.cancel();
        _mix = null;
        _handedOver = false;
        oldPos.cancel();
        newPos.cancel();
        tail.stop();
        lastMixBeatError = worst;
        debugPrint('mix done: beats within ${worst.round()} ms');
        _setTempo(plan.speed).then((_) => _easeTempo());
        _beatPlan = null;
      }
    });
  }
}
