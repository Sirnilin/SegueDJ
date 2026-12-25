import 'dart:io';

import '../widgets/content_width.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/library/library.dart';

import 'package:segue_core/track.dart';

import '../theme/theme.dart';
import '../../core/downloads/downloads.dart';
import '../widgets/collection.dart';
import '../widgets/confirm.dart';
import '../widgets/import_dialog.dart';
import '../widgets/motion.dart';
import '../widgets/nav.dart';
import '../widgets/track_actions.dart';
import '../widgets/track_tile.dart';
import 'devices_screen.dart';
import 'album_screen.dart';
import 'playlist_screen.dart';
import '../widgets/artwork.dart';
import 'settings_screen.dart';
import 'studio_screen.dart';
import '../../core/dj/studio_io.dart' show isStudioTrack;
import '../../core/player/player.dart';

import 'package:segue_core/l10n.dart';

import '../widgets/shared_playlist_sheet.dart';
import '../widgets/h_scroll.dart';
import '../../core/catalog/catalog.dart';

part 'library_sections.dart';

enum LibrarySection { liked, playlists, albums, downloaded, local, history }

/// Which library section is open; the sidebar and home cards can set it.
final librarySectionProvider = StateProvider<LibrarySection>(
  (ref) => Platform.isWindows ? LibrarySection.local : LibrarySection.liked,
);

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(librarySectionProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ContentWidth(
          max: 820,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ContentBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 22, 12, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Библиотека'.tr,
                              style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1.2,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Настройки'.tr,
                            icon: const Icon(Icons.tune_rounded),
                            onPressed: () => pushUnique(
                              Navigator.of(context),
                              SettingsScreen.route(),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Устройства'.tr,
                            icon: const Icon(Icons.devices_rounded),
                            onPressed: () => pushUnique(
                              Navigator.of(context),
                              DevicesScreen.route(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 38,
                      child: HScroll(
                        builder: (context, c) => ListView(
                          scrollDirection: Axis.horizontal,
                          controller: c,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            for (final (s, label) in [
                              (LibrarySection.liked, 'Любимые'.tr),
                              (LibrarySection.playlists, 'Плейлисты'.tr),
                              (LibrarySection.albums, 'Альбомы'.tr),
                              (LibrarySection.downloaded, 'Скачанные'.tr),
                              (LibrarySection.local, 'Мои файлы'.tr),
                              (LibrarySection.history, 'История'.tr),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _Tab(
                                  label: label,
                                  selected: s == section,
                                  onTap: () =>
                                      ref
                                              .read(
                                                librarySectionProvider.notifier,
                                              )
                                              .state =
                                          s,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: AnimatedSwitcher(
                  duration: SegueMotion.medium,
                  child: switch (section) {
                    LibrarySection.liked => const _Liked(
                      key: ValueKey('liked'),
                    ),
                    LibrarySection.playlists => const _Playlists(
                      key: ValueKey('pl'),
                    ),
                    LibrarySection.albums => const _Albums(
                      key: ValueKey('albums'),
                    ),
                    LibrarySection.downloaded => const _Downloaded(
                      key: ValueKey('dl'),
                    ),
                    LibrarySection.local => const _LocalFiles(
                      key: ValueKey('local'),
                    ),
                    LibrarySection.history => const _History(
                      key: ValueKey('hist'),
                    ),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
