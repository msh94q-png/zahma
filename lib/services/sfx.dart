import 'package:audioplayers/audioplayers.dart';

import 'save.dart';

/// Short sound effects from assets/sfx (made by tool/make_sfx.js).
class Sfx {
  static final _players = <String, AudioPlayer>{};

  static Future<void> init() async {
    for (final n in const ['go', 'crash', 'win', 'lose', 'coin']) {
      try {
        final p = AudioPlayer();
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(AssetSource('sfx/$n.wav'));
        _players[n] = p;
      } catch (_) {}
    }
  }

  static void play(String n) {
    if (!Save.i.snd) return;
    final p = _players[n];
    if (p == null) return;
    p.stop().then((_) => p.resume()).catchError((_) {});
  }
}
