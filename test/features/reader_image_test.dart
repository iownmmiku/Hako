import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/reader/reader_image.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('裁边读取同一图片，关闭裁边后恢复原始比例', (tester) async {
    final file = (await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp('hako-reader-');
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(Colors.white, BlendMode.src);
      canvas.drawRect(const Rect.fromLTWH(20, 10, 60, 80), Paint()..color = Colors.black);
      final picture = recorder.endRecording();
      final image = await picture.toImage(100, 100);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      return File('${directory.path}/sample.png').writeAsBytes(data!.buffer.asUint8List());
    }))!;
    addTearDown(() => file.parent.deleteSync(recursive: true));

    Future<double> read(bool crop) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderImage(
            identity: 'fixture',
            load: ({bool forceRefresh = false}) async => file,
            fit: ReaderImageFit.contain,
            cropBorders: crop,
          ),
        ),
      );
      final ratio = find.descendant(of: find.byType(ReaderImage), matching: find.byType(AspectRatio));
      for (var i = 0; i < 100 && ratio.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump(const Duration(milliseconds: 16));
      }
      return tester.widget<AspectRatio>(ratio).aspectRatio;
    }

    expect(await read(true), closeTo(64 / 84, 0.01));
    expect(await read(false), 1);
  });
}
