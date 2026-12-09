---
description: Jalankan analisis SonarLint/StyleCop/Roslynator pada perubahan working tree.
agent: code-reviewer
---

Jalankan review static analysis pada perubahan saat ini ($ARGUMENTS) memakai skill `code-quality`.

Fokus: bug potensial, security hotspot, null/resource handling, kompleksitas, duplikasi, dan konsistensi gaya sesuai `.editorconfig` project.

Laporkan temuan per severity dengan `file:line` dan saran perbaikan konkret. Jangan mengubah file.
