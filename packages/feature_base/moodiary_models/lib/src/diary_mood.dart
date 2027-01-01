enum DiaryMood {
  awful(1),
  bad(2),
  okay(3),
  good(4),
  great(5),
  angry(1),
  tired(2),
  nervous(2),
  calm(4),
  excited(5),
  moved(5);

  const DiaryMood(this.score);

  /// How pleasant the mood is, on the original five-level scale used by
  /// insights. More than one mood can share a score.
  final int score;

  /// The stable storage code. Unlike [score], this is unique for every mood.
  int get code => index + 1;

  static DiaryMood? fromName(String? name) => values.asNameMap()[name];

  static DiaryMood? fromCode(int? code) {
    if (code == null || code < 1 || code > values.length) return null;
    return values[code - 1];
  }

  static DiaryMood? fromScore(int? score) {
    if (score == null || score < 1 || score > 5) return null;
    return values[score - 1];
  }
}

/// Scene tags for legacy imports. Callers resolve these in the UI locale.
enum LegacyMoodScene { study, work, travel, sports, food, slacking }

class LegacyMood {
  final DiaryMood? mood;
  final LegacyMoodScene? scene;

  const LegacyMood(this.mood, [this.scene]);

  static LegacyMood? fromName(String? name) => switch (name) {
    'fulfilled' || 'love' => const LegacyMood(.great),
    'positive' => const LegacyMood(.good),
    'neutral' => const LegacyMood(null),
    'negative' ||
    'anxious' ||
    'tired' ||
    'speechless' ||
    'sick' => const LegacyMood(.bad),
    'angry' => const LegacyMood(.awful),
    'study' => const LegacyMood(null, .study),
    'work' => const LegacyMood(null, .work),
    'travel' => const LegacyMood(null, .travel),
    'sports' => const LegacyMood(null, .sports),
    'food' => const LegacyMood(null, .food),
    'slacking' => const LegacyMood(null, .slacking),
    _ => null,
  };
}
