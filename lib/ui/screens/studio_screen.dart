import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart' show MediaKit, Player, Media;
import 'package:path_provider/path_provider.dart';

import '../../core/dj/studio_engine.dart';
import '../../core/dj/studio_io.dart';
import '../../core/local/local_library.dart' show audioExtensions;

part 'studio_view.dart';

const _ink = Color(0xFF101118),
    _panel = Color(0xFF1B1C26),
    _light = Color(0xFFF9F8FF),
    _muted = Color(0xFFA8A8BC),
    _lime = Color(0xFFC6F981),
    _violet = Color(0xFFBBA6FF),
    _line = Color(0xFF343540);
ThemeData studioTheme() => ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  fontFamily: 'StudioManrope',
  colorScheme: const ColorScheme.dark(
    primary: _lime,
    onPrimary: _ink,
    surface: _panel,
    onSurface: _light,
    secondary: _violet,
  ),
  scaffoldBackgroundColor: _ink,
  sliderTheme: const SliderThemeData(
    trackHeight: 4,
    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
  ),
  tooltipTheme: const TooltipThemeData(
    waitDuration: Duration(milliseconds: 350),
  ),
);

String _time(double value) {
  final n = value.floor().clamp(0, 10000000);
  final minutes = n < 3600
      ? '${n ~/ 60}'
      : '${n ~/ 3600}:${((n ~/ 60) % 60).toString().padLeft(2, '0')}';
  return '$minutes:${(n % 60).toString().padLeft(2, '0')}';
}

class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    this.initial = const [],
    this.openLibrary,
    this.festivalFolder,
    this.firstTrack,
  });
  final List<String> initial;
  final String? festivalFolder, firstTrack;
  final Future<void> Function()? openLibrary;
  @override
  State<StudioScreen> createState() => _StudioState();
}

class _StudioState extends State<StudioScreen> {
  late final List<String> paths;
  final scroll = ScrollController();
  Style style = Style.club;
  Move? prefer;
  double intensity = .72;
  int duration = 10;
  bool sort = true, preview = true;
  double volume = .65;
  StudioJob? job;
  Session? result;
  Player? deck;
  String status = '';
  double progress = 0, pos = 0;
  bool playing = false, changed = false, leaving = false;
  bool get busy => job != null || leaving;
  final subs = <StreamSubscription<dynamic>>[];
  late final AppLifecycleListener life;
  final votes = <String, int>{};
  Future<void> saving = Future.value();
  Future<File> _preferences() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}dj-votes-v1.json');
  }

  Future<void> _readVotes() async {
    final file = await _preferences();
    if (!await file.exists()) return;
    final data = (jsonDecode(await file.readAsString()) as Map)
        .cast<String, int>();
    if (mounted) setState(() => votes.addAll(data));
  }

  void vote(Cue cue, int score) {
    final k = pairKey(cue.source.path, cue.target.path);
    setState(() {
      if (votes[k] == score) {
        votes.remove(k);
      } else {
        votes[k] = score;
      }
    });
    saving = saving
        .then((_) async {
          final file = await _preferences();
          await file.writeAsString(jsonEncode(votes), flush: true);
        })
        .catchError((Object error) {
          say('Не удалось сохранить оценку. $error');
        });
  }

  @override
  void initState() {
    super.initState();
    paths = List.of(widget.initial);
    if (paths.length > 60) preview = false;
    final folder = widget.festivalFolder;
    if (folder == null) {
      _readVotes().ignore();
    } else {
      style = Style.festival;
      preview = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _playFolder(folder));
    }
    StudioJob.cleanOld().ignore();
    life = AppLifecycleListener(
      onExitRequested: () async {
        await closeDeck();
        return AppExitResponse.exit;
      },
    );
  }

  Future<void> _playFolder(String folder) async {
    try {
      await _readVotes().catchError((Object _) {});
      final found = await studioFolder(folder, first: widget.firstTrack);
      if (!mounted || busy || paths.isNotEmpty) return;
      if (found.length < 2) {
        say('В папке меньше двух аудиофайлов');
        return;
      }
      setState(() => paths.addAll(found));
      await start();
    } catch (e) {
      if (mounted) say('Не удалось открыть папку. $e');
    }
  }

  Future<void> closeDeck() async {
    job?.cancelled = true;
    for (final s in subs) {
      await s.cancel();
    }
    subs.clear();
    final p = deck;
    deck = null;
    await p?.dispose();
    await StudioJob.removeMix(result?.path);
  }

  @override
  void dispose() {
    life.dispose();
    scroll.dispose();
    unawaited(closeDeck());
    super.dispose();
  }

  void say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: _panel,
          content: Text(text, style: const TextStyle(color: _light)),
          duration: const Duration(seconds: 6),
        ),
      );
  }

  Future<void> add({bool folder = false}) async {
    try {
      List<String> files;
      if (folder) {
        final dir = await FilePicker.getDirectoryPath(
          dialogTitle: 'Папка с музыкой',
        );
        if (dir == null) return;
        files = await studioFolder(dir);
      } else {
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: audioExtensions.toList(),
          dialogTitle: 'Выбери музыку для сета',
        );
        if (picked.isEmpty) return;
        files = picked.map((f) => f.path).whereType<String>().toList();
      }
      if (!mounted || busy) return;
      final unique = files.where(isStudioTrack).toSet()..removeAll(paths);
      if (unique.isEmpty) {
        say('Новых аудиофайлов не найдено');
        return;
      }
      modify(() {
        if (paths.isEmpty && unique.length > 60) preview = false;
        paths.addAll(unique);
      });
    } catch (e) {
      say('Не удалось открыть файлы. $e');
    }
  }

  void changeVolume(double v) {
    setState(() => volume = v);
    deck?.setVolume(v * 100);
  }

  void modify(VoidCallback f) {
    if (!busy) {
      setState(() {
        f();
        changed = result != null;
      });
    }
  }

  Future<void> start() async {
    if (busy || paths.length < 2) return;
    final task = StudioJob();
    final choice = Choice(
      style: style,
      amount: intensity,
      seconds: duration,
      sort: sort,
      preview: preview,
      prefer: prefer,
      votes: Map.of(votes),
    );
    setState(() {
      job = task;
      progress = 0;
      status = 'Подготовка';
    });
    try {
      await deck?.pause();
      MediaKit.ensureInitialized();
      final mix = await task.run(List.of(paths), choice, (s, p) {
        if (mounted && job == task) {
          setState(() {
            status = s;
            progress = p;
          });
        }
      });
      if (!mounted || task.cancelled) {
        await StudioJob.removeMix(mix.path);
        return;
      }
      final prev = result;
      if (deck == null) {
        final d = deck = Player();
        subs.add(
          d.stream.position.listen((p) {
            if (!mounted || result == null) return;
            final v = p.inMicroseconds / 1e6;
            if ((pos - v).abs() > .075) setState(() => pos = v);
          }),
        );
        subs.add(
          d.stream.playing.listen((v) {
            if (mounted) setState(() => playing = v);
          }),
        );
        subs.add(
          d.stream.error.listen((s) => say('Ошибка воспроизведения. $s')),
        );
        await d.setVolume(100 * volume);
      }
      await deck!.open(Media(File(mix.path).uri.toString()), play: false);
      await StudioJob.removeMix(prev?.path);
      if (!mounted) return;
      setState(() {
        result = mix;
        changed = false;
        pos = 0;
      });
      await deck!.play();
    } catch (e) {
      say(task.cancelled ? 'Сборка остановлена' : 'Не удалось собрать сет. $e');
    } finally {
      if (mounted) setState(() => job = null);
    }
  }

  Future<void> toggle() async {
    final p = deck;
    if (p == null || busy) return;
    if (p.state.completed) {
      await p.seek(Duration.zero);
      await p.play();
    } else {
      await p.playOrPause();
    }
  }

  Future<void> jump(double sec, {bool play = false}) async {
    final p = deck;
    if (p == null || result == null || busy) return;
    final to = sec.clamp(0.0, result!.seconds - .01);
    await p.seek(Duration(milliseconds: (to * 1000).round()));
    if (mounted) setState(() => pos = to);
    if (play) await p.play();
  }

  void next(int delta) {
    final all = result?.cues;
    if (all == null) return;
    final times = all.map((c) => math.max(0.0, c.start - 2)).toList();
    final t = delta > 0
        ? times.firstWhere((v) => v > pos + .35, orElse: () => times.first)
        : times.reversed.firstWhere((v) => v < pos - .7, orElse: () => 0);
    jump(t, play: true);
  }

  Future<void> save() async {
    final r = result;
    if (r == null || busy) return;
    try {
      final dest = await FilePicker.getDirectoryPath(
        dialogTitle: 'Куда сохранить WAV?',
      );
      if (dest == null || !mounted || result != r) return;
      final path =
          '$dest${Platform.pathSeparator}Segue DJ ${DateTime.now().millisecondsSinceEpoch}.wav';
      await File(r.path).copy(path);
      say('Сохранено в $path');
    } catch (e) {
      say('Не получилось сохранить файл. $e');
    }
  }

  Future<void> leave() async {
    if (busy) return;
    if (widget.openLibrary == null) {
      Navigator.maybePop(context);
      return;
    }
    setState(() => leaving = true);
    try {
      await deck?.pause();
      await widget.openLibrary!();
    } catch (e) {
      if (mounted) setState(() => leaving = false);
      say('Библиотека недоступна. $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 930;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): toggle,
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => next(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => next(-1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: _ink,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final vertical = box.maxHeight < 685 || !wide;
                final left = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _monitor(),
                    const SizedBox(height: 16),
                    Expanded(child: _queue()),
                  ],
                );
                final height = math.max(622.0, box.maxHeight - 95);
                final children = <Widget>[
                  _bar(),
                  if (wide)
                    SizedBox(
                      height: height,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: left),
                          const SizedBox(width: 18),
                          SizedBox(width: 352, child: _controls()),
                        ],
                      ),
                    )
                  else ...[
                    _monitor(),
                    const SizedBox(height: 14),
                    SizedBox(height: 350, child: _queue()),
                    const SizedBox(height: 14),
                    _controls(),
                  ],
                  const SizedBox(height: 18),
                ];
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1450),
                    child: SingleChildScrollView(
                      physics: vertical ? null : const ClampingScrollPhysics(),
                      padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
