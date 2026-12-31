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
