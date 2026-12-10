import '../../../core/error/health_failures.dart';

class HealthDataNormalizer {
  const HealthDataNormalizer._();

  /// Normalisasi dan deduplikasi data mentah
  static List<Map<String, Object?>> normalizeAndDeduplicate(
    List<Map<String, Object?>> rows,
  ) {
    try {
      final dedup = <String, Map<String, Object?>>{};
      for (final row in rows) {
        final key =
            '${row['type']}|${row['timestamp']}|${row['source']}|${row['value']}';
        dedup[key] = row;
      }

      final result = dedup.values.toList(growable: false)
        ..sort(
          (a, b) => (a['timestamp'] as int).compareTo(b['timestamp'] as int),
        );

      return result;
    } catch (error) {
      throw DataNormalizationFailure('Gagal menormalisasi data: $error');
    }
  }
}
