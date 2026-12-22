import 'dart:math' as math;

/// A new title every 5 finished levels.
const titles = [
  'متدرب',
  'سواق جديد',
  'سواق خبرة',
  'كابتن',
  'معلّم الدوّارات',
  'شرطي مرور',
  'فارس الخط السريع',
  'أسطورة الطريق',
  'ملك الزحمة',
];

int titleIndex(int done) => math.min(done ~/ 5, titles.length - 1);
String titleFor(int done) => titles[titleIndex(done)];

/// Levels left until the next title, or 0 at the top title.
int toNextTitle(int done) => titleIndex(done) >= titles.length - 1 ? 0 : 5 - done % 5;

/// True when finishing level number [done] just earned a new title.
bool isNewTitle(int done) => done > 0 && done % 5 == 0 && done ~/ 5 < titles.length;
