import 'package:equatable/equatable.dart';

enum ArrhythmiaWarningLevel { none, low, elevated, high, critical }

class ArrhythmiaWarningEntity extends Equatable {
  const ArrhythmiaWarningEntity({
    required this.level,
    required this.title,
    required this.message,
    required this.reasons,
    required this.assessedAt,
  });

  const ArrhythmiaWarningEntity.none()
    : level = ArrhythmiaWarningLevel.none,
      title = 'Tidak ada peringatan aktif',
      message =
          'Pemantauan berjalan normal. Lanjutkan pengukuran untuk melihat perubahan pola berikutnya.',
      reasons = const [],
      assessedAt = null;

  final ArrhythmiaWarningLevel level;
  final String title;
  final String message;
  final List<String> reasons;
  final DateTime? assessedAt;

  bool get hasAlert => level != ArrhythmiaWarningLevel.none;

  @override
  List<Object?> get props => [level, title, message, reasons, assessedAt];
}
