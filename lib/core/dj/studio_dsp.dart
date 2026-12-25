part of 'studio_engine.dart';

// All indices in this file are stereo frames unless explicitly indicated.
Int16List _read(String path, int at, int n) {
  final f = File(path).openSync();
  try {
    f.setPositionSync(4 * at);
    final bytes = f.readSync(4 * n);
    // At EOF the rounded cue and duration may add up to one extra frame.
    if (bytes.length == 4 * n - 4 && bytes.isNotEmpty) {
      return Int16List.sublistView(Uint8List(4 * n)..setAll(0, bytes));
    }
    if (bytes.length != 4 * n) {
      throw const FormatException('Не хватает данных для перехода');
    }
    return Int16List.sublistView(bytes);
  } finally {
    f.closeSync();
  }
}

// WSOLA. Both stereo channels share the offset. Search about the absolute
// target of each hop (no cumulative drift). The final overlap lands exactly
// on the source frame from which the dry player continues.
Int16List stretch(Int16List src, int count) {
  final available = src.length ~/ 2;
  if (count == available) return src;
  const hop = 1024, overlap = 576, radius = 330;
  if (m.min(available, count) < 2 * (hop + overlap)) {
    throw const FormatException('Короткое окно WSOLA');
  }
  final dest = Int16List(count * 2);
  dest.setRange(0, (hop + overlap) * 2, src);
  for (var p = hop; p < count; p += hop) {
    final end = p + hop + overlap >= count;
    final len = m.min(count - p, hop + overlap);
    final center = end
        ? available - len
        : ((available - len) * p / (count - len)).round();
    var start = center;
    if (!end) {
      var best = -10.0;
      void search(int left, int right, int step) {
        for (
          var s = m.max(0, left);
          s <= m.min(available - len, right);
          s += step
        ) {
          var sum = 0.0, power = 1.0;
          for (var i = 0; i < overlap; i += 6) {
            final d = 2 * (p + i), j = 2 * (s + i);
            // Correlate channels individually. Summing to mono erases
            // anti-phase stereo, including wide reverberation tails.
            final x = dest[d], y = src[j];
            final u = dest[d + 1], v = src[j + 1];
            sum += x * y + u * v;
            power += x * x + y * y + u * u + v * v;
          }
          final score = sum / power - .022 * (s - center).abs() / radius;
          if (score > best) {
            best = score;
            start = s;
          }
        }
      }

      search(center - radius, center + radius, 6);
      search(start - 5, start + 5, 1);
    }
    for (var i = 0; i < overlap; i++) {
      final w = i / overlap;
      for (var c = 0; c < 2; c++) {
        final j = 2 * (p + i) + c;
        dest[j] = (dest[j] * (1 - w) + src[2 * (start + i) + c] * w).round();
      }
    }
    dest.setRange((p + overlap) * 2, (p + len) * 2, src, (start + overlap) * 2);
    if (end) break;
  }
  return dest;
}

int _limit(double v) {
  // Compress only the top 12% of the range. Unity gain below the knee.
  final a = v.abs();
  if (a < 28800) return v.round();
  final d = a - 28800;
  final y = 28800 + 3960 * d / (3960 + d);
  return v < 0 ? -y.round() : y.round();
}

double _curve(double x) {
  final a = unit(x);
  return a * a * (3 - 2 * a);
}

class _Comb {
  _Comb(double seconds, this.feedback) : data = Float64List(frames(seconds));
  final Float64List data;
  final double feedback;
  int i = 0;
  double low = 0;
  double step(double x) {
    final v = data[i];
    low += .62 * (v - low);
    data[i] = x + feedback * low;
    if (++i == data.length) i = 0;
    return v;
  }
}

Int16List mixPair(Tune a, Tune b, Link plan, double strength) {
  final n = frames(plan.length), at = frames(plan.atA), bt = frames(plan.atB);
  final nb = frames(plan.length * plan.rate);
  final x = _read(a.raw, at, n), y = stretch(_read(b.raw, bt, nb), n);
  final fx = plan.effect;
  final voice = fx == Move.mash ? _read(a.vocal!, at, n) : null;
  final bed = fx == Move.mash ? stretch(_read(b.bed!, bt, nb), n) : null;
  final out = Int16List(n * 2);
  final lowA = Float64List(2), lowB = Float64List(2);
  final taps = List.generate(
    2,
    (c) => fx == Move.space
        ? <_Comb>[
            for (final t in [.0297, .0371, .0411, .0533])
              _Comb(t + c * .0017, .75),
          ]
        : [_Comb(plan.beat * (c == 0 ? .75 : 1), .43)],
  );
  final amt = unit(strength);
  final beat = frames(plan.beat);
  final split = plan.locked && fx != Move.drop
      ? ((n / 2 / beat).round() * beat).clamp(0, n)
      : n ~/ 2;
  final gate = m.min(n * .24, beat * (.5 - .47 * amt));
  for (var i = 0; i < n; i++) {
    final p = i / (n - 1);
    final wet = _curve(p / .18) * _curve((1 - p) / .18) * amt;
    final swap = _curve((i - split) / (.38 * beat) + .5);
    var mix = _curve(p);
    if (fx == Move.cut || fx == Move.drop) {
      mix = _curve((i - split) / gate + .5);
    } else if (fx == Move.loop) {
      mix = _curve((p - .38) / .62);
    } else if (fx == Move.echo || fx == Move.space) {
      mix = _curve((p - .05) / .72);
    }
    final ga = m.cos(mix * m.pi * .5), gb = m.sin(mix * m.pi * .5);
    final filter = fx == Move.filter;
    final cutoffA = filter ? 35 * m.pow(130, p * amt) : 175;
    final cutoffB = filter ? 19000 * m.pow(.011, (1 - p) * amt) : 175;
    final alphaA = 1 - m.exp(-2 * m.pi * cutoffA / hz);
    final alphaB = 1 - m.exp(-2 * m.pi * cutoffB / hz);
    for (var c = 0; c < 2; c++) {
      final j = 2 * i + c;
      var l = x[j] * a.gain, r = y[j] * b.gain;
      if (fx == Move.loop && i >= split) {
        final step = p > .83
            ? beat ~/ 4
            : p > .69
            ? beat ~/ 2
            : beat;
        final local = (i - split) % step;
        final anchor = split - beat;
        // Taper both sides of the wrap; no seek clicks.
        final envelope = _curve(local / 130) * _curve((step - 1 - local) / 130);
        l +=
            (x[2 * (anchor + local) + c] * a.gain * envelope - l) *
            amt *
            _curve((i - split) / 220);
      }
      lowA[c] += alphaA * (l - lowA[c]);
      lowB[c] += alphaB * (r - lowB[c]);
      if (fx == Move.bass || fx == Move.drop || fx == Move.loop) {
        l -= lowA[c] * swap * amt;
        r -= lowB[c] * (1 - swap) * amt;
      } else if (filter) {
        l -= lowA[c] * _curve(p * 3) * amt;
        r += (lowB[c] - r) * _curve((1 - p) * 3) * amt;
      }
      var sound = ga * l + gb * r;
      if (fx == Move.echo || fx == Move.space) {
        var tail = 0.0;
        for (final d in taps[c]) {
          tail += d.step(l * ga * _curve(p * 4));
        }
        sound += tail * wet * (fx == Move.space ? .19 : .51);
      }
      if (fx == Move.mash || fx == Move.stereo) {
        final center = (x[i * 2] + x[i * 2 + 1]) * .5 * a.gain;
        final mid = (y[i * 2] + y[i * 2 + 1]) * .5 * b.gain;
        final v = voice != null ? voice[j] * a.gain : center - .87 * lowA[c];
        final inst = bed != null ? bed[j] * b.gain : r - .65 * (mid - lowB[c]);
        sound += wet * (.91 * inst + .79 * v - sound);
      }
      out[j] = _limit(sound);
    }
  }
  return out;
}

// RF64 retains the same stereo PCM. ds64 stores the three lengths which
// no longer fit in RIFF's 32-bit fields for a multi-hour set.
Uint8List wavHeader(int count, {bool rf64 = false}) {
  final large = rf64 || count * 4 + 36 > 0xffffffff;
  final data = ByteData(large ? 80 : 44);
  void tag(int p, String label) =>
      data.buffer.asUint8List().setRange(p, p + 4, label.codeUnits);
  void d(int p, int v) => data.setUint32(p, v, Endian.little);
  void s(int p, int v) => data.setUint16(p, v, Endian.little);
  tag(0, large ? 'RF64' : 'RIFF');
  d(4, large ? 0xffffffff : count * 4 + 36);
  tag(8, 'WAVE');
  if (large) {
    tag(12, 'ds64');
    d(16, 28);
    data.setUint64(20, count * 4 + 72, Endian.little);
    data.setUint64(28, count * 4, Endian.little);
    data.setUint64(36, count, Endian.little);
    d(44, 0);
  }
  final start = large ? 48 : 12;
  tag(start, 'fmt ');
  d(start + 4, 16);
  s(start + 8, 1);
  s(start + 10, 2);
  d(start + 12, hz);
  d(start + 16, hz * 4);
  s(start + 20, 4);
  s(start + 22, 16);
  tag(start + 24, 'data');
  d(start + 28, large ? 0xffffffff : count * 4);
  return data.buffer.asUint8List();
}

class Cue {
  const Cue(this.source, this.target, this.link, this.start);
  final Tune source, target;
  final Link link;
  final double start;
  double get end => start + link.length;
}

class Session {
  Session(this.tracks, this.cues, this.path, this.seconds, this.peaks);
  final List<Tune> tracks;
  final List<Cue> cues;
  final String path;
  final double seconds;
  final List<double> peaks;
}

class _Sink {
  _Sink(this.file, this.peakFrames);
  final RandomAccessFile file;
  final int peakFrames;
  int size = 0;
  final peaks = <double>[];
  int _peak = 0;
  void audio(Int16List samples) {
    file.writeFromSync(Uint8List.sublistView(samples));
    for (var i = 0; i < samples.length; i += 2) {
      _peak = m.max(_peak, m.max(samples[i].abs(), samples[i + 1].abs()));
      if (++size % peakFrames == 0) {
        peaks.add(_peak / 32768);
        _peak = 0;
      }
    }
  }

  void dry(
    Tune t,
    int start,
    int stop, {
    bool fadeIn = false,
    bool fadeOut = false,
  }) {
    if (stop <= start) return;
    for (var at = start; at < stop; at += hz * 4) {
      final s = _read(t.raw, at, m.min(stop - at, hz * 4));
      for (var j = 0; j < s.length; j += 2) {
        final frame = at + (j >> 1);
        var gain = t.gain;
        if (fadeIn && frame - start < 5300) {
          gain *= _curve((frame - start) / 5300);
        }
        if (fadeOut && stop - frame < 7500) {
          gain *= _curve((stop - frame - 1) / 7500);
        }
        s[j] = _limit(s[j] * gain);
        s[j + 1] = _limit(s[j + 1] * gain);
      }
      audio(s);
    }
  }
}

Session renderSession(
  List<Tune> tunes,
  Choice c,
  String path, {
  void Function(int)? progress,
}) {
  final ordered = orderTunes(tunes, c);
  if (ordered.length < 2) throw ArgumentError('Добавь два трека');
  // Plan the complete timeline before opening the output. This selects the
  // right header even for previews, where song fragments may be repeated.
  final cues = <Cue>[];
  final spans = <({int start, int stop, int next, int end})>[];
  var cursor = frames(ordered.first.first);
  var total = 0;
  for (var i = 0; i < ordered.length - 1; i++) {
    final a = ordered[i], b = ordered[i + 1];
    final plan = planLink(a, b, c, i, consumed: cursor / hz);
    final stop = frames(plan.atA);
    if (c.preview) cursor = m.max(frames(a.first), stop - frames(5));
    total += m.max(0, stop - cursor);
    cues.add(Cue(a, b, plan, total / hz));
    final next = frames(plan.atB) + frames(plan.length * plan.rate);
    final end = c.preview
        ? m.min(frames(b.last), next + frames(5))
        : i == ordered.length - 2
        ? frames(b.last)
        : next;
    spans.add((start: cursor, stop: stop, next: next, end: end));
    total += frames(plan.length) + m.max(0, end - next);
    cursor = next;
  }
  final file = File(path)..createSync(exclusive: true);
  final writer = _Sink(
    file.openSync(mode: FileMode.write),
    m.max(2205, (total + 16383) ~/ 16384),
  );
  try {
    writer.file.writeFromSync(wavHeader(total));
    for (var i = 0; i < ordered.length - 1; i++) {
      final a = ordered[i], b = ordered[i + 1];
      progress?.call(i);
      final span = spans[i];
      writer.dry(a, span.start, span.stop, fadeIn: i == 0 || c.preview);
      writer.audio(mixPair(a, b, cues[i].link, c.amount));
      writer.dry(b, span.next, span.end, fadeOut: true);
    }
    if (writer.size != total) {
      throw StateError('Длина результата не совпала с расчётом');
    }
  } finally {
    writer.file.closeSync();
  }
  return Session(ordered, cues, path, writer.size / hz, writer.peaks);
}
