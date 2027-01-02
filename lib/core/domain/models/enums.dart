enum BiologicalSex {
  male('male', 'Male'),
  female('female', 'Female');

  const BiologicalSex(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static BiologicalSex fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown BiologicalSex: "$value"', value);
  }
}

enum ActivityLevel {
  sedentary(
    'sedentary',
    'Sedentary',
    'Little or no exercise, desk job',
    1.2,
  ),
  lightlyActive(
    'lightly_active',
    'Lightly Active',
    'Light exercise or sports 1-3 days/week',
    1.375,
  ),
  moderatelyActive(
    'moderately_active',
    'Moderately Active',
    'Moderate exercise or sports 3-5 days/week',
    1.55,
  ),
  veryActive(
    'very_active',
    'Very Active',
    'Hard exercise or physical job 6-7 days/week',
    1.725,
  );

  const ActivityLevel(
    this.dbValue,
    this.label,
    this.description,
    this.multiplier,
  );

  final String dbValue;
  final String label;
  final String description;
  final double multiplier;

  static ActivityLevel fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown ActivityLevel: "$value"', value);
  }
}

enum FitnessGoal {
  cut('cut', 'Cut', 'Calorie deficit (-400 kcal/day)', -400),
  maintain('maintain', 'Maintain', 'Eat at maintenance calories', 0),
  leanBulk('lean_bulk', 'Lean Bulk', 'Modest surplus (+300 kcal/day)', 300);

  const FitnessGoal(
    this.dbValue,
    this.label,
    this.description,
    this.calorieOffset,
  );

  final String dbValue;
  final String label;
  final String description;
  final int calorieOffset;

  static FitnessGoal fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown FitnessGoal: "$value"', value);
  }
}

enum UnitSystem {
  metric('metric', 'Metric', 'kg, cm'),
  imperial('imperial', 'Imperial', 'lbs, ft/in');

  const UnitSystem(this.dbValue, this.label, this.description);

  final String dbValue;
  final String label;
  final String description;

  static UnitSystem fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown UnitSystem: "$value"', value);
  }
}

/// Named [AppThemeMode] to avoid colliding with Flutter's `ThemeMode`.
enum AppThemeMode {
  system('system', 'System'),
  light('light', 'Light'),
  dark('dark', 'Dark');

  const AppThemeMode(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static AppThemeMode fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown AppThemeMode: "$value"', value);
  }
}

enum TrainingEnvironment {
  gym('gym', 'Gym'),
  home('home', 'Home');

  const TrainingEnvironment(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static TrainingEnvironment fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown TrainingEnvironment: "$value"', value);
  }
}

enum SplitType {
  fullBody('full_body', 'Full Body'),
  upperLower('upper_lower', 'Upper / Lower'),
  ppl('ppl', 'Push / Pull / Legs');

  const SplitType(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static SplitType fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown SplitType: "$value"', value);
  }
}

enum SessionStatus {
  inProgress('in_progress', 'In Progress'),
  completed('completed', 'Completed'),
  discarded('discarded', 'Discarded');

  const SessionStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static SessionStatus fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown SessionStatus: "$value"', value);
  }
}

enum MovementPattern {
  horizontalPush('horizontal_push', 'Horizontal Push'),
  verticalPush('vertical_push', 'Vertical Push'),
  horizontalPull('horizontal_pull', 'Horizontal Pull'),
  verticalPull('vertical_pull', 'Vertical Pull'),
  kneeDominant('knee_dominant', 'Knee Dominant'),
  hipHinge('hip_hinge', 'Hip Hinge'),
  core('core', 'Core'),
  biceps('biceps', 'Biceps'),
  triceps('triceps', 'Triceps');

  const MovementPattern(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static MovementPattern fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown MovementPattern: "$value"', value);
  }
}

enum EquipmentTag {
  bodyweight('bodyweight', 'Bodyweight'),
  barbell('barbell', 'Barbell'),
  dumbbells('dumbbells', 'Dumbbells'),
  machines('machines', 'Machines'),
  cables('cables', 'Cables'),
  bench('bench', 'Bench'),
  pullupBar('pullup_bar', 'Pull-Up Bar'),
  resistanceBands('resistance_bands', 'Resistance Bands'),
  dipBars('dip_bars', 'Dip Bars');

  const EquipmentTag(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static EquipmentTag fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown EquipmentTag: "$value"', value);
  }
}

enum SetupRunSource {
  onboarding('onboarding', 'Initial Setup'),
  rerunSetup('rerun_setup', 'Setup Re-run'),
  planRegenerated('plan_regenerated', 'Plan Regenerated'),
  environmentSwitch('environment_switch', 'Environment Switch'),
  reactivated('reactivated', 'Plan Reactivated'),
  demoSeed('demo_seed', 'Demo Seed');

  const SetupRunSource(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static SetupRunSource fromDbValue(String value) {
    for (final entry in values) {
      if (entry.dbValue == value) return entry;
    }
    throw FormatException('Unknown SetupRunSource: "$value"', value);
  }
}

/// Default equipment checklist for a commercial gym profile (Section 5.3).
const List<EquipmentTag> kDefaultGymEquipment = <EquipmentTag>[
  EquipmentTag.barbell,
  EquipmentTag.dumbbells,
  EquipmentTag.machines,
  EquipmentTag.cables,
  EquipmentTag.bench,
  EquipmentTag.pullupBar,
  EquipmentTag.dipBars,
];

/// Default equipment checklist for a home profile (Section 5.3).
const List<EquipmentTag> kDefaultHomeEquipment = <EquipmentTag>[
  EquipmentTag.bodyweight,
  EquipmentTag.dumbbells,
  EquipmentTag.resistanceBands,
  EquipmentTag.pullupBar,
];
