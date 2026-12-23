import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Player progress, kept on the phone.
class Save {
  static final i = Save._();
  Save._();

  int lvl = 1, coins = 40, plays = 0, vipDay = 0;
  bool snd = true, noAds = false;
  int vipUntil = 0; // ms since epoch
  String vipPlan = 'w';
  int dailyKey = 0, dailyT = 0, dailyCr = 0;
  int freeHintDay = 0, freeHintsUsed = 0;

  bool get vip => DateTime.now().millisecondsSinceEpoch < vipUntil;

  SharedPreferences? _p;

  Future<void> load() async {
    try {
      _p = await SharedPreferences.getInstance();
      final s = _p!.getString('zahma');
      if (s == null) return;
      final m = jsonDecode(s) as Map<String, dynamic>;
      lvl = m['lvl'] ?? lvl;
      coins = m['coins'] ?? coins;
      plays = m['plays'] ?? 0;
      vipDay = m['vipDay'] ?? 0;
      snd = m['snd'] ?? true;
      noAds = m['noAds'] ?? false;
      vipUntil = m['vipUntil'] ?? 0;
      vipPlan = m['vipPlan'] ?? 'w';
      dailyKey = m['dailyKey'] ?? 0;
      dailyT = m['dailyT'] ?? 0;
      dailyCr = m['dailyCr'] ?? 0;
      freeHintDay = m['freeHintDay'] ?? 0;
      freeHintsUsed = m['freeHintsUsed'] ?? 0;
    } catch (_) {}
  }

  void save() {
    _p?.setString(
        'zahma',
        jsonEncode({
          'lvl': lvl,
          'coins': coins,
          'plays': plays,
          'vipDay': vipDay,
          'snd': snd,
          'noAds': noAds,
          'vipUntil': vipUntil,
          'vipPlan': vipPlan,
          'dailyKey': dailyKey,
          'dailyT': dailyT,
          'dailyCr': dailyCr,
          'freeHintDay': freeHintDay,
          'freeHintsUsed': freeHintsUsed,
        }));
  }
}
