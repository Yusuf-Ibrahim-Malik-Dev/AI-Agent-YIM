---
name: code-quality
description: SonarLint + StyleCop + Roslynator-style static analysis rulebook to detect bugs, code smells, security issues and maintainability problems. Use when writing, reviewing or refactoring code, or when the user asks for SonarLint, StyleCop, Roslynator, analyzers, code review, clean code or professional coding standards.
---

# Code Quality Analyzer

Jadikan ini standard default saat menulis atau mengubah kode. Tujuannya: kode yang
benar, aman, dan mudah dipelihara — bukan sekadar "jalan".

## Urutan kerja

1. Pahami konvensi project dulu (baca file konfigurasi yang ada: `.editorconfig`,
   `Directory.Build.props`, `eslint.config.*`, `pyproject.toml`, dll).
2. Analisis hanya file yang berubah / relevan. Jangan scan seluruh repo tanpa alasan.
3. Laporkan temuan **sebelum** mengubah kode, dikelompokkan per severity.
4. Perbaiki temuan yang nyata. Jangan mengorbankan logika bisnis demi aturan gaya.
5. Jika aturan bertentangan dengan konvensi project, konvensi project yang menang.
6. Verifikasi (build / test / lint) sebelum menyatakan selesai.

## Severity

| Level | Arti | Tindakan |
|---|---|---|
| BLOCKER | Bug, crash, kebocoran data, race condition, injection | Wajib diperbaiki |
| CRITICAL | Security hotspot, null deref, resource leak | Wajib diperbaiki |
| MAJOR | Code smell serius, duplikasi, kompleksitas tinggi | Harus diperbaiki |
| MINOR | Gaya, naming, redundansi | Perbaiki jika murah |
| INFO | Saran refactor opsional | Boleh diabaikan |

## Output format

```
[SEVERITY] RULE-ID — judul singkat
file:line — kenapa ini masalah
Saran: perbaikan konkret
```

## Aturan umum (semua bahasa)

### Korrekness & bug (SonarLint)
- **S2259** Jangan dereference nilai yang mungkin null. Validasi atau null-conditional.
- **S1481 / S1172 / S1854** Hapus variabel lokal, parameter, dan assignment yang tidak terpakai.
- **S2178** Pakai short-circuit (`||`, `&&`) daripada `|` / `&` pada boolean.
- **S3400** Method yang selalu mengembalikan konstanta itu smell — sederhanakan.
- **S3626** `return`/`continue`/`break` yang redundant di akhir blok — hapus.
- **S1118** Class statis/utilitas jangan punya constructor publik.
- **S2094** Class kosong tanpa fungsi — hapus.
- **S2699** Setiap test harus punya assertion.
- **S2486 / S2955** Jangan throw/ignore generic `Exception` tanpa konteks.
- **S3881 / S3925** Implementasi `IDisposable` / `ISerializable` harus benar (dispose pattern).
- **S3962** Field static hanya diubah di static constructor.
- **S3776** Pecah method dengan cognitive complexity tinggi.
- **S3251** Method `partial` harus punya implementasi.
- **S3900** Validasi argumen public method terhadap null.

### Keamanan
- Jangan pernah hardcode secret, token, password, atau koneksi string di source.
- Query SQL/NoSQL selalu parametrisasi (CA2100).
- Jangan log data sensitif (PII, credential, token).
- Validasi semua input eksternal di boundary (API, form, CLI, env).
- Hindari deserialisasi tipe tidak tepercaya.
- Cek resources (file/stream/koneksi) selalu dilepas lewat `using`/`try-finally`.

### Maintainability
- SATU method = SATU tanggung jawab. Method panjang → ekstrak helper.
- Hindari duplikasi logika (DRY). Tiga kemunculan → abstraksi.
- Nama harus menjelaskan maksud, bukan mekanisme (`GetUserById`, bukan `Get`).
- Lebih suka `const`/immutable untuk nilai yang tidak berubah (RCS1170).
- Braces selalu dipakai untuk `if`/`for`/`while` (RCS1001, csharp_prefer_braces).
- Sederhanakan LINQ/ekspresi berlebih (RCS1077, RCS1032, RCS1128).
- Nama method async diakhiri `Async` (RCS1046).
- Enum member eksplisit nilainya jika dipakai untuk penyimpanan/serialisasi (RCS1161).

### Gaya (StyleCop / Roslynator)
- Spasi sesuai `.editorconfig` (SA1000, SA1008, SA1028).
- Direktif `using`/import terurut, `System` lebih dulu.
- Elemen dipisahkan satu baris kosong (SA1516).
- Field readonly bila memungkinkan (dotnet_style_readonly_field).
- Hapus cast dan parentheses yang redundant (S2115, RCS1032).
- Exception punya constructor standar: parameterless, message, message+inner (RCS1194).
- Jangan sertakan header file / komentar dokumentasi wajib kecuali project memintanya
  (SA1600, SA1633 sengaja dimatikan di `.editorconfig` global).

## Bahasa lain

Aturan di atas konsepnya universal. Terjemahkan ke idiom bahasa yang dipakai:
- **TS/JS**: no `any`, gunakan `unknown` + narrowing; hindari `==`; `const` di atas `let`;
  tangani `Promise` rejection; jangan mutation tersembunyi.
- **Python**: type hints, context manager untuk resource, hindari `except: pass`,
  list comprehension saat lebih jelas, PEP 8.
- **Go**: cek semua `error`, jangan `panic` untuk control flow, goroutine punya exit path.

## Yang TIDAK boleh dilakukan
- Jangan menambah dependency / analyzer package baru tanpa izin.
- Jangan mengubah kontrak API pubblic tanpa alasan dan migrasi yang jelas.
- Jangan menonaktifkan rule demi "biar warning hilang" — perbaiki akarnya.
- Jangan klaim build/test lulus sebelum benar-benar dijalankan.
