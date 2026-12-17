# sm-heart-bradi

Penelitian pemantauan takikardia dan bradikardia pada *low-end wearable* melalui Google Health Connect — Program Studi Magister Informatika, Universitas Ahmad Dahlan.

## Isi repositori

| Folder | Isi |
|---|---|
| `health_data/` | Aplikasi pemantauan (Flutter, Clean Architecture + BLoC) |
| `fitcloud_flutter/`, `fitcloud_spike/` | Uji coba integrasi SDK FitCloud |

Logika peringatan takikardia, bradikardia, dan aritmia berada di
`health_data/lib/src/domain/services/arrhythmia_warning_assessor.dart`.

## Konfigurasi

Isi URL dan kunci Supabase di
`health_data/lib/src/core/config/supabase_config.dart` sebelum menjalankan
aplikasi. Kunci penandatangan rilis (`key.properties` dan `*.jks`) disimpan di
luar repositori.
