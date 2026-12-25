import 'dart:io';
import 'dart:isolate' show ReceivePort;
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:segue/core/dj/studio_engine.dart';
import 'package:segue/core/dj/studio_io.dart';
import 'package:segue_beats/beat_grid.dart';
import 'package:media_kit/media_kit.dart'
    show MediaKit, Player, NativePlayer, Media;

// Deterministic measurement signals: channel impulses and gated noise.
Int16List noise(int n, int interval) {
  final data = Int16List(n * 2);
  final rng = math.Random(interval);
  for (var i = 0; i < n; i++) {
    final pulse = i % interval;
    final amp = pulse < 950 ? (i ~/ interval % 4 == 0 ? 23000 : 14900) : 350;
    data[2 * i] = rng.nextInt(amp) - amp ~/ 2;
    data[2 * i + 1] = data[2 * i] ~/ 2;
  }
  return data;
}

Choice choice([Move? prefer]) => Choice(
  style: Style.club,
  amount: .85,
  seconds: 6,
  sort: true,
  preview: false,
  prefer: prefer,
);
void main() {
  late Directory dir;
  late String raw;
  setUpAll(() {
    dir = Directory.systemTemp.createTempSync('segue-check-');
    raw = '${dir.path}/test.pcm';
    File(raw).writeAsBytesSync(noise(frames(24), 22050).buffer.asUint8List());
  });
  tearDownAll(() {
    for (final f in dir.listSync()) {
      if (f is File) f.deleteSync();
    }
    dir.deleteSync();
  });
  Tune make(
    double bpm, {
    bool weak = false,
    int key = 0,
    String? name,
    double phase = 0,
  }) {
    final g = BeatGrid(
      bpm: bpm,
      firstBeat: phase,
      downbeat: 0,
      confidence: weak ? .2 : .98,
      energy: -16,
      from: 0,
      to: 24,
    );
    return Tune(
      name ?? '$bpm.wav',
      raw,
      frames(24),
      g,
      g,
      key,
      -16,
      1,
      Float64List.fromList(List.filled(240, .003)),
      0,
      24,
      vocal: raw,
      bed: raw,
    );
  }

  test('Measures 120 bpm, trims silence and rejects empty audio', () {
    final t = analyzeLocal('test.wav', raw);
    expect(t.head!.bpm, closeTo(120, 1.2));
    expect(t.tail!.reliable, isTrue);
    final empty = '${dir.path}/silence.pcm';
    File(empty).writeAsBytesSync(Uint8List(4 * frames(10)));
    expect(() => analyzeLocal('empty', empty), throwsFormatException);
  });
  test('RF64 preserves a 30-hour timeline and exact RIFF boundary', () {
    const limit = (0xffffffff - 36) ~/ 4;
    expect(wavHeader(limit).length, 44);
    expect(wavHeader(limit + 1).length, 80);
    final count = frames(30 * 3600);
    final header = wavHeader(count);
    final bytes = ByteData.sublistView(header);
    expect(String.fromCharCodes(header.take(4)), 'RF64');
    expect(String.fromCharCodes(header.sublist(12, 16)), 'ds64');
    expect(bytes.getUint64(20, Endian.little), count * 4 + 72);
    expect(bytes.getUint64(28, Endian.little), count * 4);
    expect(bytes.getUint64(36, Endian.little), count);
    expect(bytes.getUint32(76, Endian.little), 0xffffffff);
  });
  test(
    'Recursive folder keeps 632 unique files and skips separate stems',
    () async {
      final root = Directory('${dir.path}/collection')..createSync();
      try {
        for (var i = 0; i < 632; i++) {
          File('${root.path}/album${i % 24}/$i.FLAC')
              .createSync(recursive: true);
        }
        File('${root.path}/other.vocals.wav').createSync();
        File('${root.path}/other.instrumental.wav').createSync();
        File('${root.path}/notes.txt').createSync();
        final items = await studioFolder(root.path);
        expect(items.length, 632);
        expect(items.toSet().length, 632);
        final ordered = await studioFolder(root.path, first: items.last);
        expect(ordered.first, items.last);
        expect(ordered.skip(1), items.take(631));
        final tracks = [for (final path in ordered) make(120, name: path)];
        final queue = orderTunes(tracks, choice());
        expect(queue.length, 632);
        expect(queue.map((e) => e.path).toSet().length, 632);
      } finally {
        for (final file in root.listSync(recursive: true).whereType<File>()) {
          file.deleteSync();
        }
        for (final d in root.listSync().whereType<Directory>()) {
          d.deleteSync();
        }
        root.deleteSync();
      }
    },
  );
  test('Both key and tempo influence ordering, first track stays', () {
    final a = make(120), b = make(121, key: 6), c = make(121), d = make(166);
    expect(orderTunes([a, d, b, c], choice()), [a, c, b, d]);
    expect(harmonicDistance(0, 21), 0);
    expect(ratio(make(170).tail, make(85).head), 1);
  });
  test('Rejects an insecure beat and excess tempo gap', () {
    expect(
      planLink(make(120), make(119, weak: true), choice(), 0).locked,
      isFalse,
    );
    expect(planLink(make(120), make(142), choice(), 0).locked, isFalse);
    expect(
      planLink(make(120), make(122), choice(), 0).rate,
      closeTo(120 / 122, .001),
    );
  });
  test('Drop change only with two pronounced lifts', () {
    final a = make(120), b = make(120);
    expect(planLink(a, b, choice(Move.drop), 0).effect, Move.cut);
    a.levels.fillRange(180, 240, .12);
    b.levels.fillRange(60, 240, .13);
    final p = planLink(a, b, choice(Move.drop), 0);
    expect(p.effect, Move.drop);
    expect(p.atA + p.length / 2, 18);
    expect(p.atB + p.length / 2, 6);
  });
  test('A bar just beyond EOF cannot overrun the outgoing track', () {
    final a = make(120, phase: 18 / hz), b = make(120);
    final link = planLink(a, b, choice(), 0);
    expect(link.locked, isTrue);
    expect(frames(link.atA) + frames(link.length), a.framesCount);
    expect(mixPair(a, b, link, .72).length, frames(link.length) * 2);
  });
  test('WSOLA preserves pitch and stereo at either boundary', () {
    final source = Int16List(frames(2) * 2);
    for (var i = 0; i < source.length; i += 2) {
      source[i] = (15000 * math.sin(2 * math.pi * 220 * i / hz)).round();
      source[i + 1] = -source[i];
    }
    for (final ratio in [.95, 1.05]) {
      final result = stretch(source, frames(2 * ratio));
      expect(result.last, source.last);
      var positive = 0;
      for (var i = 2; i < result.length; i += 2) {
        if (result[i] > 0 && result[i - 2] <= 0) positive++;
        if (result[i] != -result[i + 1]) fail('phase error');
      }
      expect(positive / (2 * ratio), closeTo(440, 3));
    }
  });
  test(
    'Every effect produces distinct stereo audio, including actual stems',
    () {
      final a = make(120), b = make(122);
      final checks = <int>{};
      for (final fx in Move.values) {
        final p = Link(fx, 1, 2, 4, 120 / 122, .5, true, '');
        final v = mixPair(a, b, p, .85);
        expect(v.length, frames(4) * 2);
        expect(v.every((x) => x.abs() < 32768), true);
        checks.add(v.fold<int>(0, (a, b) => a + b.abs()));
      }
      expect(checks.length, Move.values.length);
    },
  );
  test(
    'Play file has exact RIFF length, cue offsets and no edits to input',
    () {
      final src = File(raw).readAsBytesSync();
      final s = renderSession(
        [make(120), make(122), make(95)],
        choice(),
        '${dir.path}/set.wav',
      );
      final bytes = File(s.path).readAsBytesSync();
      expect(
        ByteData.sublistView(bytes).getUint32(40, Endian.little),
        bytes.length - 44,
      );
      expect(s.seconds, closeTo((bytes.length - 44) / 4 / hz, .00001));
      expect(s.cues[1].start, greaterThan(s.cues.first.end));
      expect(File(raw).lengthSync(), src.length);
      expect(s.peaks.reduce(math.max), inInclusiveRange(.02, 1));
    },
  );
  test('Rating applies only to the same ordered pair', () {
    final a = make(120), b = make(121), c = make(125);
    final opts = Choice(
      style: Style.club,
      amount: .7,
      seconds: 10,
      sort: true,
      preview: false,
      votes: {pairKey(a.path, b.path): -1},
    );
    expect(orderTunes([a, b, c], opts), [a, c, b]);
    expect(pairKey(b.path, a.path), isNot(pairKey(a.path, b.path)));
  });
  test(
    'Preview and full set agree on a typical pair and use actual cue times',
    () {
      final a = make(120), b = make(121);
      const opts = Choice(
        style: Style.club,
        amount: .72,
        seconds: 6,
        sort: true,
        preview: true,
      );
      final preview = renderSession([a, b], opts, '${dir.path}/short.wav');
      final transition = preview.cues.first;
      expect(transition.start, closeTo(5, .01));
      expect(transition.link.atA, planLink(a, b, choice(), 0).atA);
      expect(preview.seconds, closeTo(transition.link.length + 10, .01));
    },
  );
  final mpv = Platform.environment['SEGUE_TEST_MPV'];
  if (mpv != null) {
    TestWidgetsFlutterBinding.ensureInitialized();
    test(
      'Native libmpv decodes two files, renders and reopens the set',
      () async {
        MediaKit.ensureInitialized(libmpv: mpv);
        final rf = File('${dir.path}/large.wav');
        rf.writeAsBytesSync(wavHeader(frames(24), rf64: true));
        rf.writeAsBytesSync(File(raw).readAsBytesSync(), mode: FileMode.append);
        final rfPcm = '${dir.path}/rf.pcm';
        await decodeStereo(rf.path, rfPcm);
        expect(File(rfPcm).lengthSync(), File(raw).lengthSync());
        final wavs = <String>[];
        for (final i in [0, 1]) {
          final wav = File('${dir.path}/тест $i.wav');
          wav.writeAsBytesSync(wavHeader(frames(24)));
          wav.writeAsBytesSync(
            File(raw).readAsBytesSync(),
            mode: FileMode.append,
          );
          wavs.add(wav.path);
        }
        final enc = Platform.environment['DJ_TEST_FFMPEG'];
        if (enc != null) {
          for (final ext in ['mp3', 'flac', 'm4a']) {
            final file = '${dir.path}/кодек.$ext';
            final run = await Process.run(enc, [
              '-loglevel',
              'error',
              '-i',
              wavs.first,
              '-ar',
              '48000',
              file,
            ]);
            expect(run.exitCode, 0, reason: run.stderr.toString());
            final pcm = '${dir.path}/test-$ext.pcm';
            try {
              await decodeStereo(file, pcm);
            } catch (e) {
              fail('$ext: $e    ${dir.listSync().map((p) => p.path)}');
            }
            final decoded = analyzeLocal(file, pcm);
            expect(decoded.seconds, closeTo(24, .15), reason: ext);
            expect(decoded.head!.bpm, closeTo(120, 1.2), reason: ext);
          }
        }
        final receiver = ReceivePort();
        final session = await StudioJob()
            .run(wavs, choice(), (s, p) {
              receiver.sendPort.send(s);
              expect(p, inInclusiveRange(0, 1));
            })
            .whenComplete(receiver.close);
        try {
          expect(session.tracks.first.seconds, closeTo(24, .1));
          expect(session.cues.single.link.locked, isTrue);
          final copy = '${dir.path}/check.pcm';
          await decodeStereo(session.path, copy);
          expect(
            File(copy).lengthSync() / 4 / hz,
            closeTo(session.seconds, .1),
          );
          final deck = Player();
          try {
            await (deck.platform as NativePlayer).setProperty('ao', 'null');
            await deck.setVolume(0);
            await deck.open(
              Media(File(session.path).uri.toString()),
              play: false,
            );
            await deck.play();
            await deck.stream.position
                .firstWhere((v) => v.inMilliseconds > 90)
                .timeout(const Duration(seconds: 6));
            await deck.seek(const Duration(seconds: 6));
            await deck.stream.position
                .firstWhere((v) => v.inMilliseconds >= 6000)
                .timeout(const Duration(seconds: 6));
            await deck.pause();
          } finally {
            await deck.dispose();
          }
        } finally {
          await StudioJob.removeMix(session.path);
        }
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
