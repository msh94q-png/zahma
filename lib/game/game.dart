import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'level.dart';

class Particle {
  double x, y, vx, vy, l, m, s, r;
  final String k;
  final Color c;
  Particle(this.k, this.x, this.y, this.vx, this.vy, this.l, {this.s = 4, this.r = 0, this.c = const Color(0xffffffff)})
      : m = l;
}

/// Board state, rules and animation. Drawing lives in painter.dart.
class Game extends ChangeNotifier {
  final _rnd = math.Random();
  Level? level;
  int lives = 3, maxLives = 3, crashes = 0;
  final log = <bool>[];
  double time = 0, now = 0;
  bool started = false, over = false;
  final parts = <Particle>[];

  Size size = Size.zero;
  double cs = 40, board = 0, ox = 0, oy = 0;

  void Function(Car car, Car blocker)? onCrash;
  VoidCallback? onWin, onLose, onExit;

  int get carsLeft => level?.cars.where((c) => c.onBoard).length ?? 0;

  void start(Level l, int lifeCount) {
    level = l;
    lives = maxLives = lifeCount;
    crashes = 0;
    log.clear();
    time = 0;
    started = false;
    over = false;
    parts.clear();
    size = Size.zero;
    notifyListeners();
  }

  void layout(Size s) {
    if (s == size) return;
    size = s;
    final n = level?.size ?? 6;
    cs = math.max(20, math.min((s.width - 20) / (n + 1.3), (s.height - 20) / (n + 1.3)).floorToDouble());
    board = cs * n;
    ox = (s.width - board) / 2;
    oy = (s.height - board) / 2;
  }

  List<List<int>> grid() {
    final l = level!;
    final g = List.generate(l.size, (_) => List.filled(l.size, -1));
    for (final c in l.cars) {
      if (!c.onBoard) continue;
      for (final p in c.cells) {
        g[p[1]][p[0]] = c.id;
      }
    }
    return g;
  }

  Offset pos(Car c) {
    final w = (c.horiz ? c.len : 1) * cs, h = (c.horiz ? 1 : c.len) * cs;
    final d = dirs[c.dir];
    return Offset(ox + c.x * cs + w / 2 + d[0] * c.off, oy + c.y * cs + h / 2 + d[1] * c.off);
  }

  Car? clearCar() {
    final l = level;
    if (l == null) return null;
    final g = grid();
    for (final c in l.cars) {
      if (c.st == CarState.idle && c.path(l.size).every((p) => g[p[1]][p[0]] < 0)) return c;
    }
    return null;
  }

  void tap(Offset p) {
    final l = level;
    if (l == null || over || lives <= 0) return;
    final gx = ((p.dx - ox) / cs).floor(), gy = ((p.dy - oy) / cs).floor();
    if (gx < 0 || gy < 0 || gx >= l.size || gy >= l.size) return;
    final g = grid();
    final id = g[gy][gx];
    if (id < 0) return;
    final c = l.cars[id];
    if (c.st != CarState.idle) return;
    started = true;
    var gap = 0, blk = -1;
    for (final q in c.path(l.size)) {
      if (g[q[1]][q[0]] >= 0) {
        blk = g[q[1]][q[0]];
        break;
      }
      gap++;
    }
    c.hint = 0;
    c.ta = now;
    if (blk < 0) {
      c.st = CarState.exit;
      c.v = cs * 5;
      log.add(true);
      _smoke(c);
      onExit?.call();
    } else {
      c.st = CarState.bump;
      c.gap = gap;
      c.blk = blk;
      c.hit = false;
      log.add(false);
    }
  }

  void _smoke(Car c) {
    final p = pos(c), d = dirs[c.dir], half = c.len * cs / 2;
    for (var i = 0; i < 6; i++) {
      parts.add(Particle('s', p.dx - d[0] * half + (_rnd.nextDouble() - .5) * cs * .3, p.dy - d[1] * half + (_rnd.nextDouble() - .5) * cs * .3,
          -d[0] * 20 + (_rnd.nextDouble() - .5) * 30, -d[1] * 20 + (_rnd.nextDouble() - .5) * 30, .7, s: cs * .12));
    }
  }

  void _crash(Car c) {
    final l = level!;
    final b = l.cars[c.blk];
    b.shk = 1;
    c.shk = .6;
    lives--;
    crashes++;
    final p = pos(c), d = dirs[c.dir], half = c.len * cs / 2;
    for (var i = 0; i < 16; i++) {
      final a = _rnd.nextDouble() * math.pi * 2, v = 80 + _rnd.nextDouble() * 220;
      parts.add(Particle('p', p.dx + d[0] * half, p.dy + d[1] * half, math.cos(a) * v, math.sin(a) * v, .45,
          c: _rnd.nextBool() ? const Color(0xffffd23f) : const Color(0xffffffff)));
    }
    onCrash?.call(c, b);
  }

  void confetti() {
    const cols = [Color(0xffff4b3e), Color(0xffffcf33), Color(0xff2f7de1), Color(0xffffffff), Color(0xff13848a)];
    for (var i = 0; i < 90; i++) {
      parts.add(Particle('c', _rnd.nextDouble() * size.width, -20 - _rnd.nextDouble() * size.height * .4, (_rnd.nextDouble() - .5) * 60,
          80 + _rnd.nextDouble() * 120, 2.6,
          c: cols[i % 5], r: _rnd.nextDouble() * 6, s: 5 + _rnd.nextDouble() * 5));
    }
  }

  /// Colourful bursts in the sky, for a new title.
  void fireworks() {
    const cols = [Color(0xffffcf33), Color(0xffff4b3e), Color(0xff4fc3ff), Color(0xffffffff), Color(0xff7dff9a)];
    for (var b = 0; b < 3; b++) {
      final x = size.width * (.2 + _rnd.nextDouble() * .6), y = size.height * (.15 + _rnd.nextDouble() * .4);
      final col = cols[_rnd.nextInt(cols.length)];
      for (var i = 0; i < 36; i++) {
        final a = i / 36 * math.pi * 2, v = 120 + _rnd.nextDouble() * 160;
        parts.add(Particle('p', x, y, math.cos(a) * v, math.sin(a) * v, .9 + _rnd.nextDouble() * .4, c: col));
      }
    }
  }

  void tick(double dt, double t) {
    now = t;
    final l = level;
    if (l != null) {
      if (started && !over) time += dt;
      for (final c in l.cars) {
        if (c.st == CarState.exit) {
          c.v += cs * 30 * dt;
          c.off += c.v * dt;
          if (_rnd.nextDouble() < .25) {
            final p = pos(c), d = dirs[c.dir];
            parts.add(Particle('s', p.dx - d[0] * c.len * cs / 2, p.dy - d[1] * c.len * cs / 2, 0, 0, .4, s: cs * .08));
          }
          if (c.off > math.max(size.width, size.height) + cs * 3) {
            c.st = CarState.gone;
            if (!over && l.cars.every((o) => o.st == CarState.gone)) {
              over = true;
              confetti();
              onWin?.call();
            }
          }
        } else if (c.st == CarState.bump) {
          final tt = now - c.ta, d = c.gap * cs + cs * .1, t1 = .07 + .04 * c.gap;
          if (tt < t1) {
            c.off = d * math.pow(tt / t1, 2);
          } else {
            if (!c.hit) {
              c.hit = true;
              _crash(c);
            }
            final u = math.min(1.0, (tt - t1) / .3);
            c.off = d * math.pow(1 - u, 3);
            if (u >= 1) {
              c.off = 0;
              c.st = CarState.idle;
              if (lives <= 0 && !over) {
                over = true;
                onLose?.call();
              }
            }
          }
        }
        if (c.shk > 0) c.shk = math.max(0, c.shk - dt * 2.5);
        if (c.hint > 0 && c.hint < 900) c.hint = math.max(0, c.hint - dt);
      }
    }
    for (final p in parts) {
      p.l -= dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      if (p.k == 'p') {
        p.vx *= .92;
        p.vy *= .92;
      }
      if (p.k == 'c') {
        p.r += dt * 6;
        p.vx += math.sin(p.y * .03) * 4;
      }
    }
    parts.removeWhere((p) => p.l <= 0);
    notifyListeners();
  }
}
