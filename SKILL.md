---
name: cf-bug-hunter
description: "Combined Cloudflare Edge/Infra audit + Bug Hunter adversarial code audit (Hunter/Skeptic/Referee). Use when auditing apps behind Cloudflare (cloudflared Tunnels, Workers/Pages, wrangler.toml, WAF/Zero Trust, Origin-to-Edge trust, CF-Connecting-IP spoofing, cache/CORS misconfigs) together with source-code bug hunting. Triggers on: cf-bug-hunter, audit cloudflare, cloudflare bug hunter, edge-to-origin audit, audit tunnel + kode."
---

# CF Bug Hunter — Edge-to-Origin Adversarial Audit

`cf-bug-hunter` menggabungkan **audit infrastruktur & edge Cloudflare** dengan **precision-first adversarial code audit** milik `bug-hunter`.

Tujuan utamanya adalah menangkap bug yang lolos jika hanya mengecek kode saja atau Cloudflare saja, serta menekan *false positive* dengan memberi konteks *trust boundary* Edge ke fase **Recon**, **Hunter**, **Skeptic**, dan **Referee**.

## Defaults & Cara Pemanggilan Cepat

Default-nya adalah **scan-only + single-pass** (hanya membaca dan melaporkan, tidak mengubah kode maupun konfigurasi Cloudflare).

Contoh pemanggilan:
```text
/cf-bug-hunter                                  # audit repo saat ini + config cloudflare lokal
/cf-bug-hunter <path>                            # audit folder/file target + config edge terkait
/cf-bug-hunter --loop <path>                     # lanjutkan sampai semua antrean file selesai
/cf-bug-hunter --security-review <path>          # tambah dependency scan + threat model
/cf-bug-hunter --live <path>                     # sertakan pengecekan read-only status cloudflared/wrangler (tanpa mutasi)
/cf-bug-hunter --fix --approve <path>            # izinkan perbaikan kode yang lolos verifikasi Referee
```

Aturan izin mengikuti `bug-hunter`:
- `--live` hanya mengizinkan inspeksi **read-only** (mis. `cloudflared tunnel list`, `wrangler whoami`, cek header/DNS pasif). Dilarang mengubah DNS, WAF, Tunnel, atau Worker di produksi.
- Flag mutasi kode (`--fix --approve`, `--autonomous`, `--auto-commit`) hanya berlaku untuk kode sumber yang lolos `Referee` (`REAL_BUG`) dan berada dalam `fixer-scope.json`, **bukan** untuk state live Cloudflare.
- **Redaksi Rahasia:** Jangan pernah menuliskan API Token, Tunnel Token/Credentials JSON, `cert.pem`, private key, atau secret `.env` ke dalam laporan atau artefak.

---

## Alur Eksekusi (5 Fase)

```text
1. Preflight & Scope Resolution
2. Cloudflare Edge & Origin-Trust Recon  ──► .bug-hunter/cf-edge-context.json
3. Bug Hunter Deterministic Triage       ──► .bug-hunter/triage.json
4. Adversarial Code Audit (Recon -> Hunter -> Skeptic -> Referee)
5. Cross-Layer Correlation & Unified Report
```

### Fase 1: Preflight & Scope Resolution
1. Resolve `BUG_HUNTER_DIR` secara dinamis (urutan prioritas):
   - Env var `$BUG_HUNTER_DIR` jika disetel.
   - Direktori sibling `../bug-hunter` relatif terhadap lokasi `SKILL.md` ini.
   - Direktori skill standar lintas agent: `~/.gemini/config/skills/bug-hunter`, `~/.agents/skills/bug-hunter`, `~/.claude/skills/bug-hunter`, `~/.codex/skills/bug-hunter`, `~/.cursor/skills/bug-hunter`, `~/.config/opencode/skills/bug-hunter`.
   - Jika belum ditemukan, hentikan dengan pesan jelas agar `bug-hunter` dipasang terlebih dahulu.
2. Pastikan Node.js 22+ tersedia, lalu jalankan preflight Bug Hunter:
   ```bash
   node "$BUG_HUNTER_DIR/scripts/run-bug-hunter.cjs" preflight \
     --skill-dir "$BUG_HUNTER_DIR"
   ```
3. Siapkan direktori artefak `.bug-hunter/payloads` dan `.bug-hunter/domains`.

### Fase 2: Cloudflare Edge & Origin-Trust Audit (Lokal + Opsional Read-Only Live)
Periksa konfigurasi dan pola kode terkait Cloudflare di target workspace (serta konfigurasi tunnel lokal bila relevan & dalam scope yang diminta):

1. **Cloudflare Tunnel (`cloudflared`):**
   - Cari file `config.yml`, `config.yaml`, `docker-compose*.yml`, atau manifest Kubernetes yang menjalankan `cloudflared`.
   - Periksa **ingress rules**:
     - Apakah ada wildcard hostname (`*.domain`) atau catch-all yang mengarah ke service sensitif/internal (mis. admin panel, database UI, metrics `/metrics`, phpMyAdmin) tanpa Cloudflare Access?
     - Apakah service internal menggunakan HTTP polos di loopback vs jaringan publik, dan apakah `noTLSVerify: true` dipakai sembarangan?
     - Apakah token tunnel (`--token` / `TUNNEL_TOKEN`) di-hardcode di repo atau `docker-compose.yml`?
2. **Origin Protection & Header Trust (`CF-Connecting-IP` / `X-Forwarded-For`):**
   - Cek reverse proxy (Nginx, Caddy, Traefik, Express `trust proxy`, Fastify, Flutter/backend middleware) di kode target:
     - Apakah aplikasi langsung mempercayai `CF-Connecting-IP`, `True-Client-IP`, atau `X-Forwarded-For` untuk rate-limiting, audit log, atau bypass auth?
     - Apakah origin server membatasi akses hanya dari Cloudflare IP / Authenticated Origin Pulls (mTLS) / Tunnel-only (bind `127.0.0.1`), atau masih bisa ditembak langsung via IP origin (bypass WAF & spoofing IP)?
3. **Cloudflare Workers / Pages (`wrangler.toml`, `wrangler.jsonc`, `_headers`, `_redirects`):**
   - Periksa binding (`kv_namespaces`, `r2_buckets`, `d1_databases`, `durable_objects`, `ai`, `vars`):
     - Apakah ada secret sensitif ditaruh di `[vars]` plaintext alih-alih `wrangler secret`?
     - Apakah `compatibility_date` / `node_compat` usang?
     - Di kode Worker/Pages Function: cek validasi JWT/Cloudflare Access (`Cf-Access-Jwt-Assertion` harus diverifikasi signature-nya ke JWKS team domain, bukan sekadar `decode` atau cek keberadaan header).
     - Cek `fetch(request)` di Worker terhadap **SSRF** atau **Open Redirect** ke URL internal/metadata.
4. **Caching, CORS, & Security Headers:**
   - Cek apakah endpoint API privat/terautentikasi mengembalikan `Cache-Control: public` atau tidak menyertakan `private, no-store` + `Vary: Authorization, Cookie` (risiko Web Cache Deception / kebocoran data antar-user di CDN Cloudflare).
   - Cek konfigurasi CORS (`Access-Control-Allow-Origin: *` bersamaan dengan `Access-Control-Allow-Credentials: true`, atau refleksi `Origin` tanpa allowlist ketat).
5. **Mode `--live` (Opsional, Read-Only):**
   - Hanya jika user meminta `--live`: jalankan perintah inspeksi pasif (mis. `cloudflared tunnel info`, `wrangler deployments list`, cek HTTP response headers `cf-ray`, `cf-cache-status`, `strict-transport-security`). Jika tidak ada kredensial/akses jaringan, catat sebagai `needs-validation` — jangan menebak.

Simpan ringkasan temuan dan *trust boundary* edge ke `.bug-hunter/cf-edge-context.json` (dan/atau `.bug-hunter/cf-edge-context.md`) dengan skema ringkas:
- `edgeSurface`: daftar komponen Cloudflare yang terdeteksi (`tunnel`, `workers`, `pages`, `origin-proxy`, `none`).
- `trustBoundaries`: header yang dipercaya, proteksi origin, status Cloudflare Access.
- `edgeFindings`: temuan konfigurasi edge beserta bukti file & baris.

### Fase 3: Bug Hunter Deterministic Triage
Jalankan triage standar Bug Hunter pada `<TARGET_PATH>`:
```bash
node "$BUG_HUNTER_DIR/scripts/triage.cjs" scan "<TARGET_PATH>" \
  --output .bug-hunter/triage.json
```
- Hormati `strategy`, `scanOrder`, `riskMap`, `SOURCE_TOKEN_BUDGET`, dan `needsLoop` dari `triage.json`.
- Jika `needsLoop: true` dan user tidak meminta `--loop`, beri peringatan jujur bahwa audit berjalan dalam mode *single-pass* dan sarankan `/cf-bug-hunter --loop <path>` untuk cakupan penuh.

### Fase 4: Adversarial Code Audit (Diperkaya Konteks Edge)
Baca instruksi role dari `"$BUG_HUNTER_DIR/skills/<role>/SKILL.md"` secara progresif dan jalankan:
1. **Recon:** Gabungkan arsitektur kode dengan `.bug-hunter/cf-edge-context.json`. Tandai setiap endpoint yang menerima header Cloudflare (`CF-Connecting-IP`, `Cf-Access-Jwt-Assertion`, `CF-IPCountry`) atau mengirim header cache.
2. **Hunter:** Cari bug runtime, logic, concurrency, dan security pada kode sumber produksi sesuai `scanOrder`, termasuk bug yang berinteraksi dengan Edge (mis. IP spoofing via header fallback, cache poisoning, missing Access JWT verification, SSRF di Worker, race condition pada endpoint tanpa rate-limit efektif).
3. **Skeptic:** Tantang setiap klaim Hunter menggunakan kode aktual dan konteks Edge. Contoh:
   - *Jangan* langsung menganggap aman hanya karena "ada Cloudflare WAF" jika IP origin terbuka atau rute tidak lewat Access.
   - *Evaluasi* apakah mitigasi Edge benar-benar menutup vektor serangan atau masih bisa di-bypass (mis. lewat endpoint lain, metode HTTP lain, atau direct origin).
4. **Referee:** Tetapkan verdict final independen: `REAL_BUG`, `NOT_A_BUG`, atau `MANUAL_REVIEW`.

### Fase 5: Cross-Layer Correlation & Laporan Terpadu
Gabungkan hasil `bug-hunter` (`.bug-hunter/scan-report.json` & `.bug-hunter/report.md`) dengan temuan Edge Cloudflare (`.bug-hunter/cf-edge-context.json`).

Sajikan laporan akhir yang jelas membedakan:
1. **Ringkasan Edge-to-Origin (Cloudflare Surface):** Status Tunnel, Origin Protection, Access/JWT, Workers/Pages, Caching/CORS.
2. **Confirmed Bugs (`REAL_BUG`):** Dikelompokkan berdasarkan tingkat keparahan (`Critical` / `High` / `Medium` / `Low`) lengkap dengan jalur serang dari Edge ke Kode serta bukti file + baris.
3. **Rekomendasi Perbaikan Lengkap (Wajib Terstruktur):** Untuk setiap `REAL_BUG` (dan item `MANUAL_REVIEW` yang relevan), **wajib** sertakan panduan perbaikan yang lengkap dan langsung dapat dieksekusi:
   - **Urutan Prioritas Lapisan:** Origin/Infra (Docker/Firewall/Bind IP) → Edge/Reverse Proxy (`cloudflared`/Nginx/Worker) → Kode Sumber Aplikasi → Dashboard Cloudflare.
   - **Target File & Baris:** Daftar seluruh file terkait (termasuk duplikasi pola yang sama di file lain).
   - **Contoh Perubahan Konkret:** Snippet kode atau konfigurasi yang spesifik (bukan sekadar saran umum).
   - **Langkah Verifikasi:** Perintah build, test, atau uji ulang setelah perbaikan diterapkan.
   - **Checklist Dashboard Cloudflare:** Item verifikasi seperti mode SSL/TLS (*Full (Strict)*), status DNS (*Proxied*), Access/WAF, dan Cache Rules.
4. **Dismissed / Mitigated (`NOT_A_BUG`):** Alasan disproval berdasarkan bukti kode atau proteksi edge yang terverifikasi.
5. **Manual Review / Needs Validation:** Item yang membutuhkan pengecekan dashboard Cloudflare atau verifikasi live.
6. **Cakupan & Batasan:** Jelaskan secara jujur file apa yang tercakup dalam pass ini, dan sarankan `--loop` atau `--live` jika ada bagian yang belum tercakup.
