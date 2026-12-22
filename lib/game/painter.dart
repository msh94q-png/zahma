import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'game.dart';
import 'level.dart';

Color shade(int hex, double p) {
  final t = p < 0 ? 0 : 255, a = p.abs();
  int f(int v) => ((t - v) * a + v).round();
  return Color.fromARGB(255, f((hex >> 16) & 255), f((hex >> 8) & 255), f(hex & 255));
}

class BoardPainter extends CustomPainter {
  final Game g;
  final _rnd = math.Random();
  BoardPainter(this.g) : super(repaint: g);

  late Canvas c;
  double get cs => g.cs;
  final Paint _p = Paint()..isAntiAlias = true;

  Paint fill(Color col) => _p
    ..shader = null
    ..style = PaintingStyle.fill
    ..color = col;
  Paint grad(ui.Gradient gr) => _p
    ..style = PaintingStyle.fill
    ..color = const Color(0xffffffff)
    ..shader = gr;
  Paint stroke(Color col, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..color = col
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void rr(double x, double y, double w, double h, double r, Paint p) {
    r = math.min(r, math.min(w / 2, h / 2)).abs();
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);
  }

  void trap(double y0, double y1, double w0, double w1, Paint p) {
    c.drawPath(
        Path()
          ..moveTo(-w0 / 2, y0)
          ..lineTo(w0 / 2, y0)
          ..lineTo(w1 / 2, y1)
          ..lineTo(-w1 / 2, y1)
          ..close(),
        p);
  }

  void oval(double x, double y, double rx, double ry, Paint p) =>
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), p);

  ui.Gradient bodyGrad(int col, double w) => ui.Gradient.linear(
      Offset(-w / 2, 0), Offset(w / 2, 0), [shade(col, .28), Color(col), shade(col, -.3)], [0, .45, 1]);
  ui.Gradient glass(double y0, double y1) =>
      ui.Gradient.linear(Offset(0, y0), Offset(0, y1), const [Color(0xff4d6a82), Color(0xff17212b)]);

  void dashedRRect(RRect r, Paint p, double on, double offLen) {
    final path = Path()..addRRect(r);
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        c.drawPath(m.extractPath(d, math.min(d + on, m.length)), p);
        d += on + offLen;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    c = canvas;
    canvas.clipRect(Offset.zero & size); // keep palms and props off the header and buttons
    g.layout(size);
    final l = g.level;
    if (l == null) {
      c.drawRect(Offset.zero & size, fill(const Color(0xff22252a)));
      return;
    }
    final t = l.theme, ox = g.ox, oy = g.oy, b = g.board;
    c.drawRect(Offset.zero & size, fill(t.ground));
    dashedRRect(RRect.fromRectAndRadius(Rect.fromLTWH(ox - cs * .5, oy - cs * .5, b + cs, b + cs), Radius.circular(cs * .45)),
        stroke(t.ring, 2)..strokeCap = StrokeCap.butt, cs * .28, cs * .24);
    for (final d in l.deco) {
      final x = ox + b / 2 + d.u * cs, y = oy + b / 2 + d.v * cs;
      if (x < -cs * 2 || y < -cs * 2 || x > size.width + cs * 2 || y > size.height + cs * 2) continue;
      _deco(d.k, x, y, cs * d.s, d.r, t);
    }
    final k = cs * .16;
    rr(ox - k, oy - k, b + 2 * k, b + 2 * k, cs * .26, fill(t.ca));
    dashedRRect(RRect.fromRectAndRadius(Rect.fromLTWH(ox - k / 2, oy - k / 2, b + k, b + k), Radius.circular(cs * .2)),
        stroke(t.cb, k)..strokeCap = StrokeCap.butt, cs * .3, cs * .3);
    rr(ox, oy, b, b, cs * .14, fill(t.board));
    final lp = stroke(t.line, 1);
    for (var i = 1; i < l.size; i++) {
      c.drawLine(Offset(ox + i * cs, oy + 4), Offset(ox + i * cs, oy + b - 4), lp);
      c.drawLine(Offset(ox + 4, oy + i * cs), Offset(ox + b - 4, oy + i * cs), lp);
    }
    for (final car in l.cars) {
      if (car.onBoard) _car(car, t);
    }
    for (final car in l.cars) {
      if (car.st == CarState.exit) _car(car, t);
    }
    if (t.rain) _rain(size);
    for (final p in g.parts) {
      final f = p.l / p.m;
      if (p.k == 's') {
        c.drawCircle(Offset(p.x, p.y), p.s * (1 + (1 - f) * 2), fill(Color.fromRGBO(200, 205, 212, f * .35)));
      } else if (p.k == 'p') {
        c.drawLine(Offset(p.x, p.y), Offset(p.x - p.vx * .04, p.y - p.vy * .04), stroke(p.c.withValues(alpha: f), 2.5));
      } else {
        c.save();
        c.translate(p.x, p.y);
        c.rotate(p.r);
        c.drawRect(Rect.fromCenter(center: Offset.zero, width: p.s, height: p.s / 2), fill(p.c.withValues(alpha: math.min(1, f * 2))));
        c.restore();
      }
    }
  }

  void _rain(Size s) {
    final p = stroke(const Color(0x59c8dcff), 1.3)..strokeCap = StrokeCap.butt;
    final ms = g.now * 1000;
    for (var i = 0; i < 80; i++) {
      final x = ((i * 137.5) % s.width + ms * .08) % s.width, y = ((i * 89.7) % s.height + ms * .7) % s.height;
      c.drawLine(Offset(x, y), Offset(x - 3, y + 12), p);
    }
  }

  // ---------------- cars ----------------
  void _car(Car car, MapTheme t) {
    var p = g.pos(car);
    if (car.shk > 0) {
      p = p.translate((_rnd.nextDouble() - .5) * car.shk * cs * .14, (_rnd.nextDouble() - .5) * car.shk * cs * .14);
    }
    final L = car.len * cs - cs * .18, W = cs * .72, a = car.dir * math.pi / 2;
    c.save();
    c.translate(p.dx + cs * .06, p.dy + cs * .09);
    c.rotate(a);
    rr(-W / 2, -L / 2, W, L, W * .3, fill(const Color(0x66000000)));
    c.restore();
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(a);
    if (t.night) {
      final gr = ui.Gradient.linear(Offset(0, -L / 2), Offset(0, -L / 2 - cs * 1.3), const [Color(0x59fff0b4), Color(0x00fff0b4)]);
      c.drawPath(
          Path()
            ..moveTo(-W * .42, -L / 2)
            ..lineTo(W * .42, -L / 2)
            ..lineTo(W * .9, -L / 2 - cs * 1.3)
            ..lineTo(-W * .9, -L / 2 - cs * 1.3)
            ..close(),
          grad(gr));
    }
    if (car.hint > 0) {
      final al = .55 + .45 * math.sin(g.now * 10);
      rr(-W / 2 - 7, -L / 2 - 7, W + 14, L + 14, W * .4, stroke(Color.fromRGBO(255, 207, 51, al), 4));
    }
    switch (car.type) {
      case 'suv':
        _suv(car, L, W);
      case 'pickup':
        _pickup(car, L, W);
      case 'sports':
        _sports(car, L, W);
      case 'van':
        _van(car, L, W);
      case 'taxi':
        _sedan(car, L, W);
        rr(-W * .24, -L / 2 + L * .47, W * .48, L * .1, 3, fill(const Color(0xffef8a1f)));
        rr(-W * .16, -L / 2 + L * .5, W * .32, L * .04, 2, fill(const Color(0xff16181c)));
      case 'police':
        _sedan(car, L, W);
        rr(-W / 2, -L / 2 + L * .42, W * .12, L * .28, 2, fill(const Color(0xff16407a)));
        rr(W * .38, -L / 2 + L * .42, W * .12, L * .28, 2, fill(const Color(0xff16407a)));
        _beacon(W, -L / 2 + L * .5, 0xffff3b30, 0xff2f7de1);
      case 'ambulance':
        _van(car, L, W);
        rr(-W * .07, -L / 2 + L * .5, W * .14, L * .26, 2, fill(const Color(0xffe0262c)));
        rr(-W * .24, -L / 2 + L * .58, W * .48, L * .09, 2, fill(const Color(0xffe0262c)));
        rr(-W / 2, -L / 2 + L * .86, W, L * .04, 1, fill(const Color(0xffef8a1f)));
        _beacon(W, -L / 2 + L * .22, 0xffff3b30, 0xffff3b30);
      case 'bus':
        _bus(car, L, W);
      case 'tank':
        _tank(car, L, W);
      case 'truck':
        _truck(car, L, W);
      case 'camel':
        _camel(car, L, W);
      default:
        _sedan(car, L, W);
    }
    final ay = switch (car.type) {
      'pickup' => -L * .06,
      'bus' => -L * .2,
      'camel' => -L * .38,
      'sports' => L * .02,
      _ => car.len == 3 ? L * .12 : L * .08,
    };
    _arrow(W, ay);
    c.restore();
  }

  void _lights(double t, double L, double W) {
    final h = math.max(3.0, L * .045);
    rr(-W * .44, t + L * .012, W * .24, h, 2, fill(const Color(0xfffff6cc)));
    rr(W * .2, t + L * .012, W * .24, h, 2, fill(const Color(0xfffff6cc)));
    final h2 = math.max(3.0, L * .035);
    rr(-W * .44, t + L - h2 - L * .01, W * .2, h2, 2, fill(const Color(0xffff3b30)));
    rr(W * .24, t + L - h2 - L * .01, W * .2, h2, 2, fill(const Color(0xffff3b30)));
  }

  void _beacon(double W, double y, int a, int b) {
    final on = (g.now * 1000 / 180).floor().isEven;
    rr(-W * .36, y, W * .34, W * .16, 3, fill(on ? Color(a) : shade(a, -.5)));
    rr(W * .02, y, W * .34, W * .16, 3, fill(on ? shade(b, -.5) : Color(b)));
  }

  void _mirrors(int col, double t, double L, double W, double at) {
    final p = fill(shade(col, -.35));
    rr(-W / 2 - W * .09, t + L * at, W * .13, W * .11, 2, p);
    rr(W / 2 - W * .04, t + L * at, W * .13, W * .11, 2, p);
  }

  void _arrow(double W, double y) {
    final s = W * .2;
    c.drawCircle(Offset(0, y), W * .27, fill(const Color(0x8c0a0c10)));
    c.drawPath(
        Path()
          ..moveTo(-s, y + s * .45)
          ..lineTo(0, y - s * .55)
          ..lineTo(s, y + s * .45),
        stroke(const Color(0xffffffff), math.max(2, W * .08)));
  }

  void _sedan(Car car, double L, double W) {
    final t = -L / 2;
    rr(-W / 2, t, W, L, W * .34, grad(bodyGrad(car.color, W)));
    _mirrors(car.color, t, L, W, .3);
    trap(t + L * .24, t + L * .4, W * .8, W * .66, grad(glass(t + L * .24, t + L * .4)));
    rr(-W * .33, t + L * .41, W * .66, L * .29, W * .12, fill(shade(car.color, .12)));
    trap(t + L * .71, t + L * .82, W * .66, W * .76, grad(glass(t + L * .82, t + L * .71)));
    _lights(t, L, W);
  }

  void _suv(Car car, double L, double W) {
    final t = -L / 2;
    rr(-W / 2, t, W, L, W * .2, grad(bodyGrad(car.color, W)));
    _mirrors(car.color, t, L, W, .27);
    trap(t + L * .2, t + L * .33, W * .84, W * .74, grad(glass(t + L * .2, t + L * .33)));
    rr(-W * .37, t + L * .34, W * .74, L * .56, W * .1, fill(shade(car.color, .1)));
    final p = stroke(shade(car.color, -.45), math.max(1.5, W * .04));
    c.drawLine(Offset(-W * .28, t + L * .4), Offset(-W * .28, t + L * .84), p);
    c.drawLine(Offset(W * .28, t + L * .4), Offset(W * .28, t + L * .84), p);
    _lights(t, L, W);
  }

  void _pickup(Car car, double L, double W) {
    final t = -L / 2;
    rr(-W / 2, t, W, L, W * .22, grad(bodyGrad(car.color, W)));
    trap(t + L * .2, t + L * .34, W * .82, W * .72, grad(glass(t + L * .2, t + L * .34)));
    rr(-W * .36, t + L * .35, W * .72, L * .18, W * .08, fill(shade(car.color, .12)));
    rr(-W * .32, t + L * .53, W * .64, L * .03, 2, fill(const Color(0xff1d262f)));
    rr(-W * .4, t + L * .6, W * .8, L * .36, W * .06, fill(shade(car.color, -.4)));
    final p = stroke(shade(car.color, -.55), 1.5)..strokeCap = StrokeCap.butt;
    for (var i = 1; i < 4; i++) {
      final y = t + L * (.6 + .09 * i);
      c.drawLine(Offset(-W * .36, y), Offset(W * .36, y), p);
    }
    _lights(t, L, W);
  }

  void _sports(Car car, double L, double W) {
    final t = -L / 2, w = W * 1.04;
    rr(-w / 2, t, w, L, w * .42, grad(bodyGrad(car.color, w)));
    rr(-W * .16, t + L * .02, W * .1, L * .96, 2, fill(const Color(0xd9ffffff)));
    rr(W * .06, t + L * .02, W * .1, L * .96, 2, fill(const Color(0xd9ffffff)));
    trap(t + L * .3, t + L * .44, W * .7, W * .58, grad(glass(t + L * .3, t + L * .44)));
    trap(t + L * .58, t + L * .68, W * .58, W * .66, grad(glass(t + L * .66, t + L * .58)));
    rr(-w * .52, t + L * .9, w * 1.04, L * .06, 2, fill(const Color(0xff16181c)));
    _lights(t, L, W);
  }

  void _van(Car car, double L, double W) {
    final t = -L / 2;
    rr(-W / 2, t, W, L, W * .16, grad(bodyGrad(car.color, W)));
    trap(t + L * .08, t + L * .2, W * .86, W * .8, grad(glass(t + L * .08, t + L * .2)));
    rr(-W * .4, t + L * .22, W * .8, L * .72, W * .08, fill(shade(car.color, .14)));
    final p = stroke(shade(car.color, -.3), 1.5)..strokeCap = StrokeCap.butt;
    for (var i = 1; i < 5; i++) {
      final y = t + L * (.22 + .144 * i);
      c.drawLine(Offset(-W * .34, y), Offset(W * .34, y), p);
    }
    _lights(t, L, W);
  }

  void _bus(Car car, double L, double W) {
    final t = -L / 2;
    rr(-W / 2, t, W, L, W * .16, grad(bodyGrad(car.color, W)));
    rr(-W * .42, t + L * .02, W * .84, L * .07, 3, grad(glass(t, t + L * .08)));
    final win = fill(const Color(0xff1d262f));
    for (var i = 0; i < 6; i++) {
      final y = t + L * (.14 + i * .135);
      rr(-W * .47, y, W * .1, L * .1, 2, win);
      rr(W * .37, y, W * .1, L * .1, 2, win);
    }
    rr(-W * .3, t + L * .13, W * .6, L * .8, W * .08, fill(shade(car.color, .3)));
    rr(-W * .14, t + L * .66, W * .28, L * .1, 2, fill(const Color(0xffeef0f2)));
    _lights(t, L, W);
  }

  void _cab(Car car, double L, double W, double t) {
    rr(-W * .44, t + L * .05, W * .88, L * .93, W * .1, fill(const Color(0xff2a2d33)));
    rr(-W / 2, t, W, L * .26, W * .18, grad(bodyGrad(car.gold ? 0xffd9a514 : car.color, W)));
    trap(t + L * .04, t + L * .11, W * .82, W * .74, grad(glass(t + L * .04, t + L * .1)));
  }

  void _tank(Car car, double L, double W) {
    final t = -L / 2;
    _cab(car, L, W, t);
    final gc = car.gold
        ? const [Color(0xffa8790a), Color(0xffffe58a), Color(0xff94680a)]
        : const [Color(0xff7e858d), Color(0xffeef2f5), Color(0xff6b727a)];
    rr(-W * .47, t + L * .31, W * .94, L * .68, W * .36, grad(ui.Gradient.linear(Offset(-W / 2, 0), Offset(W / 2, 0), gc, [0, .35, 1])));
    final p = stroke(const Color(0x993c424a), 2)..strokeCap = StrokeCap.butt;
    for (var i = 1; i < 4; i++) {
      final y = t + L * (.31 + .17 * i);
      c.drawLine(Offset(-W * .47, y), Offset(W * .47, y), p);
    }
    c.drawCircle(Offset(0, t + L * .4), W * .1, fill(const Color(0xff5b636c)));
    _lights(t, L, W);
  }

  void _truck(Car car, double L, double W) {
    final t = -L / 2;
    _cab(car, L, W, t);
    rr(-W * .5, t + L * .3, W, L * .7, W * .06,
        grad(ui.Gradient.linear(Offset(-W / 2, 0), Offset(W / 2, 0), const [Color(0xffffffff), Color(0xffb8bec6)])));
    final p = stroke(const Color(0x1f000000), 1.5)..strokeCap = StrokeCap.butt;
    for (var i = 1; i < 10; i++) {
      final y = t + L * (.3 + .07 * i);
      c.drawLine(Offset(-W * .5, y), Offset(W * .5, y), p);
    }
    rr(-W * .08, t + L * .33, W * .16, L * .64, 2, fill(Color(car.color)));
    _lights(t, L, W);
  }

  void _camel(Car car, double L, double W) {
    final t = -L / 2;
    _cab(car, L, W, t);
    rr(-W * .5, t + L * .28, W, L * .72, W * .06, fill(const Color(0xff7a5a32)));
    c.drawRect(Rect.fromLTWH(-W * .46, t + L * .3, W * .92, L * .68), stroke(const Color(0xff5a4024), 2));
    for (final k in const [.42, .74]) {
      final y = t + L * k;
      oval(0, y, W * .26, L * .12, fill(const Color(0xffc49a5a)));
      c.drawCircle(Offset(0, y + L * .01), W * .15, fill(const Color(0xffa87c42)));
      oval(0, y - L * .14, W * .07, L * .05, fill(const Color(0xffc49a5a)));
      oval(0, y - L * .2, W * .09, L * .035, fill(const Color(0xffc49a5a)));
    }
    _lights(t, L, W);
  }

  // ---------------- scenery ----------------
  void _deco(String k, double x, double y, double s, double r, MapTheme t) {
    switch (k) {
      case 'palm':
        _palm(x, y, s * 1.1);
      case 'shrub':
        final col = Color(t.title == 'البر' ? 0xff7d8a3c : 0xff2f7a45);
        for (var i = 0; i < 4; i++) {
          c.drawCircle(Offset(x + math.cos(r + i * 1.7) * s * .35, y + math.sin(r + i * 1.7) * s * .35), s * .38, fill(col));
        }
      case 'dune':
        c.save();
        c.translate(x, y);
        c.rotate(r);
        oval(s * .25, s * .15, s * 2.2, s, fill(const Color(0xffc4955a)));
        oval(0, 0, s * 2.1, s * .9, fill(const Color(0xffe6c48f)));
        c.restore();
      case 'rock':
        oval(x + s * .15, y + s * .2, s * .6, s * .4, fill(const Color(0x2e000000)));
        oval(x, y, s * .55, s * .4, fill(const Color(0xff9c8f80)));
        oval(x - s * .12, y - s * .1, s * .3, s * .2, fill(const Color(0xffb8ad9f)));
      case 'wave':
        final o = math.sin(g.now * 1.5 + r * 3) * s * .3;
        c.drawPath(
            Path()
              ..moveTo(x - s * 1.2 + o, y)
              ..quadraticBezierTo(x - s * .6 + o, y - s * .35, x + o, y)
              ..quadraticBezierTo(x + s * .6 + o, y + s * .35, x + s * 1.2 + o, y),
            stroke(const Color(0x59ffffff), 2));
      case 'boat':
        c.save();
        c.translate(x, y + math.sin(g.now * 2 + r) * 2);
        c.rotate(r);
        oval(3, 4, s * .5, s * 1.3, fill(const Color(0x33000000)));
        c.drawPath(
            Path()
              ..moveTo(0, -s * 1.4)
              ..quadraticBezierTo(s * .6, -s * .2, s * .45, s * 1.1)
              ..lineTo(-s * .45, s * 1.1)
              ..quadraticBezierTo(-s * .6, -s * .2, 0, -s * 1.4),
            fill(const Color(0xffffffff)));
        rr(-s * .28, -s * .2, s * .56, s, s * .1, fill(const Color(0xffc9a56b)));
        c.restore();
      case 'pillar':
        final p = s * 1.2;
        c.drawRect(Rect.fromLTWH(x - p / 2 + 4, y - p / 2 + 6, p, p), fill(const Color(0x40000000)));
        c.drawRect(Rect.fromLTWH(x - p / 2, y - p / 2, p, p), fill(const Color(0xff8a8f97)));
        c.drawRect(Rect.fromLTWH(x - p / 2, y - p / 2, p, p * .12), fill(const Color(0xffffd23f)));
      case 'parrow':
        c.save();
        c.translate(x, y);
        c.rotate((r / 1.57).round() * 1.57);
        c.drawPath(
            Path()
              ..moveTo(0, -s)
              ..lineTo(s * .6, -s * .2)
              ..lineTo(s * .2, -s * .2)
              ..lineTo(s * .2, s)
              ..lineTo(-s * .2, s)
              ..lineTo(-s * .2, -s * .2)
              ..lineTo(-s * .6, -s * .2)
              ..close(),
            fill(const Color(0x73ffd23f)));
        c.restore();
      case 'lamp':
        c.drawCircle(Offset(x, y), s * 2.6,
            grad(ui.Gradient.radial(Offset(x, y), s * 2.6, const [Color(0x66ffd678), Color(0x00ffd678)])));
        c.drawCircle(Offset(x, y), s * .18, fill(const Color(0xffffe9a8)));
      case 'roof':
        final w = s * 2.6, h = s * 2;
        c.drawRect(Rect.fromLTWH(x - w / 2 + 6, y - h / 2 + 8, w, h), fill(const Color(0x59000000)));
        c.drawRect(Rect.fromLTWH(x - w / 2, y - h / 2, w, h), fill(const Color(0xff1f2638)));
        c.drawRect(Rect.fromLTWH(x - w / 2, y - h / 2, w, h), stroke(const Color(0xff323b52), 3));
        c.drawRect(Rect.fromLTWH(x - w * .3, y - h * .25, s * .45, s * .45), fill(const Color(0xff4a5470)));
        c.drawRect(Rect.fromLTWH(x + w * .08, y, s * .45, s * .45), fill(const Color(0xff4a5470)));
        if (r > 3) c.drawRect(Rect.fromLTWH(x - w * .05, y - h * .35, s * .2, s * .2), fill(const Color(0xb3ffd678)));
      case 'puddle':
        c.save();
        c.translate(x, y);
        c.rotate(r);
        oval(0, 0, s * 1.6, s * .8, fill(const Color(0x4078a0c8)));
        c.drawArc(Rect.fromCenter(center: Offset(-s * .3, -s * .15), width: s * 1.4, height: s * .5), 3.6, 2, false,
            stroke(const Color(0x59c8e1ff), 1.5));
        c.restore();
    }
  }

  void _palm(double x, double y, double s) {
    c.save();
    c.translate(x, y);
    oval(s * .15, s * .22, s, s * .9, fill(const Color(0x4d000000)));
    for (var i = 0; i < 8; i++) {
      c.rotate(math.pi / 4);
      c.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(s * .5, -s * .38, s, -s * .05)
            ..quadraticBezierTo(s * .5, s * .12, 0, 0),
          fill(Color(i.isOdd ? 0xff2f8a4b : 0xff3fa45c)));
    }
    c.drawCircle(Offset.zero, s * .13, fill(const Color(0xff7a5a32)));
    c.restore();
  }

  @override
  bool shouldRepaint(covariant BoardPainter oldDelegate) => oldDelegate.g != g;
}
