// KO: 시각과 타임존 대신 연·월·일을 보존하고 날짜 전용 값을 YYYY-MM-DD로 포맷하거나 검증해 파싱한다. | EN: Preserves year, month, and day across time zones and formats or validates date-only values in YYYY-MM-DD form.

/// Calendar values are date-only UTC containers, never converted with toUtc().
/// Copying year/month/day preserves the user's date across DST and time zones.
DateTime calendarDate(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

String calendarDateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

DateTime parseCalendarDate(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    throw FormatException('Expected YYYY-MM-DD', value);
  }
  final date = DateTime.parse(value);
  if (calendarDateKey(date) != value) {
    throw FormatException('Invalid calendar date', value);
  }
  return calendarDate(date);
}
