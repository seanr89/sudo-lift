import 'models/enums.dart';

/// Canonical metric ↔ imperial conversion helpers and display formatters.
///
/// SQLite stores all body weights, lifted weights, and heights in canonical
/// metric units (`kg`, `cm`). Convert at UI boundaries using this utility.
final class UnitConverter {
  const UnitConverter._();

  static const double kLbsPerKg = 2.2046226218;
  static const double kCmPerInch = 2.54;
  static const int kInchesPerFoot = 12;

  static final RegExp _weightSuffixPattern = RegExp(
    r'\s*(kgs?|lbs?|pounds?|kilograms?)\s*$',
    caseSensitive: false,
  );
  static final RegExp _cmSuffixPattern = RegExp(
    r'\s*(cm|centimeters?|centimetres?)\s*$',
    caseSensitive: false,
  );
  static final RegExp _feetInchesPattern = RegExp(
    r"""^\s*(\d+)\s*(?:'|ft\.?|feet|foot)\s*(\d+(?:\.\d+)?)?\s*(?:"|in\.?|inches?)?\s*$""",
    caseSensitive: false,
  );
  static final RegExp _spacedFeetInchesPattern = RegExp(
    r'^\s*(\d+)\s+(\d+(?:\.\d+)?)\s*$',
  );
  static final RegExp _inchesOnlyPattern = RegExp(
    r'^\s*(\d+(?:\.\d+)?)\s*(?:"|in\.?|inches?)?\s*$',
    caseSensitive: false,
  );

  static double kgToLbs(double kg) => kg * kLbsPerKg;

  static double lbsToKg(double lbs) => lbs / kLbsPerKg;

  static double cmToInches(double cm) => cm / kCmPerInch;

  static double inchesToCm(double inches) => inches * kCmPerInch;

  static ({int feet, int inches}) cmToFeetAndInches(double cm) {
    final totalInches = cmToInches(cm).round();
    final feet = totalInches ~/ kInchesPerFoot;
    final inches = totalInches % kInchesPerFoot;
    return (feet: feet, inches: inches);
  }

  static double feetAndInchesToCm(int feet, num inches) {
    final totalInches = (feet * kInchesPerFoot) + inches;
    return inchesToCm(totalInches.toDouble());
  }

  /// Rounds [value] to the nearest `0.5`, normalizing `-0.0` to `0.0`.
  static double roundToHalf(double value) {
    final rounded = (value * 2).round() / 2;
    return rounded == 0 ? 0.0 : rounded;
  }

  /// Converts a raw numeric weight entered in [unitSystem] to canonical `kg`.
  static double weightInputToKg(double value, UnitSystem unitSystem) {
    return switch (unitSystem) {
      UnitSystem.metric => value,
      UnitSystem.imperial => lbsToKg(value),
    };
  }

  /// Converts a canonical `kg` value to the numeric value in [unitSystem].
  static double kgToDisplayValue(double kg, UnitSystem unitSystem) {
    return switch (unitSystem) {
      UnitSystem.metric => kg,
      UnitSystem.imperial => kgToLbs(kg),
    };
  }

  /// Formats a canonical `kg` weight for display.
  ///
  /// Metric rounds to the nearest `0.5 kg` (dropping `.0`, e.g. `80 kg`,
  /// `82.5 kg`). Imperial converts to `lbs` and rounds to the nearest `0.5 lb`
  /// (dropping `.0`, e.g. `180 lbs`, `176.5 lbs`).
  static String formatWeight(
    double kg,
    UnitSystem unitSystem, {
    bool includeUnit = true,
  }) {
    final value = switch (unitSystem) {
      UnitSystem.metric => roundToHalf(kg),
      UnitSystem.imperial => roundToHalf(kgToLbs(kg)),
    };
    final numberText = _formatHalfStep(value);
    if (!includeUnit) return numberText;

    return switch (unitSystem) {
      UnitSystem.metric => '$numberText kg',
      UnitSystem.imperial => '$numberText ${value == 1 ? 'lb' : 'lbs'}',
    };
  }

  /// Formats a canonical `cm` height as `180 cm` or `5'11"`.
  static String formatHeight(double cm, UnitSystem unitSystem) {
    return switch (unitSystem) {
      UnitSystem.metric => '${cm.round()} cm',
      UnitSystem.imperial => _formatImperialHeight(cm),
    };
  }

  static String _formatImperialHeight(double cm) {
    final parts = cmToFeetAndInches(cm);
    return "${parts.feet}'${parts.inches}\"";
  }

  /// Parses user weight input in [unitSystem] into canonical `kg`.
  ///
  /// Returns `null` when [input] is empty, non-numeric, negative, or non-finite.
  static double? parseWeightToKg(String input, UnitSystem unitSystem) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final cleaned = trimmed.replaceAll(',', '').replaceFirst(
          _weightSuffixPattern,
          '',
        );
    final parsed = double.tryParse(cleaned.trim());
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;

    return weightInputToKg(parsed, unitSystem);
  }

  /// Parses user height input in [unitSystem] into canonical `cm`.
  ///
  /// Metric accepts values like `180` or `180 cm`.
  /// Imperial accepts `5'11"`, `5' 11`, `5 ft 11 in`, `5 11`, or plain total
  /// inches like `71` / `71 in`.
  ///
  /// Returns `null` if the input cannot be parsed or is not positive.
  static double? parseHeightToCm(String input, UnitSystem unitSystem) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    if (unitSystem == UnitSystem.metric) {
      final cleaned = trimmed.replaceAll(',', '').replaceFirst(
            _cmSuffixPattern,
            '',
          );
      final parsed = double.tryParse(cleaned.trim());
      if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
      return parsed;
    }

    final ftInMatch = _feetInchesPattern.firstMatch(trimmed) ??
        _spacedFeetInchesPattern.firstMatch(trimmed);
    if (ftInMatch != null) {
      final feet = int.tryParse(ftInMatch.group(1)!);
      final inchesText = ftInMatch.group(2);
      final inches = inchesText == null ? 0.0 : double.tryParse(inchesText);
      if (feet == null || inches == null || !inches.isFinite) return null;
      if (feet < 0 || inches < 0 || inches >= kInchesPerFoot) return null;
      final cm = feetAndInchesToCm(feet, inches);
      return cm > 0 ? cm : null;
    }

    final inchesMatch = _inchesOnlyPattern.firstMatch(trimmed);
    if (inchesMatch != null) {
      final inches = double.tryParse(inchesMatch.group(1)!);
      if (inches == null || !inches.isFinite || inches <= 0) return null;
      return inchesToCm(inches);
    }

    return null;
  }

  /// Parses split feet/inches form fields into canonical `cm`.
  static double? parseFeetAndInchesToCm(String feetInput, String inchesInput) {
    final feet = int.tryParse(feetInput.trim());
    final inchesTrimmed = inchesInput.trim();
    final inches = inchesTrimmed.isEmpty ? 0.0 : double.tryParse(inchesTrimmed);
    if (feet == null || inches == null || !inches.isFinite) return null;
    if (feet < 0 || inches < 0 || inches >= kInchesPerFoot) return null;
    final cm = feetAndInchesToCm(feet, inches);
    return cm > 0 ? cm : null;
  }

  static String _formatHalfStep(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(1);
  }
}
