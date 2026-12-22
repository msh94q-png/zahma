import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'services/ads.dart';
import 'services/iap.dart';
import 'services/save.dart';
import 'services/sfx.dart';
import 'ui/game_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  await Save.i.load();
  runApp(const ZahmaApp());
  // Ads, store and sounds load in the background so the game opens at once.
  Sfx.init();
  Ads.i.init();
  Iap.i.init();
}

class ZahmaApp extends StatelessWidget {
  const ZahmaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: 'زحمة',
      color: const Color(0xff0d56b3),
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) =>
          PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle(
          style: const TextStyle(color: Color(0xffffffff), fontSize: 16, height: 1.4),
          child: child!,
        ),
      ),
      home: const GameScreen(),
    );
  }
}
