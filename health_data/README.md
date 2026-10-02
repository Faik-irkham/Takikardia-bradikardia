# Health Data Sync Middleware (Flutter)

Middleware aplikasi Flutter untuk sinkronisasi data kesehatan dari platform OS health:

- Android: Google Health Connect
- iOS: Apple HealthKit (melalui package health)

Proyek ini menerapkan Clean Architecture + BLoC, dengan fokus sinkronisasi data 24 jam terakhir untuk metrik kesehatan.

## Fitur Utama

- Sinkronisasi data kesehatan 24 jam terakhir.
- Arsitektur berlapis (Domain, Data, Presentation).
- State management menggunakan flutter_bloc.
- Penanganan error terstruktur (permission, fetch, normalisasi, HC unavailable).
- Normalisasi + deduplikasi data menggunakan Isolate agar UI tetap responsif.
- UI status sinkronisasi dengan loading, sukses, gagal, dan empty state.

## Tech Stack

- Flutter (Dart SDK ^3.11.1)
- flutter_bloc
- equatable
- health
- intl

## Struktur Proyek Inti

- [lib/src/domain](lib/src/domain)
- [lib/src/data](lib/src/data)
- [lib/src/presentation](lib/src/presentation)
- [lib/src/core/error](lib/src/core/error)

Entry point aplikasi:

- [lib/main.dart](lib/main.dart)
- [lib/src/app.dart](lib/src/app.dart)

## Dukungan Platform

Android:

- Menggunakan Google Health Connect.
- Wajib `minSdk = 26` (sudah diset di konfigurasi Android).
- Membutuhkan permission health yang relevan di AndroidManifest.

iOS:

- Akses Apple HealthKit melalui package health.
- Konfigurasi capability/permission iOS mengikuti kebutuhan deployment Anda.

## Prasyarat

- Flutter SDK terpasang.
- Perangkat Android dengan Health Connect terpasang/aktif (untuk pengujian Android).
- Xcode + provisioning (jika menjalankan di iOS).

## Menjalankan Proyek

1. Install dependency:

```bash
flutter pub get
```

2. Jalankan aplikasi:

```bash
flutter run
```

3. Cek static analysis:

```bash
flutter analyze
```

4. Jalankan test:

```bash
flutter test
```

## Alur Singkat Aplikasi

1. User menekan tombol sinkronisasi.
2. Presentation layer mengirim event ke BLoC.
3. BLoC memanggil use case di Domain layer.
4. Data layer mengambil data dari health provider.
5. Data dinormalisasi + deduplikasi.
6. BLoC emit state baru dan UI diperbarui.

## Dokumentasi Arsitektur

- Domain layer: [docs/domain-layer.md](docs/domain-layer.md)
- Data layer: [docs/data-layer.md](docs/data-layer.md)
- Presentation layer: [docs/presentation-layer.md](docs/presentation-layer.md)
- Diagram HTML: [web/diagram-arsitektur-hdt.html](web/diagram-arsitektur-hdt.html)

## Catatan Implementasi Saat Ini

- Tipe metrik yang aktif saat ini:
  - Heart Rate
  - Steps
- Untuk menambah metrik baru, perlu update di:
  - pemetaan enum/domain
  - tracked types pada repository data
  - mapping model/UI
