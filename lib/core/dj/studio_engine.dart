import 'dart:convert';
import 'dart:io';
import 'dart:math' as m;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:segue_beats/beat_grid.dart';

part 'studio_dsp.dart';

const hz = 44100;
const _monoHz = hz ~/ 4;
int frames(num seconds) => (seconds * hz).round();
double unit(num v) => v.clamp(0, 1).toDouble();

enum Style {
  radio('Радио', 'Плавное сведение и мягкие фильтры'),
  club('Клуб', 'Смена баса и фильтры в ритм'),
  festival('Фестиваль', 'Дропы, петли и резкие склейки'),
  mash('Мэшап', 'Слои голоса и инструментала');

  const Style(this.label, this.hint);
  final String label, hint;
}

enum Move {
  blend('Плавный переход'),
  bass('Смена баса'),
  filter('Фильтр'),
  echo('Эхо'),
  space('Реверберация'),
  loop('Петля'),
  cut('Срез в такт'),
  drop('Смена дропа'),
  mash('Мэшап'),
  stereo('Стереомикс');

  const Move(this.title);
  final String title;
}

class Choice {
  const Choice({
    required this.style,
    required this.amount,
    required this.seconds,
    required this.sort,
    required this.preview,
    this.prefer,
    this.votes = const {},
  });
  final Style style;
  final double amount;
  final int seconds;
  final bool sort, preview;
  final Move? prefer;
  final Map<String, int> votes;
}

String pairKey(String first, String second) =>
    sha256.convert(utf8.encode(jsonEncode([first, second]))).toString();

class Tune {
  Tune(
    this.path,
    this.raw,
    this.framesCount,
    this.head,
    this.tail,
    this.key,
    this.energy,
    this.gain,
    this.levels,
    this.first,
    this.last, {
    this.vocal,
    this.bed,
  });
  final String path, raw;
  final int framesCount;
  final BeatGrid? head, tail;
  final int? key;
  final double energy, gain;
  // Mean squared amplitudes, every 100 ms.
  final Float64List levels;
  final double first, last;
  final String? vocal, bed;

  // The optional batch analyzer can prepare a set while the player is open.
  // Reuse only complete stereo files for the exact same source revision.
  static Tune? fromCache(String path, String dir, int index) {
    try {
      final raw = '$dir/$index.pcm';
      final info = File('$dir/$index.json');
      if (!info.existsSync()) return null;
      final j = jsonDecode(info.readAsStringSync()) as Map;
      final count = j['frames'] as int;
      if (j['path'] != path ||
          j['mtime'] != File(path).statSync().modified.millisecondsSinceEpoch ||
          count < frames(8) ||
          count > frames(3600) ||
          File(raw).lengthSync() != 4 * count) {
        return null;
      }
      final data = base64Decode(j['levels'] as String);
      if (data.length != 8 * ((count + 4409) ~/ 4410)) return null;
      final levels = Float64List.sublistView(data);
      return Tune(
        path,
        raw,
        count,
        BeatGrid.fromJson(j['head']),
        BeatGrid.fromJson(j['tail']),
        j['key'] as int?,
        j['energy'] as double,
        j['gain'] as double,
        levels,
        (j['first'] as num).toDouble(),
        (j['last'] as num).toDouble(),
      );
    } on Object {
      return null;
    }
  }

  double get seconds => framesCount / hz;
  String get title => fileTitle(path);
  String get tone => key == null ? '—' : keyLabel(key!);
  String get tempo => head?.reliable == true
      ? '${head!.bpm.toStringAsFixed(1)} BPM'
      : 'Свободный темп';
}

String fileTitle(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  return name.lastIndexOf('.') > 0
      ? name.substring(0, name.lastIndexOf('.'))
      : name;
}

String keyLabel(int k) =>
    const ['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'][k %
        12] +
    (k >= 12 ? 'm' : '');
int _major(int k) => k >= 12 ? (k + 3) % 12 : k;
double harmonicDistance(int? x, int? y) {
  if (x == null || y == null) return 0.4;
  final d = ((_major(x) - _major(y)) * 7) % 12;
  return m.min(d, 12 - d) / 6;
}

// Log-compressed Goertzel chroma over five octaves and 26 windows.
int? toneOf(Int16List pcm) {
  const n = 4096;
  if (pcm.length < n) return null;
  final chroma = Float64List(12), window = Float64List(n);
  final win = List.generate(
    n,
    (i) => 0.5 - 0.5 * m.cos(2 * m.pi * i / (n - 1)),
  );
  final c = List.generate(
    60,
    (i) => 2 * m.cos(2 * m.pi * 440 * m.pow(2, (i - 33) / 12) / _monoHz),
  );
  for (var f = 0; f < 26; f++) {
    final at = ((pcm.length - n) * (f + .5) / 26).floor();
    for (var j = 0; j < n; j++) {
      window[j] = pcm[at + j] * win[j] / 32768;
    }
    for (var k = 0; k < c.length; k++) {
      var a = 0.0, b = 0.0;
      final coeff = c[k];
      for (var i = 0; i < n; i++) {
        final v = window[i] + a * coeff - b;
        b = a;
        a = v;
      }
      chroma[k % 12] += m.log(1 + m.max(0.0, a * a + b * b - a * b * coeff));
    }
  }
  final avg = chroma.reduce((a, b) => a + b) / 12;
  final sd = m.sqrt(
    chroma.fold<double>(0, (s, v) => s + (v - avg) * (v - avg)),
  );
  if (avg < .001 || sd < avg * .10) return null;
  const profiles = [
    [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88],
    [6.33, 2.68, 3.52, 5.38, 2.6, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17],
  ];
  var best = 0.0, runner = 0.0;
  int? key;
  for (var k = 0; k < 24; k++) {
    final p = profiles[k ~/ 12];
    final mu = p.reduce((a, b) => a + b) / 12;
    var score = 0.0, scale = 0.0;
    for (var i = 0; i < 12; i++) {
      final w = p[i] - mu;
      score += w * (chroma[(i + k) % 12] - avg);
      scale += w * w;
    }
    score /= sd * m.sqrt(scale);
    if (score > best) {
      runner = best;
      best = score;
      key = k;
    } else if (score > runner) {
      runner = score;
    }
  }
  return best > .38 && best - runner > .012 ? key : null;
}

// Keep uncompressed stereo on disk and analyze one mono track at a time.
Tune analyzeLocal(String path, String raw, {String? vocal, String? bed}) {
  final file = File(raw);
  final count = file.lengthSync() ~/ 4;
  if (count < frames(8)) {
    throw FormatException('Трек короче 8 секунд: ${fileTitle(path)}');
  }
  if (count > frames(3600)) {
    throw const FormatException('Для анализа выбери треки до 60 минут');
  }
  final levels = Float64List((count + 4409) ~/ 4410);
  final mono = Int16List(count ~/ 4);
  final f = file.openSync();
  var sum = 0.0;
  try {
    for (var base = 0; base < count; base += hz * 4) {
      final data = Int16List.sublistView(
        f.readSync(4 * m.min(hz * 4, count - base)),
      );
      for (var i = 0; i + 7 < data.length; i += 8) {
        final j = base + (i >> 1);
        var mix = 0.0, level = 0.0;
        for (var q = i; q < i + 8; q++) {
          final v = data[q].toDouble();
          mix += v;
          level += v * v;
        }
        mono[j >> 2] = (mix / 8).round();
        level /= 8 * 32768.0 * 32768;
        levels[j ~/ 4410] += level / 1102.5;
        sum += level;
      }
    }
  } finally {
    f.closeSync();
  }
  final db = 10 * m.log(sum / mono.length + 1e-12) / m.ln10;
  if (db < -75) throw FormatException('Не слышно звука в ${fileTitle(path)}');
  final gate = m.max(.0000001, levels.reduce(m.max) * .001);
  final first = m.max(0, levels.indexWhere((v) => v >= gate) - 1) / 10;
  final last = m.min(
    count / hz,
    (levels.lastIndexWhere((v) => v >= gate) + 2) / 10,
  );
  if (last - first < 6) {
    throw FormatException('Слишком мало звука в ${fileTitle(path)}');
  }
  final a = (first * _monoHz).floor(),
      b = m.min(mono.length, (last * _monoHz).ceil());
  final size = m.min(38 * _monoHz, b - a);
  BeatGrid? grid(int at) => analyzeBeats(
    Int16List.sublistView(mono, at, at + size),
    _monoHz,
    offset: at / _monoHz,
  );
  final head = grid(a);
  final tail = a == b - size ? head : grid(b - size);
  return Tune(
    path,
    raw,
    count,
    head,
    tail,
    toneOf(mono),
    db,
    m.pow(10, (-16 - db).clamp(-12.0, 5.0) / 20).toDouble(),
    levels,
    first,
    last,
    vocal: vocal,
    bed: bed,
  );
}

double? ratio(BeatGrid? out, BeatGrid? inc) {
  if (out == null || inc == null || !out.reliable || !inc.reliable) return null;
  var r = out.bpm / inc.bpm;
  if (r > 1.41) r /= 2;
  if (r < .71) r *= 2;
  return r;
}

List<Tune> orderTunes(List<Tune> songs, Choice c) {
  if (songs.length < 3 || !c.sort) return List.of(songs);
  final result = [songs.first], pool = songs.skip(1).toList();
  final min = songs.map((t) => t.energy).reduce(m.min),
      max = songs.map((t) => t.energy).reduce(m.max);
  while (pool.isNotEmpty) {
    final a = result.last;
    final x = result.length / (songs.length - 1);
    final aim = c.style == Style.radio
        ? .5
        : (x < .72 ? x / .72 : 1 - (x - .72) * 1.6);
    double cost(Tune b) {
      final r = ratio(a.tail, b.head);
      final tempo = r == null ? 3.5 : (r - 1).abs() * 30;
      final key =
          harmonicDistance(a.key, b.key) * (c.style == Style.mash ? 4 : 1.55);
      final energy =
          (b.energy - (min + (max - min) * aim)).abs() / m.max(4, max - min);
      final vote = c.votes.isEmpty ? 0 : c.votes[pairKey(a.path, b.path)] ?? 0;
      final feedback = vote < 0
          ? 5.0
          : vote > 0
          ? -1.85
          : 0.0;
      return tempo + key + energy * (.7 + c.amount) + feedback;
    }

    final costs = {for (final b in pool) b: cost(b)};
    final next = pool.reduce((a, b) => costs[a]! <= costs[b]! ? a : b);
    pool.remove(next);
    result.add(next);
  }
  return result;
}

class Link {
  const Link(
    this.effect,
    this.atA,
    this.atB,
    this.length,
    this.rate,
    this.beat,
    this.locked,
    this.reason,
  );
  final Move effect;
  // Times in seconds, rate is B's source seconds per output second.
  final double atA, atB, length, rate, beat;
  final bool locked;
  final String reason;
}

// Find a pronounced level lift near a bar line. Avoid weak and silent cues.
double? _lift(Tune t, BeatGrid grid, double lo, double hi) {
  final bar = 4 * grid.period;
  double? found;
  var best = 1.75;
  for (var p = grid.barAtOrAfter(lo); p <= hi; p += bar) {
    final k = (p * 10).round(), w = m.min(18, (bar * 8).round());
    if (k < w || k + w >= t.levels.length) continue;
    var pre = 0.0, post = 0.0;
    for (var i = 0; i < w; i++) {
      pre += t.levels[k - 1 - i];
      post += t.levels[k + i];
    }
    final score = post / (pre + 1e-7);
    if (pre > 1e-5 &&
        post / w > m.pow(10, (t.energy - 2) / 10) &&
        score > best) {
      best = score;
      found = p;
    }
  }
  return found;
}

Link planLink(Tune a, Tune b, Choice c, int index, {double consumed = 0}) {
  final x = a.tail, y = b.head;
  final r = ratio(x, y);
  final limit = c.style == Style.radio ? .035 : .065;
  final room = m.min(
    (a.last - m.max(a.first, consumed)) * .66,
    (b.last - b.first) * .33,
  );
  final seconds = m.min(c.seconds.toDouble(), room);
  if (seconds < .25) throw StateError('Не хватает места для перехода');
  Link fallback(String note) {
    final d = m.min(seconds, 5.0);
    final fx = c.amount < .1 || c.style == Style.radio
        ? Move.blend
        : (c.prefer == Move.space ||
                  c.prefer == Move.filter ||
                  c.prefer == Move.echo
              ? c.prefer!
              : Move.echo);
    return Link(fx, a.last - d, b.first, d, 1, .48, false, note);
  }

  if (x == null || y == null || r == null) return fallback('Ритм не определён');
  if ((r - 1).abs() > limit) return fallback('Большая разница темпа');
  final beat = x.period, bar = 4 * beat;
  if (seconds < bar) return fallback('Короткий фрагмент');
  final bars = m.max(1, (seconds / bar).floor());
  final len = bars * bar;
  // The millisecond tolerance keeps a nearly perfect final bar. Bound
  // it to physical EOF so it cannot ask the decoder for missing frames.
  var out = m.min(a.last - len, x.barAtOrAfter(a.last - len - bar + .001));
  var inc = y.barAtOrAfter(b.first);
  final earliest = m.max(consumed, a.first) + .25;
  if (out < earliest || inc + len * r > b.last - 1) {
    return fallback('Короткая концовка');
  }
  final gap = harmonicDistance(a.key, b.key);
  final rise = y.energy - x.energy;
  final drift = (r - 1).abs();
  // Rotate equally suitable effects to keep compatible transitions varied.
  final styles = switch (c.style) {
    Style.radio when gap > .6 || drift > .025 => [Move.space, Move.filter],
    Style.radio => [Move.blend, Move.filter, Move.blend, Move.space],
    Style.club when gap > .69 => [Move.echo, Move.filter],
    Style.club when rise < -4 => [Move.space, Move.filter, Move.echo],
    Style.club when rise > 3 && c.amount > .65 => [
      Move.bass,
      Move.loop,
      Move.filter,
    ],
    Style.club => [Move.bass, Move.filter, Move.echo, Move.loop, Move.space],
    Style.festival when c.amount < .35 => [Move.filter, Move.bass],
    Style.festival when rise < -5 => [Move.echo, Move.space, Move.loop],
    Style.festival => [Move.drop, Move.loop, Move.cut, Move.bass, Move.echo],
    Style.mash => [Move.mash],
  };
  var fx = c.prefer ?? styles[index % styles.length];
  if (c.amount < .02) fx = Move.blend;
  var note = 'В такт · $bars × 4';
  if (fx == Move.drop) {
    final half = len / 2;
    final jump = _lift(
      b,
      y,
      m.max(b.first + half * r + .1, y.from + half * r),
      m.min(y.to - 2, b.last * .42),
    );
    final rise = _lift(
      a,
      x,
      m.max(m.max(x.from, earliest) + half, a.last * .60),
      a.last - half - .1,
    );
    if (rise != null && jump != null && jump + half * r < b.last * .65) {
      out = rise - half;
      inc = jump - half * r;
      note = 'Стыковка двух подъёмов энергии';
    } else {
      fx = Move.cut;
      note = 'Дроп не найден · срез в такт';
    }
  }
  if (fx == Move.mash) {
    if (a.vocal == null || b.bed == null) {
      fx = Move.stereo;
      note = 'Центр и боковые каналы · без стемов';
    } else {
      note = 'Вокал A + инструментал B';
    }
  }
  return Link(fx, out, inc, len, r, beat, true, note);
}
