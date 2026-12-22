import 'dart:ui' show Color;

/// Small seeded random generator (mulberry32), so a level number or a
/// date always gives the same board on every phone.
class Rng {
  int _a;
  Rng(int seed) : _a = seed & 0xffffffff;
  static int _mul(int x, int y) => (x * y) & 0xffffffff;
  double next() {
    _a = (_a + 0x6D2B79F5) & 0xffffffff;
    int t = _mul(_a ^ (_a >> 15), 1 | _a);
    t = ((t + _mul(t ^ (t >> 7), 61 | t)) & 0xffffffff) ^ t;
    return ((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0;
  }

  int nextInt(int n) => (next() * n).floor();
  T pick<T>(List<T> l) => l[nextInt(l.length)];
}

const dirs = [
  [0, -1],
  [1, 0],
  [0, 1],
  [-1, 0],
];

enum CarState { idle, exit, bump, gone }

class Car {
  final int id, x, y, len, dir;
  String type = 'sedan';
  int color = 0xfff3f3f1;
  bool gold = false;

  // animation state
  CarState st = CarState.idle;
  double off = 0, shk = 0, hint = 0, v = 0, ta = 0;
  int gap = 0, blk = -1;
  bool hit = false;

  Car(this.id, this.x, this.y, this.len, this.dir);

  bool get horiz => dir.isOdd;
  bool get onBoard => st == CarState.idle || st == CarState.bump;

  List<List<int>> get cells => [
        for (var i = 0; i < len; i++) horiz ? [x + i, y] : [x, y + i]
      ];

  /// Cells from the car's nose to the edge of the board.
  List<List<int>> path(int n) {
    final r = <List<int>>[];
    final d = dirs[dir];
    int fx, fy;
    switch (dir) {
      case 0:
        fx = x;
        fy = y - 1;
      case 2:
        fx = x;
        fy = y + len;
      case 1:
        fx = x + len;
        fy = y;
      default:
        fx = x - 1;
        fy = y;
    }
    while (fx >= 0 && fy >= 0 && fx < n && fy < n) {
      r.add([fx, fy]);
      fx += d[0];
      fy += d[1];
    }
    return r;
  }
}

class Deco {
  final double u, v, s, r;
  final String k;
  const Deco(this.u, this.v, this.k, this.s, this.r);
}

class MapTheme {
  final String title;
  final Color ground, board, line, ring, ca, cb;
  final List<String> deco, names;
  final bool night, rain;
  const MapTheme(this.title, this.ground, this.board, this.line, this.ring, this.ca, this.cb, this.deco, this.names,
      {this.night = false, this.rain = false});
}

const themes = [
  MapTheme('الحي', Color(0xff22252a), Color(0xff3a3e45), Color(0x1fffffff), Color(0x29ffffff), Color(0xfff2f2ee),
      Color(0xff16181c), ['palm', 'shrub', 'shrub'], ['دوّار الحي', 'طلعة المدرسة', 'طريق الدوام الصبح', 'محطة البنزين', 'بوابة الجامعة']),
  MapTheme('البر', Color(0xffd6ac72), Color(0xff45413c), Color(0x1fffffff), Color(0x595a3c1e), Color(0xfff2c230),
      Color(0xff1c1c1c), ['dune', 'dune', 'shrub', 'rock'], ['طريق البر', 'كشتة الويكند', 'استراحة الطريق', 'مخيم الربيع']),
  MapTheme('الكورنيش', Color(0xff1b6e8a), Color(0xffbfae8e), Color(0x21000000), Color(0x40ffffff), Color(0xffffffff),
      Color(0xff2f7de1), ['wave', 'wave', 'wave', 'boat'], ['كورنيش البحر', 'ممشى الواجهة', 'ميناء الصيادين', 'شاطئ الجمعة']),
  MapTheme('المول', Color(0xff4f535a), Color(0xff666b74), Color(0x8cffd23f), Color(0x59ffd23f), Color(0xffffd23f),
      Color(0xff1c1c1c), ['pillar', 'parrow'], ['مواقف المول يوم الخميس', 'قبو المول', 'مواقف المستشفى', 'مواقف الملعب']),
  MapTheme('الليل', Color(0xff121827), Color(0xff262d3d), Color(0x14ffffff), Color(0x1fffffff), Color(0xff9aa3b5),
      Color(0xff2a3142), ['lamp', 'roof', 'roof'], ['وسط البلد بالليل', 'سهرة الخميس', 'طلعة العشا', 'شارع المطاعم'],
      night: true),
  MapTheme('المطر', Color(0xff283038), Color(0xff333b44), Color(0x1affffff), Color(0x24ffffff), Color(0xffe8eaec),
      Color(0xff2a2f36), ['puddle', 'puddle', 'palm'], ['يوم المطر', 'السيول على الطريق', 'زحمة الغيم', 'طريق المطر'],
      rain: true),
];

const carColors = [0xfff3f3f1, 0xffc3c7cd, 0xff1c1e23, 0xffd42a2f, 0xff2f7de1, 0xffd8b07a, 0xffef8a1f, 0xff13848a, 0xff7d1f2c];
const _small = ['sedan', 'sedan', 'sedan', 'suv', 'suv', 'pickup', 'pickup', 'sports', 'van', 'van', 'taxi', 'police', 'ambulance'];
const _big = ['bus', 'tank', 'truck', 'camel'];

({int size, int cars}) levelSize(int n) {
  if (n == 1) return (size: 4, cars: 4);
  if (n == 2) return (size: 5, cars: 6);
  if (n <= 5) return (size: 5, cars: 8);
  if (n <= 10) return (size: 6, cars: 11);
  if (n <= 20) return (size: 6, cars: 14);
  final extra = (n - 20) ~/ 5;
  return (size: 7, cars: (18 + extra).clamp(0, 24));
}

/// Builds a board. Every new car gets a clear way out when it is placed,
/// so removing the cars in reverse order always works: no board is stuck.
List<Car> generate(int seed, int n, int target) {
  final r = Rng(seed);
  final grid = List.generate(n, (_) => List.filled(n, -1));
  final cars = <Car>[];
  bool free(List<int> c) => grid[c[1]][c[0]] < 0;
  var fails = 0;
  while (cars.length < target && fails < 40) {
    Car? best;
    var bs = -1.0;
    for (var k = 0; k < 60; k++) {
      final len = r.next() < (n > 5 ? .2 : .12) ? 3 : 2;
      final dir = r.nextInt(4);
      final hz = dir.isOdd;
      final c = Car(cars.length, r.nextInt(n - (hz ? len - 1 : 0)), r.nextInt(n - (hz ? 0 : len - 1)), len, dir);
      final cc = c.cells;
      if (!cc.every(free) || !c.path(n).every(free)) continue;
      var s = r.next() * .6;
      for (final o in cars) {
        if (o.path(n).any((p) => cc.any((q) => q[0] == p[0] && q[1] == p[1]))) s++;
      }
      if (s > bs) {
        bs = s;
        best = c;
      }
    }
    if (best == null) {
      fails++;
      continue;
    }
    cars.add(best);
    for (final c in best.cells) {
      grid[c[1]][c[0]] = best.id;
    }
  }
  for (final c in cars) {
    c.type = c.len == 3 ? r.pick(_big) : r.pick(_small);
    if (c.type == 'bus') {
      c.color = 0xfff2b705;
    } else if (c.type == 'taxi' || c.type == 'police' || c.type == 'ambulance') {
      c.color = 0xfff3f3f1;
    } else if (c.type == 'sports') {
      c.color = r.pick([0xffd42a2f, 0xffffcf33, 0xff2f7de1, 0xffef8a1f]);
    } else if (c.len == 3) {
      c.color = r.pick([0xffd42a2f, 0xff2f7de1, 0xffef8a1f, 0xff13848a]);
    } else {
      c.color = r.pick(carColors);
    }
  }
  return cars;
}

class Level {
  final int n;
  final bool daily;
  final int size;
  final List<Car> cars;
  final int themeIndex;
  final List<Deco> deco;
  final String name;
  Level(this.n, this.daily, this.size, this.cars, this.themeIndex, this.deco, this.name);
  MapTheme get theme => themes[themeIndex];
}

int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

Level buildLevel({required int n, required bool daily, required int day, bool vip = false}) {
  final cfg = daily ? (size: 6, cars: 15) : levelSize(n);
  final cars = generate(daily ? day : n * 7919 + 13, cfg.size, cfg.cars);
  final ti = daily ? day % themes.length : ((n - 1) >> 1) % themes.length;
  final th = themes[ti];
  if (vip) {
    for (final c in cars) {
      if (c.type == 'tank') c.gold = true;
    }
  }
  final r = Rng((daily ? day : n) * 31 + 7);
  final lim = cfg.size / 2 + .9;
  final deco = <Deco>[];
  for (var i = 0; i < 60 && deco.length < 46; i++) {
    final u = (r.next() * 2 - 1) * (cfg.size / 2 + 6), v = (r.next() * 2 - 1) * (cfg.size / 2 + 7);
    if (u.abs() < lim && v.abs() < lim) continue;
    deco.add(Deco(u, v, r.pick(th.deco), .35 + r.next() * .45, r.next() * 6.28));
  }
  final name = daily ? 'تحدي اليوم' : th.names[((n - 1) ~/ (themes.length * 2)) % th.names.length];
  return Level(n, daily, cfg.size, cars, ti, deco, name);
}
