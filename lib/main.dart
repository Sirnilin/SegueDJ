import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui/screens/studio_screen.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'core/app_visibility.dart';

export 'app/app.dart' show SegueApp;

Future<void> main([List<String> args = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    final festival = args.length >= 2 && args.first == '--festival';
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Segue DJ',
        theme: studioTheme(),
        home: StudioScreen(
          openLibrary: openLibrary,
          festivalFolder: festival ? args[1] : null,
          firstTrack: festival && args.length >= 3 ? args[2] : null,
        ),
      ),
    );
    return;
  }
  await openLibrary();
}

Future<void> openLibrary() async {
  final overrides = await bootstrap();
  runApp(
    ProviderScope(
      overrides: overrides,
      // Out of sight, nothing animates (each frame would be drawn for
      // nobody); it all resumes where it was.
      child: ValueListenableBuilder<bool>(
        valueListenable: AppVisibility.visibleNotifier,
        builder: (_, visible, child) =>
            TickerMode(enabled: visible, child: child!),
        child: const SegueApp(),
      ),
    ),
  );
}
