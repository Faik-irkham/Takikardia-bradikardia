import '../entities/arrhythmia_warning_entity.dart';
import '../entities/health_metric_entity.dart';

/// Menilai peringatan jantung berdasarkan metrik terbaru.
///
/// Menghasilkan peringatan dengan satu atau lebih kategori klinis:
///   - Takikardia (HR istirahat > 100 bpm)
///   - Bradikardia (HR istirahat < 60 bpm)
///   - Aritmia (irama tidak teratur / variabilitas tinggi)
///
/// SpO2 rendah dan suhu tubuh tinggi juga ikut menaikkan level peringatan
/// sebagai konteks tambahan, namun tidak menambah kategori klinis jantung.
class ArrhythmiaWarningAssessor {
  const ArrhythmiaWarningAssessor();

  static const Duration _recentWindow = Duration(minutes: 10);
  static const Duration _trendWindow = Duration(minutes: 5);

  // ─── Ambang batas HR (bpm) ────────────────────────────────────────────────
  // Mengikuti kriteria klinis umum:
  // - Takikardia istirahat: > 100 bpm (berat > 130, ekstrem >= 150)
  // - Bradikardia istirahat: < 60 bpm (berat < 50, ekstrem <= 40)
  static const double _tachycardiaMild = 100; // > 100 bpm
  static const double _tachycardiaModerate = 120;
  static const double _tachycardiaSevere = 130;
  static const double _tachycardiaExtreme = 150;

  static const double _bradycardiaMild = 60; // < 60 bpm
  static const double _bradycardiaModerate = 55;
  static const double _bradycardiaSevere = 50;
  static const double _bradycardiaExtreme = 40;

  // Aritmia: fluktuasi HR antar pembacaan berdekatan atau rentang 5 menit.
  static const double _rhythmJumpBpm = 25; // perubahan mendadak
  static const double _rhythmRangeBpm = 30; // spread min–max 5 menit

  ArrhythmiaWarningEntity assess(List<HealthMetricEntity> metrics) {
    if (metrics.isEmpty) {
      return const ArrhythmiaWarningEntity.none();
    }

    final assessedAt = metrics
        .map((metric) => metric.timestamp)
        .reduce((a, b) => a.isAfter(b) ? a : b);

    final recentMetrics = metrics
        .where(
          (metric) => assessedAt.difference(metric.timestamp) <= _recentWindow,
        )
        .toList(growable: false);

    final heartRates =
        recentMetrics
            .where((metric) => metric.type == HealthMetricType.heartRate)
            .toList(growable: false)
          ..sort((left, right) => left.timestamp.compareTo(right.timestamp));

    final oxygenLevels =
        recentMetrics
            .where((metric) => metric.type == HealthMetricType.oxygenSaturation)
            .toList(growable: false)
          ..sort((left, right) => left.timestamp.compareTo(right.timestamp));

    final temperatures =
        recentMetrics
            .where((metric) => metric.type == HealthMetricType.bodyTemperature)
            .toList(growable: false)
          ..sort((left, right) => left.timestamp.compareTo(right.timestamp));

    if (heartRates.isEmpty && oxygenLevels.isEmpty && temperatures.isEmpty) {
      return const ArrhythmiaWarningEntity.none();
    }

    final reasons = <String>[];
    final categories = <ArrhythmiaWarningCategory>{};
    var level = ArrhythmiaWarningLevel.none;

    // ─── Heart rate: takikardia / bradikardia / aritmia ─────────────────────
    if (heartRates.isNotEmpty) {
      final latestHeartRate = heartRates.last.value;
      final previousHeartRate = heartRates.length > 1
          ? heartRates[heartRates.length - 2].value
          : latestHeartRate;
      final recentHeartRateValues = heartRates
          .where(
            (metric) => assessedAt.difference(metric.timestamp) <= _trendWindow,
          )
          .map((metric) => metric.value)
          .toList(growable: false);
      final averageHeartRate = recentHeartRateValues.isEmpty
          ? latestHeartRate
          : recentHeartRateValues.reduce((a, b) => a + b) /
                recentHeartRateValues.length;
      final recentMinHeartRate = recentHeartRateValues.isEmpty
          ? latestHeartRate
          : recentHeartRateValues.reduce((a, b) => a < b ? a : b);
      final recentMaxHeartRate = recentHeartRateValues.isEmpty
          ? latestHeartRate
          : recentHeartRateValues.reduce((a, b) => a > b ? a : b);
      final heartRateDelta = (latestHeartRate - previousHeartRate).abs();

      // Takikardia
      if (latestHeartRate >= _tachycardiaExtreme) {
        categories.add(ArrhythmiaWarningCategory.tachycardia);
        level = _max(level, ArrhythmiaWarningLevel.critical);
        reasons.add(
          'Takikardia ekstrem: ${latestHeartRate.toStringAsFixed(0)} bpm (batas normal istirahat 60–100 bpm).',
        );
      } else if (latestHeartRate >= _tachycardiaSevere) {
        categories.add(ArrhythmiaWarningCategory.tachycardia);
        level = _max(level, ArrhythmiaWarningLevel.high);
        reasons.add(
          'Takikardia berat: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      } else if (latestHeartRate >= _tachycardiaModerate) {
        categories.add(ArrhythmiaWarningCategory.tachycardia);
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add(
          'Takikardia sedang: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      } else if (latestHeartRate > _tachycardiaMild) {
        categories.add(ArrhythmiaWarningCategory.tachycardia);
        level = _max(level, ArrhythmiaWarningLevel.low);
        reasons.add(
          'Takikardia ringan: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      }

      // Bradikardia
      if (latestHeartRate <= _bradycardiaExtreme) {
        categories.add(ArrhythmiaWarningCategory.bradycardia);
        level = _max(level, ArrhythmiaWarningLevel.critical);
        reasons.add(
          'Bradikardia ekstrem: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      } else if (latestHeartRate <= _bradycardiaSevere) {
        categories.add(ArrhythmiaWarningCategory.bradycardia);
        level = _max(level, ArrhythmiaWarningLevel.high);
        reasons.add(
          'Bradikardia berat: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      } else if (latestHeartRate <= _bradycardiaModerate) {
        categories.add(ArrhythmiaWarningCategory.bradycardia);
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add(
          'Bradikardia sedang: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      } else if (latestHeartRate < _bradycardiaMild) {
        categories.add(ArrhythmiaWarningCategory.bradycardia);
        level = _max(level, ArrhythmiaWarningLevel.low);
        reasons.add(
          'Bradikardia ringan: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      }

      // Aritmia: irama tak teratur / variabilitas tinggi.
      if (heartRateDelta >= _rhythmJumpBpm) {
        categories.add(ArrhythmiaWarningCategory.arrhythmia);
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add(
          'Perubahan denyut mendadak ${heartRateDelta.toStringAsFixed(0)} bpm antar pembacaan.',
        );
      }

      if (recentMaxHeartRate - recentMinHeartRate >= _rhythmRangeBpm) {
        categories.add(ArrhythmiaWarningCategory.arrhythmia);
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add(
          'Variabilitas denyut 5 menit terakhir tinggi '
          '(${(recentMaxHeartRate - recentMinHeartRate).toStringAsFixed(0)} bpm).',
        );
      }

      // Rata-rata tetap tinggi → memperkuat level takikardia.
      if (averageHeartRate >= _tachycardiaSevere) {
        categories.add(ArrhythmiaWarningCategory.tachycardia);
        level = _max(level, ArrhythmiaWarningLevel.high);
        reasons.add(
          'Rata-rata denyut 5 menit terakhir tetap tinggi '
          '(${averageHeartRate.toStringAsFixed(0)} bpm).',
        );
      }
    }

    // ─── SpO2 & suhu: konteks pendukung, menaikkan level saja. ──────────────
    if (oxygenLevels.isNotEmpty) {
      final latestOxygen = oxygenLevels.last.value;

      if (latestOxygen <= 90) {
        level = _max(level, ArrhythmiaWarningLevel.critical);
        reasons.add('SpO2 sangat rendah: ${latestOxygen.toStringAsFixed(0)}%.');
      } else if (latestOxygen <= 93) {
        level = _max(level, ArrhythmiaWarningLevel.high);
        reasons.add('SpO2 rendah: ${latestOxygen.toStringAsFixed(0)}%.');
      } else if (latestOxygen <= 95) {
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add('SpO2 mulai turun: ${latestOxygen.toStringAsFixed(0)}%.');
      }
    }

    if (temperatures.isNotEmpty) {
      final latestTemperature = temperatures.last.value;

      if (latestTemperature >= 39.5) {
        level = _max(level, ArrhythmiaWarningLevel.critical);
        reasons.add(
          'Suhu tubuh sangat tinggi: ${latestTemperature.toStringAsFixed(1)}°C.',
        );
      } else if (latestTemperature >= 38.5) {
        level = _max(level, ArrhythmiaWarningLevel.high);
        reasons.add(
          'Suhu tubuh tinggi: ${latestTemperature.toStringAsFixed(1)}°C.',
        );
      } else if (latestTemperature >= 37.8) {
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add(
          'Suhu tubuh mulai naik: ${latestTemperature.toStringAsFixed(1)}°C.',
        );
      }
    }

    if (level == ArrhythmiaWarningLevel.none) {
      return const ArrhythmiaWarningEntity.none();
    }

    return ArrhythmiaWarningEntity(
      level: level,
      title: _titleFor(level, categories),
      message: _messageFor(level, categories),
      reasons: reasons.isEmpty
          ? ['Belum ada pola berisiko yang terdeteksi.']
          : reasons,
      assessedAt: assessedAt,
      categories: categories,
    );
  }

  ArrhythmiaWarningLevel _max(
    ArrhythmiaWarningLevel current,
    ArrhythmiaWarningLevel candidate,
  ) {
    return candidate.index > current.index ? candidate : current;
  }

  String _titleFor(
    ArrhythmiaWarningLevel level,
    Set<ArrhythmiaWarningCategory> categories,
  ) {
    if (level == ArrhythmiaWarningLevel.none) {
      return 'Tidak ada peringatan aktif';
    }

    final prefix = switch (level) {
      ArrhythmiaWarningLevel.low => 'Pantau',
      ArrhythmiaWarningLevel.elevated => 'Waspada',
      ArrhythmiaWarningLevel.high => 'Peringatan',
      ArrhythmiaWarningLevel.critical => 'Kritis',
      ArrhythmiaWarningLevel.none => 'Tidak ada',
    };

    if (categories.isEmpty) {
      // Tidak ada kategori jantung, hanya SpO2/suhu.
      return switch (level) {
        ArrhythmiaWarningLevel.low => 'Pola perlu dipantau',
        ArrhythmiaWarningLevel.elevated => 'Waspada: tanda vital perlu dicek',
        ArrhythmiaWarningLevel.high => 'Peringatan: tanda vital berisiko',
        ArrhythmiaWarningLevel.critical => 'Kritis: segera evaluasi medis',
        ArrhythmiaWarningLevel.none => 'Tidak ada peringatan aktif',
      };
    }

    final labels = categories.map(categoryLabel).join(' + ');
    return '$prefix: $labels';
  }

  String _messageFor(
    ArrhythmiaWarningLevel level,
    Set<ArrhythmiaWarningCategory> categories,
  ) {
    final base = switch (level) {
      ArrhythmiaWarningLevel.none =>
        'Pemantauan berjalan normal. Lanjutkan pengukuran untuk melihat perubahan pola berikutnya.',
      ArrhythmiaWarningLevel.low =>
        'Ada variasi ringan yang sebaiknya dipantau kembali.',
      ArrhythmiaWarningLevel.elevated =>
        'Ada pola denyut yang tidak biasa. Istirahat dan ulangi pengukuran dalam beberapa menit.',
      ArrhythmiaWarningLevel.high =>
        'Pola denyut dan/atau tanda vital perlu diwaspadai. Jika ada gejala, segera cari bantuan medis.',
      ArrhythmiaWarningLevel.critical =>
        'Indikasi sangat tidak normal. Jika ada pusing, nyeri dada, sesak, atau lemas, cari bantuan medis sekarang.',
    };

    if (categories.isEmpty) return base;

    final hints = <String>[];
    if (categories.contains(ArrhythmiaWarningCategory.tachycardia)) {
      hints.add('detak jantung terlalu cepat');
    }
    if (categories.contains(ArrhythmiaWarningCategory.bradycardia)) {
      hints.add('detak jantung terlalu lambat');
    }
    if (categories.contains(ArrhythmiaWarningCategory.arrhythmia)) {
      hints.add('irama tidak teratur');
    }

    return '$base Terdeteksi: ${hints.join(', ')}.';
  }
}
