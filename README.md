# Supabase Auth & Security Skill (`supabase-auth`)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Agent Skills Spec](https://img.shields.io/badge/Agent_Skills-Standard-emerald.svg)](skills/supabase-auth/SKILL.md)
[![Supabase Auth](https://img.shields.io/badge/Supabase_Auth-@supabase%2Fssr_%7C_PKCE_%7C_MFA_aal2-3ECF8E.svg)](skills/supabase-auth/SKILL.md)
[![Works With](https://img.shields.io/badge/Works_With-Claude_Code_%7C_Cursor_%7C_Windsurf_%7C_Antigravity_%7C_Copilot_%7C_Codex_%7C_Cline_%7C_Roo-black.svg)](#quick-install)

A token-efficient, Progressive Disclosure AI Agent Skill and cross-IDE rule pack ([`jobjab-dev/supabase-auth-skill`](https://github.com/jobjab-dev/supabase-auth-skill)) for building and auditing secure **Supabase Auth** authentication on Web applications (`@supabase/ssr`), structured for future Mobile and Desktop extensions.

---

## Progressive Disclosure Architecture

The core [`SKILL.md`](skills/supabase-auth/SKILL.md) stays ultra-concise (68 lines) and routes the agent to load **only** the reference file needed for the active task:

| File | Scope |
|---|---|
| [`skills/supabase-auth/SKILL.md`](skills/supabase-auth/SKILL.md) | Core rules, Routing Rule, Anti-Patterns table, Pre-Completion Security Checklist |
| [`references/email-password.md`](skills/supabase-auth/references/email-password.md) | `@supabase/ssr` (`getAll`/`setAll`), Sign Up/In + Turnstile, `/auth/confirm`, Password Reset, Open Redirect guard |
| [`references/oauth-social.md`](skills/supabase-auth/references/oauth-social.md) | Google & Facebook PKCE OAuth, `/auth/callback` (`exchangeCodeForSession`), `linkIdentity`/`unlinkIdentity` |
| [`references/phone-otp.md`](skills/supabase-auth/references/phone-otp.md) | Strict E.164 normalization, SMS OTP, Cloudflare Turnstile, Rate Limits & SMS pumping defense |
| [`references/mfa-totp.md`](skills/supabase-auth/references/mfa-totp.md) | Native `mfa.enroll()` + QR Code, `challenge`/`verify`, `getAuthenticatorAssuranceLevel()`, `aal2` Middleware & RLS |
| [`references/user-security-settings.md`](skills/supabase-auth/references/user-security-settings.md) | Account Security Settings: 2FA manage (`aal2` to unenroll), password/social links, session sign-out (`global`/`others`), server-side deletion, login history & Resend alerts |

---

## Core Security Guardrails

1. **Native Supabase Auth Only** — Strictly `@supabase/ssr` and `supabase.auth.mfa`; zero `otplib`, `speakeasy`, `bcryptjs`, or custom session/JWT rolling.
2. **Server Verification & Key Safety** — Always verify users on the server with `await supabase.auth.getUser()` (never `getSession()`), derive `user.id` strictly server-side, and never expose `SUPABASE_SERVICE_ROLE_KEY` to client bundles.
3. **TOTP MFA & `aal2` Enforcement** — `enroll -> challenge -> verify`, `getAuthenticatorAssuranceLevel()` step-up, and `AS RESTRICTIVE` Postgres RLS policies enforcing `(auth.jwt() ->> 'aal') = 'aal2'`.
4. **Form, Bot & Redirect Hardening** — Generic error messages (no account enumeration), minimum 8–12+ character passwords + Leaked Password Protection (HIBP), Cloudflare Turnstile `captchaToken` on auth/OTP endpoints, and strict relative-path `next` sanitization.

---

## Quick Install

### 1. Universal CLI (`npx skills`)

```bash
npx skills add jobjab-dev/supabase-auth-skill
```

### 2. Project Installer (`install.sh` / `install.ps1`)

```bash
# macOS / Linux
./install.sh --claude --cursor
./install.sh --all
```

```powershell
# Windows PowerShell
.\install.ps1 --claude --cursor
.\install.ps1 --all
```

Remote one-liner:

```bash
curl -fsSL https://raw.githubusercontent.com/jobjab-dev/supabase-auth-skill/main/install.sh | bash -s -- --all
```

| Agent / IDE | Installed Destination | Source |
|---|---|---|
| **Claude Code** | `.claude/skills/supabase-auth/` | `skills/supabase-auth/` |
| **Antigravity / Codex** | `.agents/skills/supabase-auth/` + `AGENTS.md` | `skills/supabase-auth/` + `AGENTS.md` |
| **Cursor** | `.cursor/rules/supabase-auth.mdc` | `adapters/cursor/supabase-auth.mdc` |
| **Windsurf** | `.windsurf/rules/supabase-auth.md` | `AGENTS.md` |
| **GitHub Copilot** | `.github/copilot-instructions.md` | `adapters/copilot/copilot-instructions.md` |
| **Cline** | `.clinerules/supabase-auth.md` | `AGENTS.md` |
| **Roo Code** | `.roo/rules/supabase-auth.md` | `AGENTS.md` |

---

## Example Prompts

- **Full Auth Audit:** `"Audit our Next.js Supabase Auth implementation using supabase-auth. Flag any getSession() server checks, missing Turnstile tokens, open redirects, exposed service role keys, or missing aal2 RLS policies."`
- **Add Google/Facebook OAuth:** `"Implement Google and Facebook login with PKCE and /auth/callback using skills/supabase-auth/references/oauth-social.md."`
- **Add TOTP 2FA + `aal2` RLS:** `"Add TOTP MFA enrollment (QR code + verify) and enforce aal2 in Middleware and Supabase RLS following skills/supabase-auth/references/mfa-totp.md."`
- **Add SMS OTP Safely:** `"Build Phone OTP login with strict E.164 normalization and Cloudflare Turnstile following skills/supabase-auth/references/phone-otp.md."`
- **Build Account Security Settings:** `"Create a user Account Security Settings page (2FA toggle requiring aal2 to disable, change password, linked accounts, sign-out all/other devices, server-side account deletion, and login history with Resend new-device alerts) using skills/supabase-auth/references/user-security-settings.md."`

---

## Repository Structure

```text
.
├── AGENTS.md
├── LICENSE
├── README.md
├── install.ps1
├── install.sh
├── .gitignore
├── adapters/
│   ├── copilot/
│   │   └── copilot-instructions.md
│   └── cursor/
│       └── supabase-auth.mdc
└── skills/
    └── supabase-auth/
        ├── SKILL.md
        └── references/
            ├── email-password.md
            ├── mfa-totp.md
            ├── oauth-social.md
            ├── phone-otp.md
            └── user-security-settings.md
```

## License

MIT License — see [LICENSE](LICENSE).
