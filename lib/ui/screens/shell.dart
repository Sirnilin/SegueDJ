import 'dart:async';
import 'dart:io' show Platform;

import '../../core/lights/light_devices.dart';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import 'now_playing_screen.dart';

import '../../core/catalog/wave_settings.dart';
import '../../core/settings/settings.dart';
import '../../core/integrations/notch.dart';
import '../../core/integrations/updater.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/library/library.dart';
import '../../core/player/audio_fx.dart';
import '../../core/player/player.dart';
import '../theme/artwork_colors.dart';
import '../theme/theme.dart';
import '../app_nav.dart';
import '../widgets/net_check_sheet.dart';
import '../widgets/collection.dart';
import '../widgets/mini_player.dart';
import '../widgets/jam_sheet.dart';
import '../widgets/motion.dart';
import '../widgets/nav.dart';
import '../widgets/track_actions.dart';
import '../../core/downloads/downloads.dart';
import '../../core/sync/sync.dart';
import 'devices_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'playlist_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import '../widgets/slow_ticker.dart';

import 'package:segue_core/l10n.dart';

import '../../core/share/track_link.dart';

import 'package:segue_sources/stand_in.dart';

import '../widgets/volume_slider.dart';
import '../../core/sources/sources.dart';

import 'package:segue_sources/youtube_source.dart';
import 'package:segue_core/track.dart';

import '../../core/lights/lights.dart';
import '../../core/integrations/integrations.dart';

part 'shell_nav.dart';

/// Whether a text field has the keyboard (then keys are text, not
/// shortcuts). The focused element is a Focus inside the EditableText, so
/// look up the tree.
bool isTyping() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  return ctx != null &&
      (ctx.widget is EditableText ||
          ctx.findAncestorWidgetOfExactType<EditableText>() != null);
}

/// App frame: tabs (Home, Search, Library) each with their own navigation
/// stack, the mini player, and a sidebar on wide screens or a bottom bar
/// on phones.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int _tab = Platform.isWindows ? 2 : 0;

  /// 0 Home, 1 Search, 2 Library, 3 Devices, 4 Settings.
  final _navigators = List.generate(5, (_) => GlobalKey<NavigatorState>());
  StreamSubscription<String>? _errors;
  StreamSubscription<String>? _handoffs;
  StreamSubscription<String>? _relayHandoffs;
  StreamSubscription<String>? _jamEvents;
  StreamSubscription<String>? _downloadErrors;
  StreamSubscription<String>? _standIns;

  @override
  void initState() {
    super.initState();
    AppNav.pushInTab = (route) {
      // From a dialog/sheet or the full-screen player: back to the shell.
      Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
      pushUnique(_navigators[_tab].currentState, route);
    };
    // Sound settings follow the player (and are restored on launch).
    ref.listenManual(
      audioFxProvider,
      (_, fx) => ref.read(playerProvider).applyFx(fx),
      fireImmediately: true,
    );
    ref.listenManual(
      settingsProvider.select((s) => s.fadeSeconds),
      (_, v) => ref.read(playerProvider).fadeSeconds = v,
      fireImmediately: true,
    );
    // The lights take the colours of the cover playing.
    ref.listenManual(currentColorsProvider, (_, c) {
      final lights = ref.read(lightSyncProvider);
      if (lights == null) return;
      Rgb rgb(Color x) => (
        r: (x.r * 255).round(),
        g: (x.g * 255).round(),
        b: (x.b * 255).round(),
      );
      lights.palette = [rgb(c.accent), for (final p in c.palette) rgb(p)];
    }, fireImmediately: true);
    ref.listenManual(settingsProvider, (_, s) {
      ref.read(playerProvider)
        ..skipIntros = s.skipIntros
        ..matchTempo = s.matchTempo
        ..setNormalize(s.normalizeVolume);
      final yt = ref.read(sourcesProvider)[SourceKind.youtube];
      if (yt is YouTubeSource) yt.highQuality = s.highQuality;
      ref.read(audioCacheProvider).enabled = s.offlineCache;
    }, fireImmediately: true);
    HardwareKeyboard.instance.addHandler(_onKey);
    // MacBook notch: now playing in the colours of the cover.
    if (NotchBridge.supported) {
      final library = ref.read(libraryProvider);
      final notch = NotchBridge(
        ref.read(playerProvider),
        isLiked: library.isLiked,
        toggleLike: (t) => library.setLiked(t, !library.isLiked(t)),
        onOpen: () {
          final nav = Navigator.of(context, rootNavigator: true);
          if (topRouteName(nav) != NowPlayingScreen.routeName) {
            nav.push(NowPlayingScreen.route());
          }
        },
        setVolume: _volume,
      )..attach();
      _notch = notch;
      // Likes change what it shows.
      library.changes.listen((_) => notch.refresh());
      ref.listenManual(
        currentColorsProvider,
        (_, c) => notch.accent = c.accent,
        fireImmediately: true,
      );
      ref.listenManual(
        settingsProvider.select((s) => s.notchIsland),
        (_, on) => notch.setEnabled(on),
        fireImmediately: true,
      );
      ref.listenManual(
        settingsProvider.select((s) => s.desktopWidget),
        (_, on) => notch.setDesktopWidget(on),
        fireImmediately: true,
      );
    }
    // segue://pair links: a QR scanned with the phone's camera app.
    final links = AppLinks();
    _links = links.uriLinkStream.listen(_onLink);
    links.getInitialLink().then((u) {
      if (u != null) _onLink(u);
    }).ignore();
    // Settings that came from another device: show them at once.
    _prefsApplied = ref.read(libraryProvider).prefsApplied.stream.listen((_) {
      ref
        ..invalidate(settingsProvider)
        ..invalidate(audioFxProvider)
        ..invalidate(waveSettingsProvider);
    });
    // Left open for days, it still notices new releases.
    _updateCheck = Timer.periodic(
      const Duration(hours: 6),
      (_) => ref.invalidate(updateProvider),
    );
    // A newer release on GitHub: say so once, quietly.
    ref.listenManual(updateProvider, (_, next) {
      final u = next.value;
      if (u == null) return;
      final updater = ref.read(updaterProvider);
      if (!Updater.canInstall(u)) {
        _toast('Вышла версия {0} — см. Настройки'.trArgs([u.version]));
        return;
      }
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Вышла версия {0}'.trArgs([u.version])),
            duration: const Duration(seconds: 10),
            persist: false,
            action: SnackBarAction(
              label: 'Обновить'.tr,
              onPressed: () {
                updater.install(u);
                _toast('Скачиваем обновление — прогресс в Настройках'.tr);
              },
            ),
          ),
        );
    }, fireImmediately: true);
    final updater = ref.read(updaterProvider);
    updater.stage.addListener(() {
      final st = updater.stage.value;
      if (mounted && (st == UpdateStage.failed || st == UpdateStage.done)) {
        _toast(updater.message.value);
      }
    });
    _errors = ref.read(playerProvider).errors.stream.listen((msg) {
      if (!mounted) return;
      // A song that won't play is most often a blocked source.
      _toast(
        msg,
        action: SnackBarAction(
          label: 'Проверить связь'.tr,
          onPressed: () {
            final c = _navigators[_tab].currentContext;
            if (c != null) showNetCheckSheet(c);
          },
        ),
      );
    });
    // A song played from SoundCloud because YouTube wouldn't: said once
    // in a while, not for every song of a blocked network.
    DateTime? toldStandIn;
    _standIns = StandIn.used.stream.listen((title) {
      if (!mounted) return;
      final now = DateTime.now();
      if (toldStandIn != null &&
          now.difference(toldStandIn!) < const Duration(minutes: 10)) {
        return;
      }
      toldStandIn = now;
      _toast(
        'YouTube не открылся: «{0}» играет с SoundCloud'.trArgs([title]),
        action: SnackBarAction(
          label: 'Проверить связь'.tr,
          onPressed: () {
            final c = _navigators[_tab].currentContext;
            if (c != null) showNetCheckSheet(c);
          },
        ),
      );
    });
    _downloadErrors = ref.read(downloadsProvider).errors.stream.listen((msg) {
      if (!mounted) return;
      _toast(msg);
    });
    _jamEvents = ref.read(jamProvider).events.stream.listen((e) {
      if (mounted) _toast(e);
    });
    _relayHandoffs = ref.read(connectProvider).relay.incoming.stream.listen((
      from,
    ) {
      if (mounted) _toast('Продолжаем музыку с «{0}»'.trArgs([from]));
    });
    _handoffs = ref.read(syncProvider).incomingHandoff.stream.listen((from) {
      if (!mounted) return;
      _toast('Продолжаем музыку с «{0}»'.trArgs([from]));
    });
  }

  /// Messages pop up above the mini player and beside the sidebar, not
  /// over them: the content area has its own messenger and scaffold with
  /// the player as its bottom bar.
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  Widget _framed(Widget content, Widget bottom) => ScaffoldMessenger(
    key: _messenger,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: content,
      // In a Column so the player keeps its natural height (a bottom bar
      // is otherwise allowed to grow as tall as the screen).
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [const JamBar(), bottom],
      ),
    ),
  );

  /// A short note above the player: two lines at most, its button on the
  /// same line (Material moves a long one below, which made a song that
  /// wouldn't play take half a phone screen).
  void _toast(String msg, {SnackBarAction? action}) => _messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        // A padding of our own drops Flutter's one above and below the
        // text (it sat on the edges): given back here, not around the
        // button, which has room of its own.
        content: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(msg, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        action: action,
        actionOverflowThreshold: 1,
        // With a button Flutter keeps a note until it's closed by hand:
        // these go by themselves.
        persist: false,
        padding: EdgeInsetsDirectional.only(
          start: 18,
          end: action == null ? 18 : 6,
        ),
        duration: const Duration(seconds: 3),
      ),
    );

  Timer? _updateCheck;
  StreamSubscription<void>? _prefsApplied;
  StreamSubscription<Uri>? _links;
  NotchBridge? _notch;

  Future<void> _onLink(Uri uri) async {
    // A friend's shared playlist (segue://playlist?c=…): join it.
    if (uri.scheme == 'segue' && uri.host == 'playlist') {
      try {
        final id = await ref.read(sharedPlaylistsProvider).join(uri.toString());
        final nav = _navigators[_tab].currentState;
        if (nav != null) unawaited(nav.push(PlaylistScreen.route(id)));
      } catch (e) {
        _toast('$e'.replaceFirst('Bad state: ', ''));
      }
      return;
    }
    // A shared song (segue://track?d=…): play it.
    if (uri.scheme == 'segue' && uri.host == 'track') {
      final shared = TrackLink.decode(uri);
      if (shared == null) return;
      final player = ref.read(playerProvider);
      final y = shared.youtubeId;
      if (y != null && shared.track.source == SourceKind.match) {
        player.adoptMatch?.call(
          shared.track,
          Track(
            id: y,
            source: SourceKind.youtube,
            title: shared.track.title,
            artist: shared.track.artist,
            artworkUrl: 'https://i.ytimg.com/vi/$y/hq720.jpg',
            duration: shared.track.duration,
          ),
        );
      }
      await player.playList([shared.track], 0);
      _toast('Играет: {0}'.trArgs([shared.track.displayTitle]));
      return;
    }
    if (uri.scheme == 'segue' && uri.host == 'jam') {
      _toast('Подключаемся к совместному прослушиванию…'.tr);
      try {
        final host = await ref.read(jamProvider).join(uri.toString());
        _toast('Слушаешь вместе с {0}'.trArgs([host]));
      } catch (e) {
        _toast('$e'.replaceFirst('Bad state: ', ''));
      }
      return;
    }
    if (uri.scheme != 'segue' || uri.host != 'pair') return;
    final connect = ref.read(connectProvider);
    _toast('Связываем устройства…'.tr);
    // Right after launch the relay may still be connecting.
    for (var i = 0; i < 20 && !connect.relay.connected.value; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    try {
      final name = await connect.join(uri.toString());
      _toast('Готово: связано с «{0}». Музыка уже едет'.trArgs([name]));
    } catch (e) {
      _toast('$e');
    }
  }

  /// Keyboard shortcuts (see the list in Settings). Typing in a text
  /// field is never intercepted.
  bool _onKey(KeyEvent e) {
    if (e is KeyUpEvent) return false;
    // Typing in any text field: keys are text, not shortcuts.
    if (isTyping()) return false;
    final player = ref.read(playerProvider);
    final keys = HardwareKeyboard.instance;
    final mod = keys.isMetaPressed || keys.isControlPressed;
    final k = e.logicalKey;
    final repeat = e is KeyRepeatEvent;
    if (k == LogicalKeyboardKey.keyF && mod) {
      _select(1);
      return true;
    }
    if (player.current == null) return false;
    void seekBy(int seconds) {
      final pos = ref.read(positionProvider).value ?? Duration.zero;
      final to = pos + Duration(seconds: seconds);
      player.seek(to.isNegative ? Duration.zero : to);
    }

    if (k == LogicalKeyboardKey.space && !repeat) {
      (ref.read(playingProvider).value ?? false)
          ? player.pause()
          : player.play();
    } else if (k == LogicalKeyboardKey.arrowRight) {
      mod ? (repeat ? null : player.skipToNext()) : seekBy(5);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      mod ? (repeat ? null : player.skipToPrevious()) : seekBy(-5);
    } else if (k == LogicalKeyboardKey.arrowUp && mod) {
      _volume(player.volume.value + 0.05);
    } else if (k == LogicalKeyboardKey.arrowDown && mod) {
      _volume(player.volume.value - 0.05);
    } else if (k == LogicalKeyboardKey.keyM && !mod && !repeat) {
      if (player.volume.value > 0) {
        _beforeMute = player.volume.value;
        _volume(0);
      } else {
        _volume(_beforeMute);
      }
    } else if (k == LogicalKeyboardKey.keyL && !mod && !repeat) {
      final t = player.current!;
      final library = ref.read(libraryProvider);
      library.setLiked(t, !library.isLiked(t));
    } else {
      return false;
    }
    return true;
  }

  double _beforeMute = 1;

  void _volume(double v) {
    final player = ref.read(playerProvider);
    player.setVolume(v);
    saveVolumeSoon(ref.read(libraryProvider), player.volume.value);
  }

  @override
  void dispose() {
    _updateCheck?.cancel();
    _prefsApplied?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _errors?.cancel();
    _handoffs?.cancel();
    _relayHandoffs?.cancel();
    _jamEvents?.cancel();
    _links?.cancel();
    _notch?.dispose();
    _downloadErrors?.cancel();
    _standIns?.cancel();
    super.dispose();
  }

  /// Every section opens at its own start page: a menu item always shows
  /// that section, never a page left open inside it earlier.
  void _select(int tab) {
    _navigators[tab].currentState?.popUntil((r) => r.isFirst);
    setState(() => _tab = tab);
  }

  void _openDevices() => _select(3);
  void _openSettings() => _select(4);

  void _openPlaylist(String id) {
    setState(() => _tab = 2);
    final nav = _navigators[2].currentState;
    if (nav == null) return;
    final route = PlaylistScreen.route(id);
    if (topRouteName(nav) == route.settings.name) return; // already open
    nav.popUntil((r) => r.isFirst);
    nav.push(route);
  }

  /// Tabs opened so far: a tab is only built when first visited (a
  /// faster start), then kept so it's back at once.
  final _opened = <int>{0};

  Widget _tabNavigator(int i, Widget root) {
    if (i == _tab) _opened.add(i);
    if (!_opened.contains(i)) return const SizedBox.shrink();
    // Hidden tabs stay in memory but must not animate.
    return TickerMode(
      enabled: i == _tab,
      child: Navigator(
        key: _navigators[i],
        onGenerateRoute: (_) => PageRouteBuilder(
          pageBuilder: (_, _, _) => root,
          transitionDuration: Duration.zero,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ref.watch(currentColorsProvider);
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final content = IndexedStack(
      index: _tab,
      children: [
        _tabNavigator(
          0,
          HomeScreen(
            onOpenSearch: () => _select(1),
            onOpenLibrary: () => _select(2),
          ),
        ),
        _tabNavigator(1, const SearchScreen()),
        _tabNavigator(2, const LibraryScreen()),
        _tabNavigator(3, const DevicesScreen()),
        _tabNavigator(4, const SettingsScreen()),
      ],
    );

    return PopScope(
      // Android back: pop inside the current tab first.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        final nav = _navigators[_tab].currentState;
        if (nav != null && await nav.maybePop()) return;
        if (_tab != 0) setState(() => _tab = 0);
      },
      child: Scaffold(
        body: Stack(
          children: [
            // Ambient glow in the colour of what's playing.
            Positioned(
              top: -220,
              left: -120,
              right: -120,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 1200),
                height: 480,
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      colors.accent.withValues(alpha: 0.16),
                      colors.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            if (wide)
              Row(
                children: [
                  _Sidebar(
                    tab: _tab,
                    onSelect: _select,
                    onPlaylist: _openPlaylist,
                    onDevices: _openDevices,
                    onSettings: _openSettings,
                  ),
                  Expanded(
                    child: _framed(
                      content,
                      const SafeArea(top: false, child: MiniPlayer()),
                    ),
                  ),
                ],
              )
            else
              _framed(
                content,
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const MiniPlayer(),
                    _BottomBar(tab: _tab, onSelect: _select),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

List<(IconData, IconData, String)> get _items => [
  (Icons.home_rounded, Icons.home_outlined, 'Главная'.tr),
  (Icons.search_rounded, Icons.search_rounded, 'Поиск'.tr),
  (Icons.library_music_rounded, Icons.library_music_outlined, 'Библиотека'.tr),
];
