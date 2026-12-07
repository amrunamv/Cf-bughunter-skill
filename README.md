# CF Bug Hunter (`cf-bug-hunter`)

Skill audit keamanan dan bug adversarial **Edge-to-Origin** yang menggabungkan audit infrastruktur & edge Cloudflare (`cloudflared` Tunnels, Workers/Pages, `wrangler.toml`, Origin-to-Edge trust, `CF-Connecting-IP` spoofing, caching/CORS) dengan pipeline adversarial **Hunter / Skeptic / Referee** milik `bug-hunter`.

## Prasyarat

- Skill `bug-hunter` terpasang di direktori sibling `../bug-hunter` atau salah satu direktori skill standar (`~/.gemini/config/skills/bug-hunter`, `~/.agents/skills/bug-hunter`, `~/.claude/skills/bug-hunter`, `~/.codex/skills/bug-hunter`, `~/.cursor/skills/bug-hunter`, `~/.config/opencode/skills/bug-hunter`, atau env `$BUG_HUNTER_DIR`).
- Node.js 22+ untuk menjalankan preflight dan triage deterministik.

## Instalasi

### Satu Perintah (Direkomendasikan)

```bash
curl -fsSL https://raw.githubusercontent.com/amrunamv/Cf-bughunter-skill/main/install.sh | bash
```

Skrip ini otomatis mendeteksi direktori skills agent Anda (`~/.gemini/config/skills`, `~/.claude/skills`, `~/.codex/skills`, `~/.cursor/skills`, `~/.config/opencode/skills`, atau `~/.agents/skills`), memasang `cf-bug-hunter`, serta mengecek/memasang `@codexstar/bug-hunter` jika belum ada.

Untuk menentukan direktori tujuan secara manual:

```bash
curl -fsSL https://raw.githubusercontent.com/amrunamv/Cf-bughunter-skill/main/install.sh | bash -s -- --dir ~/.agents/skills
```

### Manual (`git clone`)

```bash
# Antigravity / Gemini
git clone https://github.com/amrunamv/Cf-bughunter-skill.git ~/.gemini/config/skills/cf-bug-hunter

# Atau direktori generik lintas agent (~/.agents/skills)
git clone https://github.com/amrunamv/Cf-bughunter-skill.git ~/.agents/skills/cf-bug-hunter
```

## Cara Pemanggilan

Secara default, `cf-bug-hunter` berjalan dalam mode **scan-only + single-pass** (hanya membaca dan melaporkan, tanpa mengubah kode atau konfigurasi Cloudflare).

```text
/cf-bug-hunter                                  # audit repo saat ini + config cloudflare lokal
/cf-bug-hunter <path>                            # audit folder/file target + config edge terkait
/cf-bug-hunter --loop <path>                     # lanjutkan sampai semua antrean file selesai
/cf-bug-hunter --security-review <path>          # tambah dependency scan + threat model
/cf-bug-hunter --live <path>                     # sertakan inspeksi read-only status cloudflared/wrangler
/cf-bug-hunter --fix --approve <path>            # izinkan perbaikan kode yang lolos verifikasi Referee
```

## Alur Eksekusi (5 Fase)

1. **Preflight & Scope Resolution** — Validasi `SKILL_DIR` `bug-hunter` dan menyiapkan direktori `.bug-hunter/`.
2. **Cloudflare Edge & Origin-Trust Recon** — Mengaudit konfigurasi `cloudflared`, trust header (`CF-Connecting-IP`, `X-Forwarded-For`, `Cf-Access-Jwt-Assertion`), Workers/Pages (`wrangler.toml`/`wrangler.jsonc`), serta header caching & CORS. Hasil disimpan ke `.bug-hunter/cf-edge-context.json`.
3. **Bug Hunter Deterministic Triage** — Menjalankan `triage.cjs` untuk menentukan `scanOrder`, `riskMap`, dan `needsLoop` pada `.bug-hunter/triage.json`.
4. **Adversarial Code Audit** — Menjalankan fase **Recon → Hunter → Skeptic → Referee** dengan konteks batas kepercayaan Edge, menghasilkan verdict `REAL_BUG`, `NOT_A_BUG`, atau `MANUAL_REVIEW`.
5. **Cross-Layer Correlation & Report** — Menggabungkan temuan Edge Cloudflare dan audit kode menjadi laporan terpadu beserta cakupan dan batasan pass.

## Aturan Keamanan

- Mode `--live` hanya melakukan inspeksi **read-only** dan tidak pernah memutasi DNS, WAF, Tunnel, atau Worker produksi.
- Flag `--fix --approve` hanya berlaku untuk kode sumber yang lolos `Referee` (`REAL_BUG`) di dalam `fixer-scope.json`.
- API Token, Tunnel Token/Credentials JSON, `cert.pem`, private key, dan secret `.env` wajib selalu direduksi dari laporan dan artefak.

## Lisensi & Referensi

Lihat [SKILL.md](./SKILL.md) untuk instruksi lengkap eksekusi skill.
