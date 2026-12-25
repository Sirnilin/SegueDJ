import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui/screens/studio_screen.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'core/app_visibility.dart';

export 'app/app.dart' show SegueApp;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Segue DJ',
        theme: studioTheme(),
        home: StudioScreen(openLibrary: openLibrary),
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
