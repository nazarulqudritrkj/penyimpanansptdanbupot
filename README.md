# TaxVault Indonesia — Arsip Dokumen Pajak (SPT & Bupot)

Aplikasi web penyimpanan dan manajemen arsip dokumen pajak (SPT Masa, SPT Tahunan, Bupot PPh 21/23/4(2)/15/26, dan Lampiran) berbasis **Flutter Web** dan **Supabase**.

## 1. Setup Supabase

1. Buat project baru di [Supabase Dashboard](https://supabase.com/dashboard).
2. Buka **SQL Editor**, salin seluruh isi [`supabase/schema.sql`](supabase/schema.sql), lalu jalankan.
3. Buat user pertama di **Authentication → Users**, lalu jadikan Admin lewat SQL Editor:
   ```sql
   update public.user_profiles
   set role = 'admin'
   where email = 'admin@perusahaananda.co.id';
   ```
4. Deploy Edge Function `create-tax-zip`:
   ```bash
   npm i -g supabase
   supabase login
   supabase link --project-ref YOUR_PROJECT_REF
   supabase functions deploy create-tax-zip
   ```

## 2. Konfigurasi Flutter Web

Salin `.env.example` sebagai referensi. Flutter Web menggunakan `--dart-define`:

```bash
# Mode Demo Lokal (tanpa Supabase, data in-memory siap dicoba):
flutter run -d chrome

# Mode Live Supabase:
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY \
  --dart-define=SUPABASE_STORAGE_BUCKET=tax-vault \
  --dart-define=SUPABASE_ZIP_FUNCTION=create-tax-zip
```

## 3. Build Production

```bash
flutter build web --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY \
  --dart-define=SUPABASE_STORAGE_BUCKET=tax-vault \
  --dart-define=SUPABASE_ZIP_FUNCTION=create-tax-zip
```

Hasil build berada di folder `build/web/`.

## 4. Keamanan & Best Practices

- Bucket `tax-vault` bersifat **privat**. Tidak ada URL publik permanen.
- Unduh file tunggal & ZIP menggunakan **Signed URL** berbatas waktu (10 menit).
- Role-based access (`admin`, `staff_pajak`, `viewer`) ditegakkan di database melalui **Row Level Security (RLS)**.
- Untuk pembersihan otomatis ZIP sementara di `_temp_exports/`, jadwalkan cron cleanup via Supabase `pg_cron` atau Edge Function terjadwal setiap 24 jam.
