import 'l10n_ar.dart';

/// Tiny dependency-free translation layer (English source strings -> Arabic).
class L10n {
  static String lang = 'en';
  static bool get isAr => lang == 'ar';
}

final List<(RegExp, String Function(Match))> _rules = [
  (RegExp(r'^Create course and (\d+) items?$'), (Match m) => 'إنشاء المادة و${m[1]} عنصر'),
  (RegExp(r'^Exam (.+)$'), (Match m) => 'امتحان ${m[1]}'),
  (RegExp(r'^(\d+) due$'), (Match m) => '${m[1]} مستحق'),
  (RegExp(r'^(\d+) min$'), (Match m) => '${m[1]} د'),
  (RegExp(r'^Added (\d+) items?$'), (Match m) => 'تمت إضافة ${m[1]}'),
  (RegExp(r'^Deleted "(.*)"$'), (Match m) => 'تم حذف "${m[1]}"'),
  (RegExp(r'^Add (\d+)$'), (Match m) => 'إضافة ${m[1]}'),
  (RegExp(r'^(\d+) min$'), (Match m) => '${m[1]} د'),
  (RegExp(r'^(\d+) cards? due$'), (Match m) => '${m[1]} بطاقة مستحقة'),
  (RegExp(r'^(\d+) items found$'), (Match m) => 'تم العثور على ${m[1]} عنصر'),
  (RegExp(r'^Create course with (\d+) items$'), (Match m) => 'إنشاء المادة مع ${m[1]} عنصر'),
  (RegExp(r'^(\d+) due$'), (Match m) => '${m[1]} مستحقة'),
  (RegExp(r'^(\d+) notes$'), (Match m) => '${m[1]} ملاحظة'),
  (RegExp(r'^(\d+) min focus$'), (Match m) => '${m[1]} د تركيز'),
  (RegExp(r'^Exam (.+)$'), (Match m) => 'امتحان ${m[1]}'),
  (RegExp(r'^(\d+) / (\d+)$'), (Match m) => '${m[1]} / ${m[2]}'),
];

String tr(String s) {
  if (!L10n.isAr) return s;
  final hit = arStrings[s];
  if (hit != null) return hit;
  for (final rule in _rules) {
    final m = rule.$1.firstMatch(s);
    if (m != null) return rule.$2(m);
  }
  return s;
}
