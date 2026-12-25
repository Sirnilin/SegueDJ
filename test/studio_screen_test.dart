import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segue/ui/screens/studio_screen.dart';

void main() {
  testWidgets('A whole library opens as a full set and remains scrollable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1266, 683);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: studioTheme(),
        home: StudioScreen(
          initial: List.generate(632, (i) => 'music/track $i.flac'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Очередь  ·  632'), findsOneWidget);
    expect(find.text('Собрать и слушать'), findsOneWidget);
    expect(find.text('Послушать переходы'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  final shots = Platform.environment['DJ_SCREENSHOTS'];
  for (final size in [
    const Size(1280, 720),
    const Size(960, 675),
    const Size(440, 840),
  ]) {
    testWidgets('DJ studio at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      if (shots != null) {
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        final font = FontLoader('StudioManrope');
        for (final weight in [
          'Regular',
          'Medium',
          'SemiBold',
          'Bold',
          'ExtraBold',
        ]) {
          font.addFont(
            rootBundle.load('assets/google_fonts/Manrope-$weight.ttf'),
          );
        }
        await font.load();
      }
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: studioTheme(),
            home: StudioScreen(openLibrary: () async {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Выбрать файлы'), findsOneWidget);
      if (shots != null) {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$shots/studio-${size.width.toInt()}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.ensureVisible(find.text('Фестиваль'));
      await tester.tap(find.text('Фестиваль'));
      await tester.pumpAndSettle();
      expect(find.text('Дропы, петли и резкие склейки'), findsOneWidget);
      await tester.ensureVisible(find.text('Мэшап'));
      await tester.tap(find.text('Мэшап'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
