import 'package:flutter_test/flutter_test.dart';
import 'package:nepali_utils/nepali_utils.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/domain/enums.dart';

void main() {
  group('BS/AD conversion', () {
    test('known conversion: 2080-01-01 BS is 2023-04-14 AD', () {
      final ad = BsDateHelper.toAd(NepaliDateTime(2080, 1, 1));
      expect(ad.year, 2023);
      expect(ad.month, 4);
      expect(ad.day, 14);
    });

    test('known conversion: 2026-09-25 AD is 2083-06-09 BS', () {
      final bs = BsDateHelper.toBs(DateTime(2026, 9, 25));
      expect(bs.year, 2083);
      expect(bs.month, 6);
      expect(bs.day, 9);
    });

    test('AD -> BS -> AD roundtrip across month boundaries', () {
      final dates = [
        DateTime(2023, 4, 14),
        DateTime(2024, 2, 29),
        DateTime(2025, 1, 1),
        DateTime(2026, 9, 25),
        DateTime(2026, 12, 31),
        DateTime(2030, 7, 17),
      ];
      for (final ad in dates) {
        final bs = BsDateHelper.toBs(ad);
        final back = BsDateHelper.toAd(bs);
        expect(back.year, ad.year, reason: 'year for $ad');
        expect(back.month, ad.month, reason: 'month for $ad');
        expect(back.day, ad.day, reason: 'day for $ad');
      }
    });

    test('BS -> AD -> BS roundtrip across BS years', () {
      final dates = [
        NepaliDateTime(2075, 1, 1),
        NepaliDateTime(2080, 1, 1),
        NepaliDateTime(2083, 6, 9),
        NepaliDateTime(2083, 12, 30),
        NepaliDateTime(2090, 9, 1),
      ];
      for (final bs in dates) {
        final back = BsDateHelper.toBs(BsDateHelper.toAd(bs));
        expect(back.year, bs.year, reason: 'year for $bs');
        expect(back.month, bs.month, reason: 'month for $bs');
        expect(back.day, bs.day, reason: 'day for $bs');
      }
    });

    test('daysInMonth is plausible and matches next month boundary', () {
      for (var year = 2075; year <= 2090; year++) {
        for (var month = 1; month <= 12; month++) {
          final days = BsDateHelper.daysInMonth(year, month);
          expect(days, inInclusiveRange(29, 32));
          final first = NepaliDateTime(year, month, 1);
          final nextMonth = month == 12
              ? NepaliDateTime(year + 1, 1, 1)
              : NepaliDateTime(year, month + 1, 1);
          final diff = nextMonth.toDateTime().difference(first.toDateTime());
          expect(diff.inDays, days);
        }
      }
    });

    test('formatTaskDate respects display modes and clock format', () {
      final ad = DateTime(2026, 9, 25, 19, 0);
      final bsOnly = BsDateHelper.formatTaskDate(
        ad,
        mode: DateDisplayMode.bsOnly,
        use24Hour: true,
      );
      expect(bsOnly, contains('2083'));
      expect(bsOnly, contains('19:00'));
      expect(bsOnly, isNot(contains('2026')));

      final adOnly = BsDateHelper.formatTaskDate(
        ad,
        mode: DateDisplayMode.adOnly,
        withTime: false,
      );
      expect(adOnly, contains('25'));
      expect(adOnly, contains('2026'));

      final both = BsDateHelper.formatTaskDate(
        ad,
        mode: DateDisplayMode.bsAndAd,
        withTime: false,
      );
      expect(both, contains('2083'));
      expect(both, contains('2026'));
    });
  });
}
