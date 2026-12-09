<!-- CODEGRAPH_START -->
## CodeGraph

In repositories indexed by CodeGraph (a `.codegraph/` directory exists at the repo root), reach for it BEFORE grep/find or reading files when you need to understand or locate code:

- **MCP tool** (when available): `codegraph_codegraph_explore` answers most code questions in one call — the relevant symbols' verbatim source plus the call paths between them, including dynamic-dispatch hops grep can't follow. Name a file or symbol in the query to read its current line-numbered source. If it's listed but deferred, load it by name via tool search.
- **Shell** (always works): `codegraph explore "<symbol names or question>"` prints the same output.

If there is no `.codegraph/` directory, skip CodeGraph entirely — indexing is the user's decision.

OpenCode puts the MCP server's key in front of each tool's name, so it lists this tool as `codegraph_codegraph_explore` where other agents list `codegraph_explore`; if the server is registered under another key, that key replaces the first `codegraph_`.
<!-- CODEGRAPH_END -->

## Agent workflow (foundation)

Ikuti `AGENT_WORKFLOW.md` di repo bila ada. Urutan: pahami scope → baca instruksi relevan → identifikasi file → pilih tool seperlunya → baca bagian yang perlu → ubah sekecil mungkin → verifikasi terarah → lapor ringkas (Task, Files changed, Tools used, Verification, Notes).

Tool: default-nya HANYA CodeGraph (untuk relasi/dampak/alur). Graphify/Uiverse/ui-ux-pro nonaktif dan hanya diaktifkan saat tugas benar-benar butuh, setelah konfirmasi user (lihat "Kebijakan MCP"). Pilih yang paling ringan, jangan jalankan semua tool di awal, jangan mengarang command/kapabilitas.

Hemat token: jangan baca seluruh repo, jangan ulang pencarian yang sama, batasi keluaran tool, dokumentasi baru/refactor di luar scope hanya jika diminta. Test terarah dulu, perluas bila risikonya menuntut. Jangan korbankan akurasi, keamanan, atau verifikasi.

Gaya jawaban (hemat token): langsung ke inti, tanpa basa-basi/pembuka/penutup. Jangan ulang penjelasan yang tak diminta. Baca/grep seperlunya, bukan seluruh repo. Kalau butuh detail, tanya dulu. Ringkas dulu, perluas hanya jika diminta.

Implementasi: ikuti konvensi project, jangan tambah dependency/ganti tech tanpa alasan, jaga kontrak API & business rule, perhatikan validasi/otorisasi/keamanan/logging/error. Jangan klaim build/test sukses sebelum dijalankan.

Graphify auth: `opencode mcp auth graphify` (jangan minta token di chat). Perubahan config/agent tidak hot-reload — restart opencode.

## Kebijakan MCP (hemat token)
- **Default aktif: HANYA `codegraph`.** `graphify`, `uiverse`, dan `ui-ux-pro` di-set `enabled: false` di `~/.config/opencode/opencode.jsonc` karena skema tool-nya di-inject ke setiap request (bisa belasan ribu token, bahkan untuk "hello").
- Jangan mengaktifkan MCP lain atas inisiatif sendiri. Saat tugas benar-benar butuh (arsitektur/knowledge graph → `graphify`; referensi komponen/desain UI → `uiverse` atau `ui-ux-pro`), jelaskan kebutuhan + opsi, lalu **minta konfirmasi user dulu**.
- Baru setelah user setuju: ubah `enabled` menjadi `true` (khusus `graphify`: `mcp.graphify.enabled: true`) di config, lalu ingatkan user untuk **restart opencode** (config tidak hot-reload).
- Setelah tugas selesai, sarankan menonaktifkannya lagi agar token tetap hemat.
- MCP remote (`graphify`) butuh auth: `opencode mcp auth graphify`; jangan pernah minta token di chat.

## Professional coding foundation (EditorConfig + analyzer)
- Formatting baseline ada di `~/.editorconfig` (fallback global). `.editorconfig` di root project selalu menang — jangan Menimpa konvensi project.
- Setiap kali menulis/ mengubah kode, terapkan skill `code-quality` (aturan SonarLint, StyleCop, Roslynator, CA/IDE): cari bug, security issue, code smell, dan masalah maintainability.
- Sebelum menyatakan selesai pada perubahan non-trivial, jalankan `/review` atau subagent `code-reviewer` untuk satu pass analisis statis.
- Analisis bersifat advisory: perbaiki masalah nyata, jangan memaksakan aturan gaya yang bertentangan dengan konvensi project.
- Jangan menonaktifkan rule hanya untuk menghilangkan warning — perbaiki akar masalahnya. Selalu verifikasi dengan build/test/lint yang tersedia.

## Penegakan standar otomatis (.NET)
- Plugin `analyzers` menjalankan `dotnet build` dengan paket Roslynator, StyleCop, dan SonarAnalyzer yang di-inject lewat `plugins/analyzers/analyzers.props` (project tidak diubah).
- Setiap `edit`/`write` pada file `.cs` akan menambahkan blok `[standards]` ke output tool berisi temuan analyzer untuk file tersebut.
- Wajib perbaiki semua temuan `[standards]` (error dan warning) sebelum menyatakan tugas selesai. Jangan menonaktifkan atau men-suppress rule untuk meloloskan build.
- Project bisa opt-out dengan `<OpenCodeAnalyzers>false</OpenCodeAnalyzers>`; hormati pilihan itu. Project non-SDK (mis. .NET Framework lama) dilewati otomatis.
