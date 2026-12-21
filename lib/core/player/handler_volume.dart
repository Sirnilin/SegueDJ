part of 'player_handler.dart';

/// Volume: the user's, loudness levelling, fades at track edges.
extension HandlerVolume on SegueAudioHandler {
  Future<void> _applyVolume() => _player.setVolume(
    Gain.mpvVolume(volume.value, _edgeGain * _sleep.gain * _normGain),
  );

  /// The second player (the outgoing song in a mix) at [gain].
  Future<void> _tailVolume(Player tail, double gain) => tail.setVolume(
    Gain.mpvVolume(volume.value, _sleep.gain * _tailNormGain * gain),
  );

  double _gainFor(Track track, double? loudnessDb) {
    final db = loudnessDb ?? storedLoudness?.call(track);
    if (loudnessDb != null) saveLoudness?.call(track, loudnessDb);
    return normalize ? Gain.level(db) : 1;
  }

  /// Measures songs whose source doesn't say how loud they are (SoundCloud,
  /// Audius, files), the next one ahead of time. The one already playing
  /// eases to its level once known.
  void _measureLoudness(Track track, Duration? length) {
    final svc = beats;
    if (svc == null || !normalize) return;
    Future<void> one(Track t, Duration? len, bool now) async {
      if (t.source == SourceKind.youtube || t.source == SourceKind.match) {
        return;
      }
      if (storedLoudness?.call(t) != null) return;
      final db = await svc.loudness(t, len);
      if (db == null) return;
      saveLoudness?.call(t, db);
      if (!now || current?.key != t.key || _mix != null || _handedOver) {
        return;
      }
      final from = _normGain, to = _gainFor(t, db);
      for (var k = 1; k <= 15; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (current?.key != t.key || _mix != null) return;
        _normGain = from + (to - from) * k / 15;
        await _applyVolume();
      }
    }

    unawaited(() async {
      await one(track, length, true);
      final i = _index + 1;
      if (i < _tracks.length) {
        final next = _tracks[i];
        await one(next, next.duration, false);
      }
    }());
  }

  /// Switches normalisation on or off for what plays now too.
  Future<void> setNormalize(bool on) async {
    if (on == normalize) return;
    normalize = on;
    final t = current;
    _normGain = t == null ? 1 : _gainFor(t, null);
    await _applyVolume();
  }

  /// Called on every position update: shapes the volume at track edges.
  void _fadeAt(Duration pos) {
    // During a mix (or when one will follow) the mix shapes the volume.
    if (_mix != null || (fadeSeconds >= 1 && _index < _tracks.length - 1)) {
      return;
    }
    final gain = Gain.edge(
      position: pos,
      fadeSeconds: fadeSeconds,
      total: _trimEnd ?? mediaItem.value?.duration,
      start: _trimStart ?? Duration.zero,
    );
    if ((gain - _edgeGain).abs() > 0.01 || (gain == 1 && _edgeGain != 1)) {
      _edgeGain = gain;
      _applyVolume();
    }
  }
}
