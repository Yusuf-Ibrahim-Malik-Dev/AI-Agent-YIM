# OpenCode Portable Backup & Installer

Paket ini memindahkan **seluruh setup OpenCode** dari komputer ini ke komputer/laptop baru
tanpa konfigurasi manual satu per satu.

## Yang ikut dipindahkan

| Komponen | Lokasi asal |
|---|---|
| Konfigurasi utama (model, provider, MCP, plugin list, token-optimization) | `~/.config/opencode/opencode.jsonc` |
| Gaya AI / aturan kerja / workflow hemat token | `~/.config/opencode/AGENTS.md` |
| Agents | `~/.config/opencode/agent/` |
| Commands | `~/.config/opencode/command/` |
| Plugins (analyzers, agent-tree, event-graph) | `~/.config/opencode/plugins/` |
| Theme | `~/.config/opencode/themes/` + `cli.json` + `tui.json` |
| Skill global | `~/.config/opencode/skill/`, `~/.opencode/skills/`, `~/.agents/skills/` |
| State UI + model favorit/recent | `~/.local/state/opencode/kv.json`, `model.json` |
| Baseline formatting | `~/.editorconfig` |
| Paket global npm | `@opencode/cli` (OpenCode v2), `@colbymchenry/codegraph`, `rea-agents`, `ui-ux-pro-max-cli` |

## Yang TIDAK disertakan (sengaja)

- `auth.json`, `mcp-auth.json`, token/secret, API key → demi keamanan.
- Database sesi/riwayat chat (1,5 GB) → kecuali dibuat dengan `-IncludeSessions`.
- `prompt-history.jsonl` dan `service.json` (riwayat prompt & runtime lokal).
- Cache, log, snapshot, tool-output → dibuat ulang otomatis.

Versi OpenCode dan paket global dipatok dari `manifest.json` supaya hasil install
memakai versi yang sama dengan sumber. Riwayat chat dan kredensial tetap perlu
dipulihkan manual (login ulang / `-IncludeSessions`).

Karena kredensial tidak ikut, setelah install cukup login ulang **bila diperlukan**:

```powershell
opencode auth login                              # provider opencode / openrouter
opencode mcp auth graphify                       # opsional (MCP graphify default nonaktif)
```

> Model gratis `opencode/*` (mis. `deepseek-v4.1-flash-free`) tetap jalan tanpa kredensial.

## Cara pakai di komputer BARU

1. Pastikan **Node.js LTS** terpasang (`node -v`). Bila belum ada, installer bisa mencoba
   memasangnya otomatis lewat `winget` (lihat langkah 3, opsi `-InstallPrereqs`).
2. Salin folder `opencode-backup` (atau ekstrak `opencode-backup-*.zip`) ke komputer baru.
3. Buka PowerShell di folder tersebut, lalu jalankan salah satu:

   ```powershell
   # Cara paling mudah (double-click juga bisa):
   .\Install.cmd

   # Atau langsung, termasuk auto-install Node.js bila belum ada:
   powershell -ExecutionPolicy Bypass -File .\install.ps1 -InstallPrereqs
   ```

4. Tutup terminal lama, buka terminal **baru**, lalu verifikasi:

   ```powershell
   opencode --version
   opencode
   ```

Selama instalasi, folder lama (jika ada) otomatis dibackup ke
`<nama>.opencode-bak-<timestamp>` sehingga aman. Installer juga memverifikasi
SHA256 payload terhadap `manifest.json` sebelum menyalin; bila rusak, instalasi
dibatalkan.

### Opsi installer

| Opsi | Fungsi |
|---|---|
| `-TargetHome <path>` | Pasang ke home lain (default `%USERPROFILE%`). |
| `-SkipGlobalNpm` | Jangan install paket global npm. |
| `-SkipNpmInstall` | Jangan `npm install` dependency plugin. |
| `-SkipVerify` | Lewati verifikasi SHA256 payload (tidak disarankan). |
| `-InstallPrereqs` | Coba install Node.js LTS via winget bila belum ada. |
| `-NoBackup` | Timpa folder lama tanpa membuat backup. |

Exit code installer: `0` sukses, `1` ada langkah gagal. Jangan anggap sukses bila
muncul pesan `[!]`/`TIDAK lengkap`.

## Cara memperbarui backup (di komputer ini)

Setelah mengubah config/models/skills, jalankan ulang:

```powershell
.\Backup.cmd
# atau
powershell -ExecutionPolicy Bypass -File .\backup.ps1
```

Hasil: `payload/` diperbarui, `manifest.json` dibuat ulang, dan ZIP baru
`opencode-backup-<tanggal>.zip` muncul di folder induk.

Ingin sekalian membawa riwayat chat? Tambahkan `-IncludeSessions` (ukuran besar).
Backup sesi memakai snapshot SQLite konsisten (`VACUUM INTO`) sehingga aman walau
OpenCode sedang berjalan; bila Node.js tidak tersedia, file disalin mentah dan
sebaiknya tutup OpenCode dulu.

## Verifikasi

```powershell
.\Verify.cmd
# cek sekaligus hasil instalasi di home aktif:
powershell -ExecutionPolicy Bypass -File .\verify.ps1 -TargetHome $env:USERPROFILE
```

Verifier mencocokkan SHA256 tiap file dengan `manifest.json` dan memastikan tidak ada
file rahasia yang ikut terbawa. Verifier mengembalikan exit code `1` bila ada file
hilang/berubah atau file rahasia terdeteksi.

## Struktur paket

```
opencode-backup/
├─ install.ps1 / Install.cmd
├─ backup.ps1  / Backup.cmd
├─ verify.ps1  / Verify.cmd
├─ manifest.json
├─ README.md
└─ payload/
   ├─ config/            -> ~/.config/opencode
   ├─ opencode/          -> ~/.opencode (skills + package.json)
   ├─ agents/            -> ~/.agents (skills)
   ├─ state/             -> ~/.local/state/opencode (kv.json, model.json)
   ├─ editorconfig       -> ~/.editorconfig
   └─ sessions/          -> (opsional) ~/.local/share/opencode
```
