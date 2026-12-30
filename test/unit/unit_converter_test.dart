import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/core/domain/models/enums.dart';
import 'package:sudo_lift/core/domain/unit_converter.dart';

void main() {
  group('UnitConverter constants and conversions', () {
    test('uses documented conversion constants', () {
      expect(UnitConverter.kLbsPerKg, 2.2046226218);
      expect(UnitConverter.kCmPerInch, 2.54);
      expect(UnitConverter.kInchesPerFoot, 12);
    });

    test('round-trips kg <-> lbs accurately', () {
      const weightsKg = <double>[0, 20, 60, 82.5, 100, 142.5];
      for (final kg in weightsKg) {
        final lbs = UnitConverter.kgToLbs(kg);
        expect(UnitConverter.lbsToKg(lbs), closeTo(kg, 1e-9));
      }
    });

    test('round-trips cm <-> inches and ft/in accurately', () {
      expect(UnitConverter.cmToInches(2.54), closeTo(1.0, 1e-9));
      expect(UnitConverter.inchesToCm(71), closeTo(180.34, 1e-9));
      expect(UnitConverter.feetAndInchesToCm(5, 11), closeTo(180.34, 1e-9));

      final parts = UnitConverter.cmToFeetAndInches(180.34);
      expect(parts, (feet: 5, inches: 11));
    });

    test('carries inches rollover from 12 to next foot', () {
      // 182.8 cm = 71.9685 in -> rounds to 72 in = 6'0"
      final parts = UnitConverter.cmToFeetAndInches(182.8);
      expect(parts, (feet: 6, inches: 0));
      expect(UnitConverter.formatHeight(182.8, UnitSystem.imperial), "6'0\"");
    });
  });

  group('UnitConverter formatting', () {
    test('formats metric weights to nearest 0.5 kg and drops .0', () {
      expect(UnitConverter.formatWeight(80.0, UnitSystem.metric), '80 kg');
      expect(UnitConverter.formatWeight(82.5, UnitSystem.metric), '82.5 kg');
      expect(UnitConverter.formatWeight(82.24, UnitSystem.metric), '82 kg');
      expect(UnitConverter.formatWeight(82.26, UnitSystem.metric), '82.5 kg');
      expect(UnitConverter.formatWeight(-0.0, UnitSystem.metric), '0 kg');
      expect(
        UnitConverter.formatWeight(
          82.5,
          UnitSystem.metric,
          includeUnit: false,
        ),
        '82.5',
      );
    });

    test('formats imperial weights to nearest 0.5 lb and drops .0', () {
      expect(
        UnitConverter.formatWeight(
          UnitConverter.lbsToKg(180),
          UnitSystem.imperial,
        ),
        '180 lbs',
      );
      expect(
        UnitConverter.formatWeight(
          UnitConverter.lbsToKg(180.5),
          UnitSystem.imperial,
        ),
        '180.5 lbs',
      );
      expect(
        UnitConverter.formatWeight(
          UnitConverter.lbsToKg(1),
          UnitSystem.imperial,
        ),
        '1 lb',
      );
      expect(
        UnitConverter.formatWeight(80.0, UnitSystem.imperial),
        '176.5 lbs',
      );
    });

    test('formats heights in metric and imperial', () {
      expect(UnitConverter.formatHeight(180.0, UnitSystem.metric), '180 cm');
      expect(UnitConverter.formatHeight(179.6, UnitSystem.metric), '180 cm');
      expect(UnitConverter.formatHeight(180.34, UnitSystem.imperial), "5'11\"");
    });
  });

  group('UnitConverter parsing', () {
    test('parses weight strings in metric and imperial', () {
      expect(UnitConverter.parseWeightToKg('80', UnitSystem.metric), 80.0);
      expect(UnitConverter.parseWeightToKg('82.5 kg', UnitSystem.metric), 82.5);
      expect(UnitConverter.parseWeightToKg('0', UnitSystem.metric), 0.0);
      expect(
        UnitConverter.parseWeightToKg('180 lbs', UnitSystem.imperial),
        closeTo(UnitConverter.lbsToKg(180), 1e-9),
      );
      expect(
        UnitConverter.parseWeightToKg('1,000 lb', UnitSystem.imperial),
        closeTo(UnitConverter.lbsToKg(1000), 1e-9),
      );
    });

    test('rejects invalid weight strings', () {
      expect(UnitConverter.parseWeightToKg('', UnitSystem.metric), isNull);
      expect(UnitConverter.parseWeightToKg('abc', UnitSystem.metric), isNull);
      expect(UnitConverter.parseWeightToKg('-5', UnitSystem.metric), isNull);
      expect(UnitConverter.parseWeightToKg('NaN', UnitSystem.metric), isNull);
      expect(
        UnitConverter.parseWeightToKg('Infinity', UnitSystem.imperial),
        isNull,
      );
    });

    test('parses metric and imperial height strings', () {
      expect(UnitConverter.parseHeightToCm('180', UnitSystem.metric), 180.0);
      expect(UnitConverter.parseHeightToCm('180 cm', UnitSystem.metric), 180.0);
      expect(
        UnitConverter.parseHeightToCm("5'11\"", UnitSystem.imperial),
        closeTo(180.34, 1e-6),
      );
      expect(
        UnitConverter.parseHeightToCm("5' 11", UnitSystem.imperial),
        closeTo(180.34, 1e-6),
      );
      expect(
        UnitConverter.parseHeightToCm('5 ft 11 in', UnitSystem.imperial),
        closeTo(180.34, 1e-6),
      );
      expect(
        UnitConverter.parseHeightToCm('5 11', UnitSystem.imperial),
        closeTo(180.34, 1e-6),
      );
      expect(
        UnitConverter.parseHeightToCm('71 in', UnitSystem.imperial),
        closeTo(180.34, 1e-6),
      );
      expect(
        UnitConverter.parseFeetAndInchesToCm('5', '11'),
        closeTo(180.34, 1e-6),
      );
      expect(
        UnitConverter.parseFeetAndInchesToCm('6', ''),
        closeTo(182.88, 1e-6),
      );
    });

    test('rejects invalid height strings', () {
      expect(UnitConverter.parseHeightToCm('', UnitSystem.metric), isNull);
      expect(UnitConverter.parseHeightToCm('0', UnitSystem.metric), isNull);
      expect(UnitConverter.parseHeightToCm('-170', UnitSystem.metric), isNull);
      expect(UnitConverter.parseHeightToCm("5'12\"", UnitSystem.imperial), isNull);
      expect(UnitConverter.parseHeightToCm('abc', UnitSystem.imperial), isNull);
      expect(UnitConverter.parseFeetAndInchesToCm('5', '12'), isNull);
      expect(UnitConverter.parseFeetAndInchesToCm('0', '0'), isNull);
    });
  });
}
