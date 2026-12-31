---
name: web-app-security-audit
description: Run a security audit of a web app codebase (Django, Node/Next.js, n8n, vibe-coded apps): secrets, auth, access control, XSS, headers, deps, with ranked findings and fixes.
---

# Web App Security Audit

Audit a web application area by area, with evidence for every finding. Never claim something is secure without showing the code, config or tool output that proves it. If an area can't be checked (code or config not available), say so plainly and list it under "Not verified" — never assume it's fine.

## 0. Scope first

- Identify the stack (Django, Flask, Node/Express, Next.js, Laravel, n8n, Supabase/Firebase, etc.), hosting (Vercel, VPS, Docker), and database.
- List entry points: public pages, API routes, admin panels, webhooks, background jobs.
- Note what you can't see (server config, hosting dashboard, production env vars) and ask the user for it only if it blocks a critical check.

## 1. Run real tools before reading code

Run whatever applies and install if missing. Report each tool's output summary.

- Secrets in code and Git history: `gitleaks detect --source . -v` (or `trufflehog git file://.`)
- Python deps: `pip-audit` ; Node deps: `npm audit --omit=dev` (or `pnpm audit`)
- Django: `python manage.py check --deploy` (with production settings)
- Static analysis: `bandit -r .` (Python), `semgrep --config auto` (any language) if available
- Exposed files: check `.gitignore` and the repo for `.env`, `*.sqlite3`, `*.sql`, `*.bak`, `*.pem`, `*.key`, `node_modules`, `__pycache__`, debug logs, backups

## 2. Area-by-area checks

For each area: state PASS / FAIL / NOT VERIFIED, with file:line evidence.

1. **Secrets & env vars** — No API keys, tokens, DB passwords or SECRET_KEY in code or Git history. Secrets loaded from env. Client-side bundles (NEXT_PUBLIC_*, VITE_*, REACT_APP_*) contain no private keys. Leaked secrets must be ROTATED, not just deleted.
2. **Authentication** — Passwords hashed with bcrypt/argon2/PBKDF2 (never MD5/SHA1/plain). Session cookies Secure, HttpOnly, SameSite. Login has rate limiting / lockout. Password reset tokens expire and are single-use.
3. **Access control (highest priority)** — Every route and API endpoint checks the user is logged in AND allowed to access *that specific object*. Test for IDOR: can user A read/edit user B's record by changing an ID in the URL or body? Admin routes require admin role server-side (hidden URLs are not protection). Check Django views use `get_object_or_404(Model, pk=..., owner=request.user)` or equivalent; DRF has permission_classes; Supabase/Firebase rules are not open.
4. **Input handling & injection** — No raw SQL built from user input (`.raw()`, `.extra()`, f-strings in queries). Forms validated server-side. File uploads restrict type/size and aren't served as executable.
5. **XSS** — No `|safe`, `mark_safe`, `dangerouslySetInnerHTML`, `v-html`, `innerHTML` on user-controlled data without sanitising (bleach/DOMPurify).
6. **CSRF** — CSRF protection on for all state-changing requests; no blanket `@csrf_exempt`.
7. **Rate limiting** — Login, signup, password reset, contact forms, OTP and expensive/AI endpoints are rate-limited.
8. **API & CORS** — CORS not `*` with credentials; allowed origins listed explicitly. APIs return only needed fields (no password hashes, internal IDs, other users' data).
9. **Security headers** — HSTS, X-Content-Type-Options, X-Frame-Options or CSP frame-ancestors, Referrer-Policy, a Content-Security-Policy. If the site is live, suggest checking at securityheaders.com.
10. **Debug & config** — DEBUG off in production; ALLOWED_HOSTS set; no stack traces or verbose errors shown to users; admin path not default where practical; default credentials removed.
11. **Database access** — DB not publicly reachable; app uses a least-privilege DB user; backups exist and aren't in a public location.
12. **Dependencies & dead code** — Known-vulnerable packages flagged with fix versions. Unused packages, test routes, sample/demo endpoints removed.

## 3. Stack-specific extras

**Django**: `SECRET_KEY` from env; `SECURE_SSL_REDIRECT`, `SESSION_COOKIE_SECURE`, `CSRF_COOKIE_SECURE`, `SECURE_HSTS_SECONDS` set; `/admin/` protected (strong passwords, ideally 2FA or moved path); media uploads not executable; `DEBUG_PROPAGATE_EXCEPTIONS` off.

**Next.js / Vercel**: server actions and API routes check auth; no secrets in `NEXT_PUBLIC_*`; preview deployments not exposing production data; middleware protects private routes.

**n8n**: editor UI behind login (and ideally not publicly exposed); webhooks verify a secret header or signature (e.g. Meta/WhatsApp `X-Hub-Signature-256`); credentials stored in n8n credentials, not hardcoded in Code nodes; `N8N_ENCRYPTION_KEY` set and backed up; instance version up to date.

## 4. Fixing

- Propose fixes as concrete diffs. Apply them only when the user approves.
- Never rotate keys, change production settings, or push commits without the user's go-ahead.
- After fixing, re-run the relevant tool or check to prove the fix works.

## 5. Report format

End with a ranked report:

- **Critical** — exploitable now (leaked secrets, IDOR, no auth on admin/API, DEBUG on in prod)
- **High** — serious but needs conditions (missing rate limits on login, weak CORS, vulnerable deps with known exploits)
- **Medium / Nice-to-have** — headers, hardening, cleanup
- **Not verified** — what couldn't be checked and what's needed to check it

Each finding: what's wrong, file:line evidence, why it matters (one line), and the fix.
