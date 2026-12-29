// Draws the App Store pictures from the game's own screens, without a Mac:
//   SHOT=camel OUT=some/folder flutter test tools/store_shots_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zahma/services/iap.dart';
import 'package:zahma/ui/game_screen.dart';

const sizes = {'iphone': (1320.0, 2868.0, 3.0), 'ipad': (2064.0, 2752.0, 2.0)};

void main() {
  final scene = Platform.environment['SHOT'] ?? 'start', out = Platform.environment['OUT'] ?? '.';

  setUpAll(() async {
    final f = FontLoader('Shot');
    for (final n in ['segoeui', 'segoeuib']) {
      f.addFont(Future.value(ByteData.sublistView(File('C:/Windows/Fonts/$n.ttf').readAsBytesSync())));
    }
    await f.load();
    final e = FontLoader('Emoji')
      ..addFont(Future.value(ByteData.sublistView(File('C:/Windows/Fonts/seguiemj.ttf').readAsBytesSync())));
    await e.load();
  });

  for (final MapEntry(key: name, value: (w, h, r)) in sizes.entries) {
    testWidgets('$name $scene', (t) async {
      SharedPreferences.setMockInitialValues({});
      debugDisableShadows = false;
      runZonedGuarded(() => Iap.i.has(''), (_, _) {}); // no App Store on this computer
      t.view
        ..physicalSize = Size(w, h)
        ..devicePixelRatio = r
        ..padding = FakeViewPadding(top: (name == 'iphone' ? 34 : 24) * r, bottom: 24 * r);
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
        key: key,
        child: WidgetsApp(
          color: const Color(0xff0d56b3),
          debugShowCheckedModeBanner: false,
          pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) =>
              PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: DefaultTextStyle(
              style: const TextStyle(
                  color: Color(0xffffffff), fontSize: 16, height: 1.4, fontFamily: 'Shot', fontFamilyFallback: ['Emoji']),
              child: child!,
            ),
          ),
          home: const GameScreen(),
        ),
      ));
      // the crash bubble is only up for a moment; the other scenes just need to settle
      final frames = scene == 'crash' ? 170 : 200;
      for (var i = 0; i < frames; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: r);
        final d = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name-$scene.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
      debugDisableShadows = true;
      t.view.reset();
    });
  }
}
