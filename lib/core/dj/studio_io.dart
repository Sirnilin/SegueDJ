import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:media_kit/media_kit.dart';

import 'studio_engine.dart';
import '../local/local_library.dart' show audioExtensions;

bool isStudioTrack(String path) =>
    audioExtensions.contains(path.split('.').last.toLowerCase()) &&
    !RegExp(
      r'\.(vocals|instrumental)\.wav$',
      caseSensitive: false,
    ).hasMatch(path);

Future<List<String>> studioFolder(String dir, {String? first}) async {
  final files = await Directory(dir)
      .list(recursive: true, followLinks: false)
      .where((e) => e is File && isStudioTrack(e.path))
      .map((e) => e.path)
      .toList();
  files.sort();
  if (first != null && files.remove(first)) files.insert(0, first);
  return files;
}

// Same silent libmpv PCM output as Segue's PcmDecoder. Keep both channels
// and offload the full-rate processing to a worker.
Future<void> decodeStereo(String source, String target) async {
  final p = Player(
    configuration: const PlayerConfiguration(
      title: 'Segue DJ · Decode',
      logLevel: MPVLogLevel.error,
    ),
  );
  try {
    final native = p.platform;
    if (native is! NativePlayer) throw UnsupportedError('Нужен декодер libmpv');
    for (final (key, value) in [
      ('vid', 'no'),
      ('ao', 'pcm'),
      ('ao-pcm-file', target),
      ('ao-pcm-waveheader', 'no'),
      ('audio-format', 's16'),
      ('audio-channels', 'stereo'),
      ('audio-samplerate', '$hz'),
      ('untimed', 'yes'),
      ('volume', '100'),
      ('af', ''),
      ('cache', 'no'),
      ('keep-open', 'no'),
      ('audio-display', 'no'),
    ]) {
      await native.setProperty(key, value);
    }
    final finish = Completer<void>();
    final done = p.stream.completed.listen((v) {
      if (v && !finish.isCompleted) finish.complete();
    });
    final error = p.stream.error.listen((e) {
      if (!finish.isCompleted) {
        finish.completeError(FormatException('${fileTitle(source)} · $e'));
      }
    });
    try {
      await Future.wait([
        p.open(Media(File(source).uri.toString())),
        finish.future.timeout(const Duration(seconds: 100)),
      ], eagerError: true);
    } finally {
      await done.cancel();
      await error.cancel();
      await p.stop();
    }
  } finally {
    await p.dispose();
  }
  if (!File(target).existsSync() || File(target).lengthSync() < 4) {
    throw FormatException('Не удалось декодировать ${fileTitle(source)}');
  }
}

// Isolate entry points must not capture the progress callback's Flutter state,
// the receive port, or the native handle of a playing deck.
Future<Tune> _scan(String path, String data, String? vocal, String? bed) =>
    Isolate.run(() => analyzeLocal(path, data, vocal: vocal, bed: bed));

Future<Session> _render(
  List<Tune> tunes,
  Choice choice,
  String output,
  SendPort channel,
) => Isolate.run(() {
  final stop = File('$output.stop');
  return renderSession(
    tunes,
    choice,
    output,
    progress: (i) {
      if (stop.existsSync()) throw const FormatException('Сборка остановлена');
      channel.send(i);
    },
  );
});

class StudioJob {
  static final _base = Directory(
    '${Directory.systemTemp.path}${Platform.pathSeparator}SegueDJ-studio-v1',
  );
  bool _cancelled = false;
  File? _stop;
  bool get cancelled => _cancelled;
  set cancelled(bool value) {
    _cancelled = value;
    if (value) {
      try {
        _stop?.createSync();
      } on FileSystemException catch (_) {}
    }
  }

  final _files = <File>[];
  int _serial = 0;
  late final Directory _dir;
  void check() {
    if (cancelled) throw const FormatException('Сборка остановлена');
  }

  // Only private scratch files created for a single render.
  Future<void> clean({String? except}) async {
    for (final f in _files) {
      if (f.path == except) continue;
      try {
        if (await f.exists()) await f.delete();
      } on FileSystemException catch (_) {}
    }
    try {
      await _dir.delete();
    } on FileSystemException catch (_) {}
  }

  static Future<void> removeMix(String? path) async {
    if (path == null) return;
    final f = File(path);
    if (f.parent.parent.path != _base.path ||
        f.uri.pathSegments.last != 'play.wav') {
      return;
    }
    try {
      if (await f.exists()) await f.delete();
      await f.parent.delete();
    } on FileSystemException catch (_) {}
  }

  static Future<void> cleanOld() async {
    if (!await _base.exists()) return;
    final limit = DateTime.now().subtract(const Duration(hours: 12));
    await for (final d in _base.list(followLinks: false)) {
      if (d is! Directory ||
          !d.path.split(Platform.pathSeparator).last.startsWith('mix-')) {
        continue;
      }
      if (!(await d.stat()).modified.isBefore(limit)) continue;
      try {
        await for (final f in d.list(followLinks: false)) {
          if (f is File &&
              RegExp(r'^(play\.wav(\.stop)?|[0-9]+\.pcm)$')
                  .hasMatch(f.uri.pathSegments.last)) {
            await f.delete();
          }
        }
        await d.delete();
      } on FileSystemException catch (_) {}
    }
  }

  Future<String> _decode(String path) async {
    check();
    final file = File('${_dir.path}${Platform.pathSeparator}${_serial++}.pcm');
    _files.add(file);
    await decodeStereo(path, file.path);
    check();
    return file.path;
  }

  Future<Session> run(
    List<String> paths,
    Choice choice,
    void Function(String, double) status,
  ) async {
    await _base.create(recursive: true);
    _dir = await _base.createTemp('mix-');
    final out = File('${_dir.path}${Platform.pathSeparator}play.wav');
    _files.add(out);
    final tunes = <Tune>[];
    final separate =
        choice.prefer == Move.mash ||
        (choice.prefer == null && choice.style == Style.mash);
    final cache = separate ? null : Platform.environment['SEGUE_DJ_CACHE'];
    String? keep;
    try {
      for (final path in paths) {
        status(
          'Анализ · ${tunes.length + 1} / ${paths.length}    ${fileTitle(path)}',
          tunes.length / paths.length * .72,
        );
        check();
        final ready = cache == null
            ? null
            : Tune.fromCache(path, cache, tunes.length);
        if (ready != null) {
          tunes.add(ready);
          if (tunes.length % 12 == 0) await Future<void>.delayed(Duration.zero);
          continue;
        }
        final data = await _decode(path);
        Future<String?> stem(String suffix) async {
          final base = path.substring(0, path.lastIndexOf('.'));
          final sidecar = '$base.$suffix.wav';
          if (!File(sidecar).existsSync()) return null;
          final raw = await _decode(sidecar);
          return File(raw).lengthSync() >= File(data).lengthSync() ? raw : null;
        }

        final vocal = separate ? await stem('vocals') : null;
        final bed = separate ? await stem('instrumental') : null;
        tunes.add(await _scan(path, data, vocal, bed));
        check();
      }
      final progress = ReceivePort();
      final channel = progress.sendPort;
      final output = out.path;
      _files.add(_stop = File('$output.stop'));
      final total = tunes.length - 1;
      status('Сведение · 1 / $total', .72);
      progress.listen((i) {
        if (!cancelled) {
          status(
            'Сведение · ${(i as int) + 1} / $total',
            .72 + .27 * i / total,
          );
        }
      });
      try {
        final result = await _render(tunes, choice, output, channel);
        check();
        keep = output;
        return result;
      } finally {
        _stop = null;
        progress.close();
      }
    } finally {
      await clean(except: keep);
    }
  }
}
