import 'dart:math' as math;

/// The volume arithmetic of playback, free of any player: what loudness
/// correction and track-edge fades come to. The player multiplies these
/// with the user's volume and the sleep timer's fade.
abstract final class Gain {
  /// Where tracks are brought to, in YouTube's loudness terms: most of
  /// today's music sits 5–9 dB above YouTube's (quiet) reference, so
  /// levelling to the reference itself made nearly everything quieter.
  /// Around this level typical songs stay as they are, the loudest come
  /// down a little and quiet ones (old records, acoustic) come up.
  static const targetDb = 6.0;

  /// mpv's `volume` property (0–100) for the user's [volume] (0–1) times
  /// [gain], an amplitude factor. mpv turns its volume into gain cubically
  /// ((v/100)³): right for the slider, which goes through as is, but fades,
  /// crossfades and levelling are amplitudes, so they go in as cube roots.
  /// Passed in straight, a crossfade's sin/cos became sin³/cos³: the new
  /// song stayed inaudible for half the fade, then shot up, with a hole in
  /// the middle; levelling by −6 dB came out as −18 dB.
  static double mpvVolume(double volume, double gain) =>
      volume * 100 * math.pow(math.max(0.0, gain), 1 / 3).toDouble();

  /// The correction for a track [loudnessDb] loud (1 = as is). Up by at
  /// most 3 dB: more would distort without a limiter.
  static double level(double? loudnessDb) {
    if (loudnessDb == null) return 1;
    return math
        .pow(10, (targetDb - loudnessDb).clamp(-9.0, 3.0) / 20)
        .toDouble();
  }

  /// Fade in at the start and out over the last [fadeSeconds] of a track
  /// ("плавные переходы") at [position]. [start] is where it really begins
  /// (a trim), [total] where it ends. Short tracks (20 s or less) don't fade.
  static double edge({
    required Duration position,
    required double fadeSeconds,
    required Duration? total,
    Duration start = Duration.zero,
  }) {
    if (fadeSeconds <= 0 ||
        total == null ||
        total <= const Duration(seconds: 20)) {
      return 1;
    }
    var gain = 1.0;
    final fadeIn = fadeSeconds < 1.5 ? fadeSeconds : 1.5;
    final p = (position - start).inMilliseconds / 1000;
    final left = (total - position).inMilliseconds / 1000;
    if (p < fadeIn) gain = (p / fadeIn).clamp(0.05, 1.0);
    if (left < fadeSeconds) gain = (left / fadeSeconds).clamp(0.0, 1.0);
    return gain;
  }
}
