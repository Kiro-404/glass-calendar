import 'l10n.dart';

class Occasion {
  final String title;
  final DateTime date;
  const Occasion(this.title, this.date);

  /// Titles are stored as "English · العربية"; show the one for the app language.
  String get label {
    final parts = title.split(' · ');
    if (parts.length < 2) return title;
    return L10n.isAr ? parts.last : parts.first;
  }
}

/// Built-in holidays and occasions (Egypt-focused plus common global ones).
/// Islamic dates use the tabular Islamic calendar, so they can be off by a
/// day compared with the official moon sighting.
class Occasions {
  static final Map<int, List<Occasion>> _cache = {};

  static List<Occasion> forDay(DateTime day) {
    final list = _forYear(day.year);
    return list
        .where((o) =>
            o.date.year == day.year &&
            o.date.month == day.month &&
            o.date.day == day.day)
        .toList();
  }

  static List<Occasion> _forYear(int y) {
    return _cache.putIfAbsent(y, () {
      final out = <Occasion>[
        Occasion("New Year's Day · رأس السنة الميلادية", DateTime(y, 1, 1)),
        Occasion('Coptic Christmas · عيد الميلاد المجيد', DateTime(y, 1, 7)),
        Occasion('Police Day · عيد الشرطة', DateTime(y, 1, 25)),
        Occasion("Mother's Day · عيد الأم", DateTime(y, 3, 21)),
        Occasion('Sinai Liberation Day · تحرير سيناء', DateTime(y, 4, 25)),
        Occasion('Labour Day · عيد العمال', DateTime(y, 5, 1)),
        Occasion('June 30 Revolution · ثورة 30 يونيو', DateTime(y, 6, 30)),
        Occasion('July 23 Revolution · ثورة 23 يوليو', DateTime(y, 7, 23)),
        Occasion('Armed Forces Day · عيد القوات المسلحة', DateTime(y, 10, 6)),
        Occasion('Christmas Day · عيد الميلاد', DateTime(y, 12, 25)),
      ];

      final easter = _orthodoxEaster(y);
      out.add(Occasion('Orthodox Easter · عيد القيامة', easter));
      out.add(Occasion('Sham El-Nessim · شم النسيم',
          DateTime(easter.year, easter.month, easter.day + 1)));

      final approx = ((y - 622) * 33 / 32).floor();
      for (var hy = approx - 1; hy <= approx + 2; hy++) {
        void add(String t, int m, int d) {
          final g = _islamicToGregorian(hy, m, d);
          if (g.year == y) out.add(Occasion(t, g));
        }

        add('Islamic New Year · رأس السنة الهجرية', 1, 1);
        add("Prophet's Birthday · المولد النبوي", 3, 12);
        add('Ramadan begins · بداية رمضان', 9, 1);
        add('Eid al-Fitr · عيد الفطر', 10, 1);
        add('Arafat Day · يوم عرفة', 12, 9);
        add('Eid al-Adha · عيد الأضحى', 12, 10);
      }
      return out;
    });
  }

  static DateTime _orthodoxEaster(int y) {
    final a = y % 4;
    final b = y % 7;
    final c = y % 19;
    final d = (19 * c + 15) % 30;
    final e = (2 * a + 4 * b - d + 34) % 7;
    final month = (d + e + 114) ~/ 31;
    final day = ((d + e + 114) % 31) + 1;
    // Julian -> Gregorian (valid for 1900-2099)
    return DateTime(y, month, day + 13);
  }

  static DateTime _islamicToGregorian(int y, int m, int d) {
    final unixDays =
        d + (29.5 * (m - 1)).ceil() + (y - 1) * 354 + ((3 + 11 * y) ~/ 30) - 492149;
    final u = DateTime.utc(1970, 1, 1).add(Duration(days: unixDays));
    return DateTime(u.year, u.month, u.day);
  }
}
