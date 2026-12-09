class AlarmItem {
  final int id;
  final int hour;
  final int minute;
  final String label;

  /// Weekdays using DateTime.weekday numbering (1 = Monday ... 7 = Sunday).
  /// Empty means a one-time alarm.
  final List<int> days;
  final bool enabled;

  /// For one-time alarms: the moment it is armed for.
  final DateTime? fireAt;

  const AlarmItem({
    required this.id,
    required this.hour,
    required this.minute,
    this.label = '',
    this.days = const [],
    this.enabled = true,
    this.fireAt,
  });

  DateTime nextOnce(DateTime now) {
    var t = DateTime(now.year, now.month, now.day, hour, minute);
    if (!t.isAfter(now)) {
      t = DateTime(now.year, now.month, now.day + 1, hour, minute);
    }
    return t;
  }

  DateTime nextOnWeekday(DateTime now, int weekday) {
    for (var i = 0; i < 8; i++) {
      final c = DateTime(now.year, now.month, now.day + i, hour, minute);
      if (c.weekday == weekday && c.isAfter(now)) return c;
    }
    return nextOnce(now);
  }

  AlarmItem copyWith({
    int? hour,
    int? minute,
    String? label,
    List<int>? days,
    bool? enabled,
    DateTime? fireAt,
  }) =>
      AlarmItem(
        id: id,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        label: label ?? this.label,
        days: days ?? this.days,
        enabled: enabled ?? this.enabled,
        fireAt: fireAt ?? this.fireAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'hour': hour,
        'minute': minute,
        'label': label,
        'days': days,
        'enabled': enabled,
        'fireAt': fireAt?.toIso8601String(),
      };

  factory AlarmItem.fromJson(Map<String, dynamic> j) => AlarmItem(
        id: (j['id'] as num).toInt(),
        hour: (j['hour'] as num).toInt(),
        minute: (j['minute'] as num).toInt(),
        label: (j['label'] as String?) ?? '',
        days: ((j['days'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        enabled: j['enabled'] != false,
        fireAt: j['fireAt'] == null ? null : DateTime.tryParse(j['fireAt'] as String),
      );
}
