# Panduan Menjalankan Proyek (SQL Server + SSMS)

Panduan ini menjelaskan cara menjalankan proyek dari nol sampai semua hasil analisis muncul di SSMS. Setiap langkah punya **hasil yang seharusnya muncul**, jadi kamu bisa langsung tahu kalau ada yang salah.

Total waktu: sekitar 15–20 menit. Proses memuat data sendiri hanya 2–4 menit.

---

## Langkah 0 — Prasyarat

1. **SQL Server 2017 atau lebih baru.** Edisi Express atau Developer (gratis) sudah cukup.
2. **SQL Server Management Studio (SSMS).**
3. Cek versi SQL Server-mu. Di SSMS, buka *New Query*, ketik lalu jalankan (F5):
   ```sql
   SELECT @@VERSION;
   ```
   Hasilnya harus menyebut **SQL Server 2017, 2019, 2022**, atau lebih baru. Kalau 2016 ke bawah, install SQL Server 2022 Express/Developer dulu.

---

## Langkah 1 — Salin file CSV ke `C:\olist_data\`

Perintah `BULK INSERT` membaca file **sebagai service SQL Server**, bukan sebagai akunmu. Service itu biasanya **tidak diizinkan** membaca folder `C:\Users\ASUS\Downloads\...`, sehingga muncul error *Access is denied*. Solusi paling mudah adalah menyalin CSV ke folder biasa di drive C.

**Cara A — File Explorer**
1. Buat folder baru `C:\olist_data`.
2. Salin **9 file CSV** dari
   `C:\Users\ASUS\Downloads\Mini Project\SQL\Brazilian E-Commerce Public Dataset by Olist`
   ke `C:\olist_data`.

**Cara B — PowerShell** (klik kanan Start → *Terminal* / *PowerShell*)
```powershell
New-Item -ItemType Directory -Force C:\olist_data
Copy-Item "C:\Users\ASUS\Downloads\Mini Project\SQL\Brazilian E-Commerce Public Dataset by Olist\*.csv" C:\olist_data\
Get-ChildItem C:\olist_data
```
Hasil yang benar: ada 9 file `.csv` di `C:\olist_data`.

> Kalau ingin memakai folder lain, ubah baris `DECLARE @DataPath ... = N'C:\olist_data\';` di `sql/02_load_staging.sql`.

---

## Langkah 2 — Buka SSMS dan sambungkan ke server

1. Buka SSMS. Di jendela *Connect to Server*:
   - **Server name**: `localhost` untuk Developer/Standard, atau `localhost\SQLEXPRESS` (bisa juga `.\SQLEXPRESS`) untuk Express.
   - **Authentication**: *Windows Authentication*.
   - Di SSMS versi 20 ke atas, centang **Trust server certificate** kalau muncul error sertifikat.
2. Klik **Connect**.

**Cara menjalankan setiap script** (dipakai di semua langkah berikutnya):
- `File → Open → File...` (Ctrl+O), lalu pilih file `.sql` dari folder `olist-sql-portfolio\sql\`.
- Tekan **F5** atau klik **Execute** untuk menjalankan seluruh file.
- Lihat tab **Results** (tabel hasil) dan tab **Messages** (pesan/error) di bagian bawah.

---

## Langkah 3 — `00_create_database.sql`

Membuat database `OlistEcommerce` dan tiga schema: `stg`, `olist`, `rpt`.

**Hasil yang benar:** satu baris berisi `database_name = OlistEcommerce`, versi SQL Server, dan `project_schemas = olist, rpt, stg` (urutannya bisa berbeda).

---

## Langkah 4 — `01_create_staging_tables.sql`

Membuat 9 tabel staging. Semua kolomnya teks, supaya proses impor tidak gagal karena format data.

**Hasil yang benar:** 9 baris tabel di schema `stg`.

---

## Langkah 5 — `02_load_staging.sql` (impor CSV)

1. Periksa baris `DECLARE @DataPath NVARCHAR(400) = N'C:\olist_data\';` dan pastikan sesuai dengan folder dari Langkah 1.
2. Tekan F5 dan tunggu 1–3 menit. File geolocation (1 juta baris) adalah yang paling lama.

**Hasil yang benar:** tabel status dengan 9 baris, dan **semua kolom `status` = `OK`**:

| file | expected_rows |
|---|---:|
| olist_customers_dataset.csv | 99,441 |
| olist_sellers_dataset.csv | 3,095 |
| product_category_name_translation.csv | 71 |
| olist_products_dataset.csv | 32,951 |
| olist_orders_dataset.csv | 99,441 |
| olist_order_items_dataset.csv | 112,650 |
| olist_order_payments_dataset.csv | 103,886 |
| olist_order_reviews_dataset.csv | 99,224 |
| olist_geolocation_dataset.csv | 1,000,163 |

Di tab Messages juga ada tulisan *All 9 files loaded with the expected row counts.*

Kalau ada yang `FAILED` atau `ROW MISMATCH`, **jangan lanjut**. Baca bagian [Troubleshooting](#troubleshooting).

---

## Langkah 6 — `03_create_clean_tables.sql`

Membuat 9 tabel bersih di schema `olist`, lengkap dengan primary key, foreign key, CHECK constraint, dan index.

**Hasil yang benar:** 9 tabel. `order_items` punya 3 foreign key; `orders`, `order_payments`, `order_reviews`, dan `products` masing-masing punya 1.

---

## Langkah 7 — `04_transform_load.sql` (pembersihan data)

Membersihkan data dan mengubah tipe datanya dari staging ke tabel bersih. Semuanya berjalan dalam **satu transaksi**: kalau ada satu error, tidak ada data yang berubah. Waktu jalan sekitar 30–90 detik.

**Hasil yang benar:** pesan *Transform & load finished successfully.* dan jumlah baris berikut:

| table_name | row_count |
|---|---:|
| olist.customers | 99,441 |
| olist.sellers | 3,095 |
| olist.product_category_translation | 73 |
| olist.products | 32,951 |
| olist.orders | 99,441 |
| olist.order_items | 112,650 |
| olist.order_payments | 103,886 |
| olist.order_reviews | 99,224 |
| olist.geolocation_zip | 19,010 |

`product_category_translation` berisi 73 baris: 71 dari file asli ditambah 2 kategori yang hilang dari file terjemahan.

---

## Langkah 8 — `05_data_quality_checks.sql`

Script ini hanya membaca data, tidak mengubah apa pun. Hasilnya muncul dalam beberapa tabel; scroll ke bawah di tab Results untuk melihat semuanya.

**Hasil yang benar:**
1. Tabel pertama (**L01–L14**): semua `status = PASS`.
2. Tabel kedua (**23 temuan**) harus sama dengan `docs/data_quality_report.md`, misalnya K01 = 789, G01 = 261,831, T01 = 8.
3. Tabel ketiga berisi daftar 31 kota penjual yang dibersihkan.
4. Tabel keempat berisi jumlah order per bulan.

---

## Langkah 9 — `06_create_views.sql`

Membuat 3 view yang dipakai semua analisis.

**Hasil yang benar:**

| view_name | row_count |
|---|---:|
| rpt.vw_order_summary | 99,441 |
| rpt.vw_order_items_enriched | 112,650 |
| rpt.vw_customer_summary | 94,983 |

---

## Langkah 10 — Analisis (`07` sampai `10`)

Ada 20 pertanyaan bisnis (Q1–Q20). Untuk membaca hasilnya satu per satu:
1. Buka file, misalnya `07_analysis_sales.sql`.
2. **Blok (highlight)** satu query, mulai dari komentar `Q1.` sampai sebelum `GO`.
3. Tekan F5. Hanya query yang diblok yang akan jalan.

Kamu juga bisa menekan F5 tanpa memblok apa pun untuk menjalankan semua query di file sekaligus.

**Titik cek, untuk memastikan hasilmu sama dengan README:**

| Query | Kolom | Nilai yang benar |
|---|---|---|
| Q1 | orders / customers | 98,199 / 94,983 |
| Q1 | product_revenue | 13,494,400.74 |
| Q1 | avg_review_score / late_delivery_pct | 4.12 / 6.77 |
| Q2 | bulan 2017-11, revenue | 1,003,862.14 |
| Q3 | revenue_growth_pct | 138.28 |
| Q4 | peringkat 1 | health_beauty, 1,255,695.13 |
| Q8 | repeat_rate_pct | 3.04 |
| Q11 | median_delivery_days | 10.2 |
| Q13 | avg_review_score Late / On time | 2.27 / 4.29 |
| Q17 | Top 1% of sellers, revenue_share_pct | 26.18 |
| Q19 | credit_card, value_share_pct | 78.47 |

Kalau semua angka di atas cocok, berarti proyekmu berjalan persis seperti yang didokumentasikan.

**Menyimpan hasil query:** klik kanan pada tabel hasil, lalu pilih **Save Results As...** (CSV) atau **Copy with Headers** untuk ditempel ke Excel.

---

## Langkah 11 — Unggah ke GitHub

1. Di github.com, klik **New repository** dan beri nama `olist-sql-portfolio`. Pilih **Public**, lalu jangan centang "Add a README" (README sudah ada).
2. Unggah isi folder `olist-sql-portfolio`. Ada dua cara:
   - **Lewat web:** di halaman repo, klik *uploading an existing file*, lalu seret semua file dan folder (`sql`, `docs`, `images`, `data`, `README.md`, `HOW_TO_RUN.md`, `.gitignore`). Klik *Commit changes*.
   - **Lewat GitHub Desktop:** *File → Add local repository*, pilih folder proyek, lalu *Publish repository*.
3. **Jangan unggah file CSV.** `.gitignore` sudah mengecualikannya, tapi kalau kamu unggah lewat web, pastikan tidak ikut terseret.
4. Buka halaman repo dan cek README. Grafik dan diagram ERD (Mermaid) harus tampil.
5. Opsional: di profil GitHub, klik *Customize your pins* dan pin repo ini. Tambahkan juga link LinkedIn atau email di bagian **Author** pada README.

---

## Troubleshooting

**`Operating system error code 5 (Access is denied)`** saat Langkah 5
Service SQL Server tidak bisa membaca folder data.
- Pastikan CSV ada di `C:\olist_data` (Langkah 1), bukan di folder Downloads.
- Kalau masih gagal, cari nama akun service dengan query ini:
  ```sql
  SELECT servicename, service_account FROM sys.dm_server_services;
  ```
  Lalu klik kanan folder `C:\olist_data` → *Properties* → *Security* → *Edit* → *Add*. Ketik nama akun tadi (misalnya `NT Service\MSSQLSERVER` atau `NT Service\MSSQL$SQLEXPRESS`), klik *Check Names*, beri izin **Read**, lalu jalankan ulang script 02.

**`Operating system error code 3` / `Cannot bulk load because the file ... could not be opened`**
Path atau nama file salah. Cek `@DataPath` (harus diakhiri `\`) dan pastikan nama file persis seperti di tabel Langkah 5.

**`ROW MISMATCH`, atau error `Msg 4879 ... invalid column value in CSV data file`** untuk satu file
Akhir baris (line ending) file itu berbeda dari yang dipakai di script.
1. Di `02_load_staging.sql`, cari baris file tersebut di tabel `@files`.
2. Tukar nilai `'0x0a'` dengan `'0x0d0a'`, atau sebaliknya.
3. Jalankan ulang script 02.

**Kalau file reviews tetap gagal dimuat** (file ini berisi komentar dengan baris baru di dalamnya), pakai wizard SSMS:
1. Klik kanan database `OlistEcommerce` → *Tasks* → **Import Flat File...**
2. Pilih `C:\olist_data\olist_order_reviews_dataset.csv`. Isi *New table name* `tmp_reviews` dan schema `dbo`.
3. Di halaman *Modify Columns*, ubah **semua Data Type menjadi `nvarchar(4000)`**, lalu klik *Finish*.
4. Jalankan:
   ```sql
   USE OlistEcommerce;
   TRUNCATE TABLE stg.order_reviews;
   INSERT INTO stg.order_reviews SELECT * FROM dbo.tmp_reviews;
   SELECT COUNT(*) FROM stg.order_reviews;   -- harus 99224
   DROP TABLE dbo.tmp_reviews;
   ```
5. Lanjut ke Langkah 6. Jangan jalankan ulang script 02, karena script itu akan mengosongkan tabel lagi.

**Error `TRANSLATE ... must contain an equal number of characters`, atau huruf seperti `Ã¡` muncul** saat Langkah 7
File `.sql` terbaca dengan encoding yang salah. Semua file disimpan sebagai UTF-8 dengan BOM, jadi biasanya ini tidak terjadi. Kalau terjadi:
1. Tutup file 04.
2. Buka lagi lewat *File → Open → File...*. Klik panah kecil di tombol **Open**, pilih **Open With... → SQL Query Editor with Encoding → Unicode (UTF-8)**.
3. Jalankan ulang.

**Error `Violation of PRIMARY KEY` atau `FOREIGN KEY` saat Langkah 7**
Data staging tidak sesuai dengan file asli, misalnya ada file yang dimuat dua kali secara manual. Jalankan ulang script 02, lalu 04.

**`Invalid object name 'rpt.vw_order_summary'`** saat menjalankan analisis
Script 06 belum dijalankan, atau terhapus karena script 03 dijalankan ulang. Jalankan script 06 lagi.

**Ingin mengulang dari awal?** Semua script aman dijalankan ulang. Untuk benar-benar mulai bersih:
```sql
USE master;
ALTER DATABASE OlistEcommerce SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
DROP DATABASE OlistEcommerce;
```
Setelah itu mulai lagi dari Langkah 3.
