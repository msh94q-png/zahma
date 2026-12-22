import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../game/game.dart';
import '../game/level.dart';
import '../game/painter.dart';
import '../game/titles.dart';
import '../services/ads.dart';
import '../services/iap.dart';
import '../services/save.dart';
import '../services/sfx.dart';
import 'parts.dart';

enum Ov { none, start, win, lose, shop, offer, buy, rank }

const _crashLines = [
  'وش فيك يا الحبيب؟!', 'افتح عيونك الله يهديك!', 'الحين وقتك؟!', 'والله إني توني غاسلها!', 'يا شيخ ارحمنا',
  'وين رايح؟ الطريق مسكّر!', 'ما تشوف قدامك؟', 'هدّ اللعب هدّه!', 'خلّك رايق يا ابن الحلال', 'بتصورك وأرسلك للمرور!',
];
const _winLines = ['الله يعطيك العافية، فكّيتها!', 'كفو! الطريق صار فاضي', 'ولا أحسن رجل مرور', 'يا زينك وأنت تفك الزحمة'];
const _loseLines = ['الزحمة غلبتك هالمرة… جرّب مرة ثانية', 'الشباب زعلوا عليك، بس عادي', 'شوي شوي، لا تستعجل'];
const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin {
  final S = Save.i;
  final g = Game();
  final _rnd = math.Random();
  late final Ticker _ticker;
  double _last = 0;
  int _shownSec = -1;
  int _lastTheme = -1;
  int _lastAdMs = 0, _adsShown = 0;

  Ov ov = Ov.start;
  String? tip, toast, bubble;
  Offset bubbleAt = Offset.zero;
  bool flash = false;
  Timer? _tipT, _toastT, _bubbleT, _flashT;

  // win screen
  int stars = 0;
  String winTitle = '', winLine = '', loseLine = '';
  // mock purchase (debug builds without a store only)
  String? pendingBuy;

  @override
  void initState() {
    super.initState();
    g.onCrash = _onCrash;
    g.onWin = _onWin;
    g.onLose = _onLose;
    g.onExit = () {
      Sfx.play('go');
      setState(() {});
    };
    Iap.i.onGranted = _grant;
    Iap.i.onMessage = _toast;
    _ticker = createTicker((e) {
      final t = e.inMicroseconds / 1e6;
      final dt = math.min(.05, t - _last);
      _last = t;
      g.tick(dt, t);
      final sec = g.time.floor();
      if (sec != _shownSec) {
        _shownSec = sec;
        setState(() {});
      }
    })
      ..start();
    _startLevel(false);
  }

  @override
  void dispose() {
    _ticker.dispose();
    for (final t in [_tipT, _toastT, _bubbleT, _flashT]) {
      t?.cancel();
    }
    super.dispose();
  }

  int get _today => dayKey(DateTime.now());
  String get _todayLabel {
    final d = DateTime.now();
    return '${ar(d.day)} ${_months[d.month - 1]}';
  }

  void _startLevel(bool daily) {
    final l = buildLevel(n: S.lvl, daily: daily, day: _today, vip: S.vip);
    g.start(l, S.vip ? 4 : 3);
    _shownSec = -1;
    bubble = null;
    if (!daily && S.lvl == 1) {
      g.clearCar()?.hint = 999;
      _tip('اضغط على السيارة اللي طريقها فاضي، وتطلع بنفسها');
    } else if (daily) {
      _tip('الكل يلعب نفس الزحمة اليوم. فكها بسرعة وبدون صدمات');
    } else if (l.themeIndex != _lastTheme && S.lvl > 1) {
      _tip('خريطة جديدة: ${l.theme.title}');
    } else {
      tip = null;
    }
    _lastTheme = l.themeIndex;
    setState(() {});
  }

  void _tip(String s) {
    tip = s;
    _tipT?.cancel();
    _tipT = Timer(const Duration(seconds: 5), () => setState(() => tip = null));
  }

  void _toast(String s) {
    setState(() => toast = s);
    _toastT?.cancel();
    _toastT = Timer(const Duration(milliseconds: 1900), () => setState(() => toast = null));
  }

  void _onCrash(Car c, Car b) {
    Sfx.play('crash');
    HapticFeedback.heavyImpact();
    bubble = _crashLines[_rnd.nextInt(_crashLines.length)];
    final p = g.pos(b);
    bubbleAt = Offset(p.dx, math.max(44, p.dy - g.cs * .35));
    flash = true;
    _bubbleT?.cancel();
    _bubbleT = Timer(const Duration(milliseconds: 1500), () => setState(() => bubble = null));
    _flashT?.cancel();
    _flashT = Timer(const Duration(milliseconds: 450), () => setState(() => flash = false));
    setState(() {});
  }

  void _onWin() {
    final l = g.level!;
    stars = g.crashes == 0 ? 3 : (g.crashes == 1 ? 2 : 1);
    if (l.daily) {
      if (S.dailyKey != _today) {
        S.dailyKey = _today;
        S.dailyT = g.time.round();
        S.dailyCr = g.crashes;
      }
    } else {
      S.lvl++;
    }
    S.save();
    Sfx.play('win');
    Future.delayed(const Duration(milliseconds: 450), () => Sfx.play('coin'));
    winTitle = stars == 3 ? 'كفو! بدون ولا صدمة' : 'فكّيتها!';
    winLine = _winLines[_rnd.nextInt(_winLines.length)];
    final rank = !l.daily && isNewTitle(S.lvl - 1);
    Future.delayed(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      setState(() => ov = rank ? Ov.rank : Ov.win);
      if (rank) {
        for (var i = 0; i < 4; i++) {
          Future.delayed(Duration(milliseconds: 500 * i), () {
            g.fireworks();
            Sfx.play(i.isEven ? 'win' : 'coin');
          });
        }
      }
    });
  }

  void _onLose() {
    Sfx.play('lose');
    loseLine = _loseLines[_rnd.nextInt(_loseLines.length)];
    Future.delayed(const Duration(milliseconds: 500), () => setState(() => ov = Ov.lose));
  }

  /// Rewarded ad, or straight to the reward for VIP players.
  Future<void> _reward(VoidCallback give) async {
    if (S.vip) {
      give();
      return;
    }
    final r = await Ads.i.showRewarded();
    if (r == null) {
      _toast('ما فيه إعلان جاهز الحين، خذها هدية علينا');
      give();
    } else if (r) {
      give();
    } else {
      _toast('لازم تكمّل الإعلان عشان تاخذ الجائزة');
    }
  }

  bool get _freeHint => S.freeHintDay != _today;

  void _hint() {
    if (g.over) return;
    final c = g.clearCar();
    if (c == null) return;
    void give() {
      c.hint = 3;
      Sfx.play('coin');
      setState(() {});
    }

    if (S.vip) {
      give();
    } else if (_freeHint) {
      S.freeHintDay = _today;
      S.save();
      give();
      _toast('هذي تلميحتك المجانية اليوم');
    } else {
      _reward(give);
    }
  }

  Future<void> _next() async {
    setState(() => ov = Ov.none);
    S.plays++;
    S.save();
    // Light ads: none in the first 5 levels, then one every 3 levels,
    // at least 2 minutes apart, and never right after a new title.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final afterTitle = isNewTitle(S.lvl - 1);
    final adTime = !S.noAds && !S.vip && S.lvl > 6 && S.plays % 3 == 0 && !afterTitle && nowMs - _lastAdMs > 120000;
    if (adTime) {
      _lastAdMs = nowMs;
      _adsShown++;
      await Ads.i.showInterstitial();
    }
    _startLevel(false);
    if (adTime && _adsShown % 2 == 0) setState(() => ov = Ov.offer);
  }

  String _shareText() {
    final l = g.level!;
    final head = l.daily ? 'تحدي $_todayLabel' : 'مرحلة ${ar(S.lvl - 1)}';
    return 'زحمة 🚗 $head\n⏱️ ${clock(g.time)}   💥 ${ar(g.crashes)}\n${g.log.map((v) => v ? '🟩' : '🟥').join()}\nتقدر تفكها أسرع مني؟';
  }

  // ---------- purchases ----------
  void _buy(String id) {
    if (Iap.i.has(id)) {
      Iap.i.buy(id);
    } else if (kDebugMode) {
      setState(() {
        pendingBuy = id;
        ov = Ov.buy;
      });
    } else {
      _toast('المتجر مو جاهز الحين، جرّب بعد شوي');
    }
  }

  void _grant(String id, bool restored) {
    final now = DateTime.now().millisecondsSinceEpoch;
    switch (id) {
      case Pid.noAds:
        S.noAds = true;
        if (!restored) _toast('خلاص، ودّع الإعلانات!');
      case Pid.vipWeek:
      case Pid.vipMonth:
        final days = id == Pid.vipWeek ? 7 : 30;
        S.vipUntil = math.max(S.vipUntil, now + days * 86400000);
        if (!restored) _toast('مبروك! صرت VIP');
    }
    S.save();
    setState(() {});
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final l = g.level;
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: cBg,
      child: Stack(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, pad.top + 10, 16, pad.bottom + 12),
          child: Column(children: [
            _top(l),
            const SizedBox(height: 12),
            _hud(),
            Expanded(child: _stage()),
            const SizedBox(height: 4),
            _bar(),
          ]),
        ),
        if (ov != Ov.none) Positioned.fill(child: _overlay()),
        if (toast != null)
          Positioned(
            bottom: pad.bottom + 90,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xffffffff), borderRadius: BorderRadius.circular(99)),
                child: Text(toast!, style: const TextStyle(color: cInk, fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _top(Level? l) => Row(children: [
        const SignPlate('زحمة', size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(
                TextSpan(children: [
                  TextSpan(text: l == null ? '' : (l.daily ? 'تحدي اليوم' : 'مرحلة ${ar(l.n)}')),
                  TextSpan(text: '  ${titleFor(S.lvl - 1)}', style: const TextStyle(color: cGold, fontSize: 15)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(l == null ? '' : (l.daily ? '$_todayLabel · نفس الزحمة للكل' : l.name),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: cMute)),
          ]),
        ),
        GestureDetector(
          onTap: () => setState(() => ov = Ov.shop),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: cPanel,
              borderRadius: BorderRadius.circular(99),
              border: S.vip ? Border.all(color: cGold, width: 2) : null,
            ),
            alignment: Alignment.center,
            child: Text(S.vip ? 'VIP' : 'المتجر',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: S.vip ? cGold : const Color(0xffffffff))),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            S.snd = !S.snd;
            S.save();
            setState(() {});
          },
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: cPanel, borderRadius: BorderRadius.circular(12)),
            child: Text(S.snd ? '🔊' : '🔇', style: const TextStyle(fontSize: 20)),
          ),
        ),
      ]);

  Widget _hud() => Row(children: [
        for (var i = 0; i < g.maxLives; i++)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Shape('heart',
                fill: i < g.lives ? cAcc : const Color(0x00000000),
                edge: i < g.lives ? cAcc : const Color(0xff5d636d),
                size: 26),
          ),
        const Spacer(),
        Text.rich(TextSpan(style: const TextStyle(color: cMute, fontWeight: FontWeight.w800, fontSize: 17), children: [
          const TextSpan(text: 'الوقت '),
          TextSpan(text: clock(g.time), style: const TextStyle(color: Color(0xffffffff))),
          const TextSpan(text: '    باقي '),
          TextSpan(text: ar(g.carsLeft), style: const TextStyle(color: Color(0xffffffff))),
        ])),
      ]);

  Widget _stage() => LayoutBuilder(builder: (context, box) {
        return Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: -16,
            right: -16,
            top: 6,
            bottom: 6,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                g.tap(d.localPosition);
                setState(() => tip = g.level?.n == 1 ? tip : null);
              },
              child: CustomPaint(painter: BoardPainter(g), size: Size.infinite),
            ),
          ),
          if (flash)
            Positioned.fill(
              left: -16,
              right: -16,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: cAcc, width: 4),
                    boxShadow: const [BoxShadow(color: Color(0x55ff4b3e), blurRadius: 60, spreadRadius: -10)],
                  ),
                ),
              ),
            ),
          if (bubble != null)
            Positioned(
              left: bubbleAt.dx.clamp(110.0, math.max(110.0, box.maxWidth + 32 - 110)) - 16,
              top: bubbleAt.dy + 6,
              child: FractionalTranslation(
                translation: const Offset(-.5, -1),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xffffffff),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 20, offset: Offset(0, 8))],
                  ),
                  child: Text(bubble!, style: const TextStyle(color: cInk, fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ),
            ),
          if (tip != null)
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xf20d56b3),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xffffffff), width: 2),
                    ),
                    child: Text(tip!, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ),
            ),
        ]);
      });

  Widget _bar() => Row(children: [
        Expanded(child: Btn.text('إعادة', () => _startLevel(g.level?.daily ?? false), kind: BtnKind.ghost)),
        const SizedBox(width: 12),
        Expanded(
          child: Btn(
            onTap: _hint,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(S.vip ? 'تلميحة' : (_freeHint ? 'تلميحة مجانية' : 'تلميحة بإعلان'), maxLines: 1),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Btn.text('تحدي اليوم', _daily, kind: BtnKind.ghost)),
      ]);

  void _daily() {
    setState(() => ov = Ov.none);
    _startLevel(true);
    if (S.dailyKey == _today) _toast('لعبت تحدي اليوم، نتيجتك الأولى محفوظة');
  }

  Widget _overlay() {
    final dim = ov == Ov.start ? const Color(0x8c101216) : const Color(0xcc101216);
    return ColoredBox(
      color: dim,
      child: Center(
        child: Card2(children: switch (ov) {
          Ov.start => [
              const Center(child: Padding(padding: EdgeInsets.only(top: 6, bottom: 10), child: SignPlate('زحمة', size: 60))),
              const Text('طلّع السيارات من الزحمة وحدة وحدة. كل سيارة تمشي على اتجاه سهمها، وإذا صدمت أحد… بتسمع العلوم.',
                  textAlign: TextAlign.center, style: bodyStyle),
              Btn.text('يلا نبدأ', () {
                setState(() => ov = Ov.none);
                if (g.level?.daily ?? false) _startLevel(false);
              }),
              Btn.text('تحدي اليوم', _daily, kind: BtnKind.ghost),
            ],
          Ov.win => [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == 1 ? 10 : 0, left: 3, right: 3),
                    child: Shape('star',
                        fill: i < stars ? cGold : const Color(0xff3a3f47),
                        edge: i < stars ? const Color(0xffc98f00) : const Color(0xff4a5059),
                        size: i == 1 ? 64 : 54),
                  ),
              ]),
              Text(winTitle, textAlign: TextAlign.center, style: titleStyle),
              Text(winLine, textAlign: TextAlign.center, style: bodyStyle),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(color: cBg, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  for (final s in [(clock(g.time), 'الوقت'), (ar(g.crashes), 'صدمات'), (toNextTitle(S.lvl - 1) == 0 ? 'القمة' : ar(toNextTitle(S.lvl - 1)), toNextTitle(S.lvl - 1) == 0 ? 'وصلت أعلى لقب' : 'مراحل للقب الجاي')])
                    Expanded(
                      child: Column(children: [
                        Text(s.$1, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                        Text(s.$2, style: smallStyle),
                      ]),
                    ),
                ]),
              ),
              Btn.text((g.level?.daily ?? false) ? 'ارجع للمراحل' : 'مرحلة ${ar(S.lvl)}', _next),
              Btn.text('انسخ نتيجتك وشاركها', () {
                Clipboard.setData(ClipboardData(text: _shareText()));
                _toast('انتسخت! الصقها في الواتساب');
              }, kind: BtnKind.ghost),
            ],
          Ov.lose => [
              Text('انصدمت ${ar(g.maxLives)} مرات!', textAlign: TextAlign.center, style: titleStyle),
              Text(loseLine, textAlign: TextAlign.center, style: bodyStyle),
              Btn.text(S.vip ? 'كمّل · قلب زيادة (VIP)' : 'كمّل بإعلان · قلب زيادة', () {
                setState(() => ov = Ov.none);
                _reward(() {
                  g.lives = 1;
                  g.over = false;
                  _toast('رجع لك قلب، ركّز!');
                  setState(() {});
                });
              }, kind: BtnKind.red),
              Btn.text('أعد المرحلة', () {
                setState(() => ov = Ov.none);
                _startLevel(g.level?.daily ?? false);
              }, kind: BtnKind.ghost),
            ],
          Ov.rank => [
              const Text('لقب جديد!', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, color: cGold, fontWeight: FontWeight.w800)),
              const Center(child: Shape('star', fill: cGold, edge: Color(0xffc98f00), size: 96)),
              Text(titleFor(S.lvl - 1), textAlign: TextAlign.center, style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, height: 1.1)),
              Text('خلّصت ${ar(S.lvl - 1)} مرحلة. ${toNextTitle(S.lvl - 1) == 0 ? 'أنت الحين ملك الطريق!' : 'اللقب الجاي: ${titles[titleIndex(S.lvl - 1) + 1]}'}',
                  textAlign: TextAlign.center, style: bodyStyle),
              Btn.text('كمّل', _next),
              Btn.text('انسخ لقبك وشاركه', () {
                Clipboard.setData(ClipboardData(
                    text: 'زحمة 🚗 صرت «${titleFor(S.lvl - 1)}» بعد ${ar(S.lvl - 1)} مرحلة! 👑\nتقدر توصل لي؟'));
                _toast('انتسخت! الصقها في الواتساب');
              }, kind: BtnKind.ghost),
            ],
          Ov.shop => _shop(),
          Ov.offer => [
              const Text('زهقت من الإعلانات؟', textAlign: TextAlign.center, style: titleStyle),
              Text('شيلها للأبد بـ ${Iap.i.price(Pid.noAds, '١٩ ر.س')}، أو صر VIP وخذ تلميحات بلا حد وقلب زيادة.',
                  textAlign: TextAlign.center, style: bodyStyle),
              Btn.text('شوف العروض', () => setState(() => ov = Ov.shop)),
              Btn.text('لا، كمّل اللعب', () => setState(() => ov = Ov.none), kind: BtnKind.ghost),
            ],
          Ov.buy => [
              const Text('شراء تجريبي، ما ينخصم شي', textAlign: TextAlign.center, style: smallStyle),
              Text(_buyTitle(pendingBuy), textAlign: TextAlign.center, style: titleStyle),
              const Text('هذي الشاشة تطلع بس في نسخة التجربة. في المتجر الحقيقي تطلع نافذة الدفع حق أبل أو قوقل.',
                  textAlign: TextAlign.center, style: bodyStyle),
              Btn.text('تأكيد', () {
                final id = pendingBuy;
                setState(() => ov = Ov.shop);
                if (id != null) _grant(id, false);
              }),
              Btn.text('إلغاء', () => setState(() => ov = Ov.shop), kind: BtnKind.ghost),
            ],
          Ov.none => const [],
        }),
      ),
    );
  }

  String _buyTitle(String? id) => switch (id) {
        Pid.noAds => 'بدون إعلانات',
        Pid.vipWeek => 'VIP أسبوعي',
        Pid.vipMonth => 'VIP شهري',
        _ => '',
      };

  List<Widget> _shop() {
    final ownNoAds = S.noAds || S.vip;
    final week = S.vipPlan == 'w';
    Widget item(String title, String desc, Widget action) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: cBg, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                Text(desc, style: const TextStyle(fontSize: 14, color: cMute, height: 1.4)),
              ]),
            ),
            const SizedBox(width: 10),
            action,
          ]),
        );
    Widget plan(bool w) => Expanded(
          child: GestureDetector(
            onTap: () => setState(() => S.vipPlan = w ? 'w' : 'm'),
            child: Container(
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: week == w ? const Color(0x1fffcf33) : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: week == w ? cGold : const Color(0xff4a5059), width: 2),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(w ? 'أسبوعي' : 'شهري', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(w ? Iap.i.price(Pid.vipWeek, '٩ ر.س') : '${Iap.i.price(Pid.vipMonth, '٢٥ ر.س')} · توفّر أكثر',
                    style: const TextStyle(color: cGold, fontSize: 13)),
              ]),
            ),
          ),
        );
    return [
      const Text('المتجر', textAlign: TextAlign.center, style: titleStyle),
      item(
          'بدون إعلانات',
          'تختفي الإعلانات بين المراحل للأبد. التلميحة والقلب بالإعلان يبقون اختياريين.',
          SizedBox(
              width: 96,
              child: Btn.text(S.vip ? 'ضمن VIP' : (S.noAds ? 'مفعّل' : Iap.i.price(Pid.noAds, '١٩ ر.س')),
                  ownNoAds ? null : () => _buy(Pid.noAds),
                  kind: BtnKind.gold))),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: cBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: cGold, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Text('VIP زحمة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(color: cGold, borderRadius: BorderRadius.circular(6)),
              child: const Text('الأفضل', style: TextStyle(color: cInk, fontWeight: FontWeight.w900, fontSize: 13)),
            ),
          ]),
          const SizedBox(height: 6),
          for (final p in const [
            'بدون أي إعلان، حتى التلميحة والقلب يجونك فوراً',
            'تلميحات بلا حد بدون إعلانات',
            'لقب VIP ذهبي',
            'قلب رابع في كل مرحلة',
            'الوايت الذهبي في الشوارع',
          ])
            Text('•  $p', style: const TextStyle(fontSize: 15, color: Color(0xffdde2e8), height: 1.7)),
          const SizedBox(height: 10),
          Row(children: [plan(true), const SizedBox(width: 8), plan(false)]),
          const SizedBox(height: 10),
          Btn.text(S.vip ? 'أنت VIP' : (week ? 'اشترك أسبوعي' : 'اشترك شهري'), S.vip ? null : () => _buy(week ? Pid.vipWeek : Pid.vipMonth),
              kind: BtnKind.gold),
        ]),
      ),
      const Text('الاشتراك يتجدد تلقائياً، وتقدر تلغيه في أي وقت من إعدادات المتجر في جوالك.',
          textAlign: TextAlign.center, style: smallStyle),
      Btn.text('رجوع للعبة', () => setState(() => ov = Ov.none), kind: BtnKind.ghost),
      Wrap(alignment: WrapAlignment.center, children: [
        GestureDetector(
          onTap: () async {
            await Iap.i.restore();
            _toast(S.vip || S.noAds ? 'مشترياتك مفعّلة' : 'دوّرنا على مشترياتك السابقة');
          },
          child: const Padding(
              padding: EdgeInsets.all(8),
              child: Text('استرجاع المشتريات', style: TextStyle(color: cMute, decoration: TextDecoration.underline))),
        ),
        if (kDebugMode)
          GestureDetector(
            onTap: () {
              S.noAds = false;
              S.vipUntil = 0;
              S.vipDay = 0;
              S.save();
              setState(() {});
              _toast('رجعت مثل لاعب جديد');
            },
            child: const Padding(
                padding: EdgeInsets.all(8),
                child: Text('صفّر المشتريات (للتجربة)', style: TextStyle(color: cMute, decoration: TextDecoration.underline))),
          ),
      ]),
    ];
  }
}
