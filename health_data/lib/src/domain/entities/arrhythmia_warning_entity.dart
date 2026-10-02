import 'package:equatable/equatable.dart';

/// Tingkat keparahan peringatan.
enum ArrhythmiaWarningLevel { none, low, elevated, high, critical }

/// Kategori klinis peringatan jantung.
///
/// Mengikuti terminologi kardiologi standar:
///   - [tachycardia]: detak jantung istirahat > 100 bpm.
///   - [bradycardia]: detak jantung istirahat < 60 bpm.
///   - [arrhythmia]: irama tidak teratur / variabilitas tinggi walau rata-rata
///     masih dalam rentang normal.
enum ArrhythmiaWarningCategory { tachycardia, bradycardia, arrhythmia }

class ArrhythmiaWarningEntity extends Equatable {
  const ArrhythmiaWarningEntity({
    required this.level,
    required this.title,
    required this.message,
    required this.reasons,
    required this.assessedAt,
    this.categories = const <ArrhythmiaWarningCategory>{},
  });

  const ArrhythmiaWarningEntity.none()
    : level = ArrhythmiaWarningLevel.none,
      title = 'Tidak ada peringatan aktif',
      message =
          'Pemantauan berjalan normal. Lanjutkan pengukuran untuk melihat perubahan pola berikutnya.',
      reasons = const [],
      assessedAt = null,
      categories = const <ArrhythmiaWarningCategory>{};

  final ArrhythmiaWarningLevel level;
  final String title;
  final String message;
  final List<String> reasons;
  final DateTime? assessedAt;

  /// Kategori klinis yang terdeteksi (bisa lebih dari satu, misal
  /// takikardia disertai aritmia).
  final Set<ArrhythmiaWarningCategory> categories;

  bool get hasAlert => level != ArrhythmiaWarningLevel.none;

  bool get hasTachycardia =>
      categories.contains(ArrhythmiaWarningCategory.tachycardia);
  bool get hasBradycardia =>
      categories.contains(ArrhythmiaWarningCategory.bradycardia);
  bool get hasArrhythmia =>
      categories.contains(ArrhythmiaWarningCategory.arrhythmia);

  /// Label ringkas untuk judul peringatan berdasarkan kategori aktif.
  String get categorySummary {
    final labels = categories.map(categoryLabel).toList();
    if (labels.isEmpty) return '';
    if (labels.length == 1) return labels.first;
    return labels.join(' + ');
  }

  @override
  List<Object?> get props =>
      [level, title, message, reasons, assessedAt, categories];
}

/// Label Bahasa Indonesia untuk kategori.
String categoryLabel(ArrhythmiaWarningCategory category) {
  return switch (category) {
    ArrhythmiaWarningCategory.tachycardia => 'Takikardia',
    ArrhythmiaWarningCategory.bradycardia => 'Bradikardia',
    ArrhythmiaWarningCategory.arrhythmia => 'Aritmia',
  };
}
