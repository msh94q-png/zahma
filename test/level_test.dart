import 'package:flutter_test/flutter_test.dart';
import 'package:zahma/game/level.dart';
import 'package:zahma/game/titles.dart';

/// Removes any car with a clear way out until none is left.
bool solvable(Level l) {
  final left = [...l.cars];
  while (left.isNotEmpty) {
    final g = List.generate(l.size, (_) => List.filled(l.size, -1));
    for (final c in left) {
      for (final p in c.cells) {
        g[p[1]][p[0]] = c.id;
      }
    }
    final i = left.indexWhere((c) => c.path(l.size).every((p) => g[p[1]][p[0]] < 0));
    if (i < 0) return false;
    left.removeAt(i);
  }
  return true;
}

void main() {
  test('every level can be finished', () {
    for (var n = 1; n <= 80; n++) {
      final l = buildLevel(n: n, daily: false, day: 0);
      expect(l.cars, isNotEmpty, reason: 'level $n');
      expect(solvable(l), isTrue, reason: 'level $n');
    }
  });

  test('daily boards are the same for everyone and can be finished', () {
    for (var d = 20261201; d <= 20261231; d++) {
      final a = buildLevel(n: 1, daily: true, day: d), b = buildLevel(n: 9, daily: true, day: d);
      expect(a.cars.map((c) => '${c.x}${c.y}${c.dir}${c.len}').join(), b.cars.map((c) => '${c.x}${c.y}${c.dir}${c.len}').join());
      expect(solvable(a), isTrue, reason: 'day $d');
    }
  });

  test('no two cars overlap', () {
    for (var n = 1; n <= 80; n++) {
      final l = buildLevel(n: n, daily: false, day: 0);
      final seen = <String>{};
      for (final c in l.cars) {
        for (final p in c.cells) {
          expect(seen.add('${p[0]},${p[1]}'), isTrue, reason: 'level $n');
          expect(p[0] >= 0 && p[1] >= 0 && p[0] < l.size && p[1] < l.size, isTrue);
        }
      }
    }
  });

  test('titles every 5 levels', () {
    expect(titleFor(0), 'متدرب');
    expect(titleFor(5), 'سواق جديد');
    expect(isNewTitle(5), isTrue);
    expect(isNewTitle(6), isFalse);
    expect(titleFor(500), 'ملك الزحمة');
    expect(toNextTitle(7), 3);
  });
}
