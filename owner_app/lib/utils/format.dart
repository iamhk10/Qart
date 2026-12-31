import 'package:intl/intl.dart';

final _whole = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _exact = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

String inr(num value) => value == value.roundToDouble() ? _whole.format(value) : _exact.format(value);

String clock(DateTime time) => DateFormat('h:mm a').format(time);

String dayAndClock(DateTime time) => DateFormat('d MMM, h:mm a').format(time);

String minutesAgo(DateTime time, [DateTime? now]) {
  final minutes = (now ?? DateTime.now()).difference(time).inMinutes;
  if (minutes < 1) return 'just now';
  if (minutes < 60) return '$minutes min ago';
  return dayAndClock(time);
}
