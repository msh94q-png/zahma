import 'dart:math' as math;

import 'package:flutter/widgets.dart';

const cBg = Color(0xff22252a);
const cPanel = Color(0xff2e3238);
const cPlate = Color(0xff0d56b3);
const cAcc = Color(0xffff4b3e);
const cGold = Color(0xffffcf33);
const cMute = Color(0xffb9c0ca);
const cInk = Color(0xff16181c);

const _ar = '٠١٢٣٤٥٦٧٨٩';
String ar(Object n) => n.toString().replaceAllMapped(RegExp(r'\d'), (m) => _ar[int.parse(m[0]!)]);
String clock(double s) {
  final t = s.floor();
  return ar('${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}');
}

/// Blue road-sign plate with a white border.
class SignPlate extends StatelessWidget {
  final String text;
  final double size;
  const SignPlate(this.text, {super.key, this.size = 24});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * .55, vertical: size * .05),
        decoration: BoxDecoration(
          color: cPlate,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xffffffff), width: 3),
          boxShadow: const [
            BoxShadow(color: cPlate, spreadRadius: 3),
            BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 6)),
          ],
        ),
        child: Text(text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1.3)),
      );
}

enum BtnKind { plate, ghost, red, gold }

class Btn extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BtnKind kind;
  final double height;
  const Btn({super.key, required this.child, this.onTap, this.kind = BtnKind.plate, this.height = 52});
  factory Btn.text(String t, VoidCallback? onTap, {BtnKind kind = BtnKind.plate, Key? key}) =>
      Btn(key: key, onTap: onTap, kind: kind, child: Text(t, textAlign: TextAlign.center));
  @override
  State<Btn> createState() => _BtnState();
}

class _BtnState extends State<Btn> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    final bg = switch (k) {
      BtnKind.plate => cPlate,
      BtnKind.red => cAcc,
      BtnKind.gold => cGold,
      BtnKind.ghost => const Color(0x00000000),
    };
    final disabled = widget.onTap == null;
    return Semantics(
      button: true,
      enabled: !disabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          transform: Matrix4.translationValues(0, _down ? 2 : 0, 0),
          constraints: BoxConstraints(minHeight: widget.height),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: disabled ? const Color(0xff3a3f47) : bg,
            borderRadius: BorderRadius.circular(12),
            border: k == BtnKind.gold
                ? null
                : Border.all(color: k == BtnKind.ghost ? const Color(0xff5d636d) : const Color(0xffffffff), width: 3),
            boxShadow: (k == BtnKind.plate || k == BtnKind.red) ? [BoxShadow(color: bg, spreadRadius: 3)] : null,
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: disabled ? cMute : (k == BtnKind.gold ? cInk : const Color(0xffffffff))),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class Shape extends StatelessWidget {
  final String kind; // heart, star, coin
  final Color fill;
  final Color? edge;
  final double size;
  const Shape(this.kind, {super.key, required this.fill, this.edge, this.size = 24});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _ShapePainter(kind, fill, edge));
}

class _ShapePainter extends CustomPainter {
  final String kind;
  final Color fill;
  final Color? edge;
  _ShapePainter(this.kind, this.fill, this.edge);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 24);
    final p = Path();
    if (kind == 'heart') {
      p
        ..moveTo(12, 21)
        ..cubicTo(12, 21, 2, 14.5, 2, 8.5)
        ..cubicTo(2, 5.4, 4.4, 3.5, 7, 3.5)
        ..cubicTo(9, 3.5, 10.8, 4.6, 12, 6.5)
        ..cubicTo(13.2, 4.6, 15, 3.5, 17, 3.5)
        ..cubicTo(19.6, 3.5, 22, 5.4, 22, 8.5)
        ..cubicTo(22, 14.5, 12, 21, 12, 21)
        ..close();
    } else if (kind == 'star') {
      for (var i = 0; i < 10; i++) {
        final r = i.isEven ? 10.5 : 4.6, a = -math.pi / 2 + i * math.pi / 5;
        final x = 12 + math.cos(a) * r, y = 12.6 + math.sin(a) * r;
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      p.close();
    } else {
      c.drawCircle(const Offset(12, 12), 10, Paint()..color = fill);
      c.drawCircle(
          const Offset(12, 12),
          6.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xffc98f00));
      return;
    }
    c.drawPath(p, Paint()..color = fill);
    if (edge != null) {
      c.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeJoin = StrokeJoin.round
            ..color = edge!);
    }
  }

  @override
  bool shouldRepaint(covariant _ShapePainter o) => o.fill != fill || o.edge != edge || o.kind != kind;
}

/// Rounded panel used for every pop-up.
class Card2 extends StatelessWidget {
  final List<Widget> children;
  const Card2({super.key, required this.children});
  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
          decoration: BoxDecoration(
            color: cPanel,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 50, offset: Offset(0, 20))],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  children[i],
                ]
              ],
            ),
          ),
        ),
      );
}

const titleStyle = TextStyle(fontSize: 32, fontWeight: FontWeight.w900, height: 1.15);
const bodyStyle = TextStyle(fontSize: 17, color: Color(0xffdde2e8), height: 1.5);
const smallStyle = TextStyle(fontSize: 13, color: cMute, height: 1.4);
