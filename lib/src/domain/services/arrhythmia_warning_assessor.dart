import '../entities/arrhythmia_warning_entity.dart';
import '../entities/health_metric_entity.dart';

class ArrhythmiaWarningAssessor {
  const ArrhythmiaWarningAssessor();

  static const Duration _recentWindow = Duration(minutes: 10);
  static const Duration _trendWindow = Duration(minutes: 5);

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
    var level = ArrhythmiaWarningLevel.none;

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

      if (latestHeartRate >= 145 || latestHeartRate <= 40) {
        level = _max(level, ArrhythmiaWarningLevel.critical);
        reasons.add(
          'Detak jantung sangat ekstrem: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      } else if (latestHeartRate >= 130 || latestHeartRate <= 45) {
        level = _max(level, ArrhythmiaWarningLevel.high);
        reasons.add(
          'Detak jantung berada di zona berisiko: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      } else if (latestHeartRate >= 110 || latestHeartRate <= 50) {
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add(
          'Detak jantung di luar rentang normal istirahat: ${latestHeartRate.toStringAsFixed(0)} bpm.',
        );
      }

      if (heartRateDelta >= 30) {
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add(
          'Perubahan denyut cepat dalam pembacaan terbaru (${heartRateDelta.toStringAsFixed(0)} bpm).',
        );
      }

      if (recentMaxHeartRate - recentMinHeartRate >= 35) {
        level = _max(level, ArrhythmiaWarningLevel.elevated);
        reasons.add('Variasi denyut dalam 5 menit terakhir cukup besar.');
      }

      if (averageHeartRate >= 125) {
        level = _max(level, ArrhythmiaWarningLevel.high);
        reasons.add('Rata-rata denyut 5 menit terakhir tetap tinggi.');
      }
    }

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
      title: _titleFor(level),
      message: _messageFor(level),
      reasons: reasons.isEmpty
          ? ['Belum ada pola berisiko yang terdeteksi.']
          : reasons,
      assessedAt: assessedAt,
    );
  }

  ArrhythmiaWarningLevel _max(
    ArrhythmiaWarningLevel current,
    ArrhythmiaWarningLevel candidate,
  ) {
    return candidate.index > current.index ? candidate : current;
  }

  String _titleFor(ArrhythmiaWarningLevel level) {
    return switch (level) {
      ArrhythmiaWarningLevel.none => 'Tidak ada peringatan aktif',
      ArrhythmiaWarningLevel.low => 'Pola perlu dipantau',
      ArrhythmiaWarningLevel.elevated => 'Waspada: pola denyut tidak biasa',
      ArrhythmiaWarningLevel.high => 'Peringatan: pola berisiko terdeteksi',
      ArrhythmiaWarningLevel.critical => 'Kritis: segera evaluasi medis',
    };
  }

  String _messageFor(ArrhythmiaWarningLevel level) {
    return switch (level) {
      ArrhythmiaWarningLevel.none =>
        'Pemantauan berjalan normal. Lanjutkan pengukuran untuk melihat perubahan pola berikutnya.',
      ArrhythmiaWarningLevel.low =>
        'Ada variasi ringan yang sebaiknya dipantau kembali.',
      ArrhythmiaWarningLevel.elevated =>
        'Ada pola denyut yang tidak biasa. Istirahat dan ulangi pengukuran dalam beberapa menit.',
      ArrhythmiaWarningLevel.high =>
        'Pola denyut dan/atau SpO2 perlu diwaspadai. Jika ada gejala, segera cari bantuan medis.',
      ArrhythmiaWarningLevel.critical =>
        'Indikasi sangat tidak normal. Jika ada pusing, nyeri dada, sesak, atau lemas, cari bantuan medis sekarang.',
    };
  }
}
