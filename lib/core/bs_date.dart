import 'package:intl/intl.dart';
import 'package:nepali_utils/nepali_utils.dart';
import 'package:personal_todo/domain/enums.dart';

class BsDateHelper {
  static const List<String> weekdayShort = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> weekdayNepali = [
    'सोम',
    'मंगल',
    'बुध',
    'बिहि',
    'शुक्र',
    'शनि',
    'आइत',
  ];

  static const List<String> weekdayFullNepali = [
    'सोमबार',
    'मंगलबार',
    'बुधबार',
    'बिहीबार',
    'शुक्रबार',
    'शनिबार',
    'आइतबार',
  ];

  static NepaliDateTime toBs(DateTime ad) => ad.toNepaliDateTime();

  static DateTime toAd(NepaliDateTime bs) => bs.toDateTime();

  static String formatBs(NepaliDateTime bs) {
    return NepaliDateFormat('yyyy MMMM dd').format(bs);
  }

  static String formatBsWithWeekday(NepaliDateTime bs, {bool nepali = false}) {
    final weekday = nepali
        ? weekdayFullNepali[(bs.weekday - 1) % 7]
        : weekdayShort[(bs.weekday - 1) % 7];
    return '${NepaliDateFormat('yyyy MMMM dd').format(bs)}, $weekday';
  }

  static String formatTaskDate(
    DateTime ad, {
    required DateDisplayMode mode,
    bool withTime = true,
    bool use24Hour = false,
    bool nepali = false,
  }) {
    final bs = toBs(ad);
    final time = DateFormat(use24Hour ? 'HH:mm' : 'h:mm a').format(ad);
    final bsLabel = formatBs(bs);
    final adLabel = DateFormat('d MMM yyyy').format(ad);

    final datePart = switch (mode) {
      DateDisplayMode.bsOnly => bsLabel,
      DateDisplayMode.adOnly => adLabel,
      DateDisplayMode.bsAndAd => '$bsLabel · $adLabel',
    };

    return withTime ? '$datePart · $time' : datePart;
  }

  static String monthTitle(NepaliDateTime bs, {bool nepali = false}) {
    if (nepali) {
      return '${bs.year} ${_nepaliMonths[bs.month - 1]}';
    }
    return NepaliDateFormat('MMMM yyyy').format(bs);
  }

  static const List<String> _nepaliMonths = [
    'बैशाख',
    'जेठ',
    'असार',
    'साउन',
    'भदौ',
    'असोज',
    'कार्तिक',
    'मंसिर',
    'पुष',
    'माघ',
    'फागुन',
    'चैत',
  ];

  static String nepaliMonthName(int month) => _nepaliMonths[month - 1];

  static int daysInMonth(int year, int month) {
    final start = NepaliDateTime(year, month, 1).toDateTime();
    final next = month == 12
        ? NepaliDateTime(year + 1, 1, 1).toDateTime()
        : NepaliDateTime(year, month + 1, 1).toDateTime();
    return next.difference(start).inDays;
  }

  static String timeLabel(DateTime ad, {bool use24Hour = false}) =>
      DateFormat(use24Hour ? 'HH:mm' : 'h:mm a').format(ad);
}
