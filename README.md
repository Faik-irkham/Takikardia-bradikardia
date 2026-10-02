# sm-heart-bradi

Penelitian pemantauan takikardia dan bradikardia pada *low-end wearable* melalui Google Health Connect — Program Studi Magister Informatika, Universitas Ahmad Dahlan.

## Isi repositori

| Folder / file | Isi |
|---|---|
| `health_data/` | Aplikasi pemantauan (Flutter, Clean Architecture + BLoC) |
| `fitcloud_flutter/`, `fitcloud_spike/` | Uji coba integrasi SDK FitCloud |
| `data/` | Ekspor basis data Supabase dan skrip analisis Paper 1B |
| `NASKAH-*.md`, `*.docx` | Naskah paper |
| `PROTOKOL-PENGUMPULAN-DATA.md` | Protokol studi prospektif ambang adaptif |

## Menjalankan analisis Paper 1B

```bash
cd data
python3 analisis_paper1b.py
```

Keluaran (tabel, gambar, ringkasan) tersimpan di `data/hasil_1b/`.
