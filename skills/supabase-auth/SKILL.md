---
name: supabase-auth
description: Use when building, configuring, or auditing Supabase Auth authentication and security on Web apps (@supabase/ssr), including Email/Password, Google/Facebook OAuth (PKCE), Phone/SMS OTP, TOTP MFA (aal2 + RLS), Cloudflare Turnstile, or session/redirect hardening.
license: MIT
metadata:
  version: "1.1.0"
  platform-focus: "web-first (extensible to mobile/desktop)"
---

# Supabase Auth & Security Skill

Enforce native **Supabase Auth** (`@supabase/ssr` for Web) across every authentication, session, MFA, and authorization path. Built Web-first and structured for future Mobile/Desktop adapters.

## 1. Core Auth Rules (Non-Negotiable)

1. **Native Supabase Auth Only — Zero Custom Crypto/OTP**:
   - Use ONLY native **Supabase Auth** (`@supabase/ssr` with `getAll`/`setAll` cookie adapters for Web) and native **`supabase.auth.mfa`**.
   - **NEVER** install custom OTP/auth libraries (`otplib`, `speakeasy`, `bcryptjs`, custom JWT signing, or custom session tables).
2. **Server-Side Verification & Key Protection**:
   - **ALWAYS** verify identity on the server/middleware using `await supabase.auth.getUser()` (or `getClaims()` where explicitly configured for stateless verification; **NEVER** trust `getSession()` on the server).
   - **NEVER** accept `user_id` from client request bodies, headers, or query params; derive `user.id` strictly from `getUser()` on the server.
   - **NEVER** expose `SUPABASE_SERVICE_ROLE_KEY` in client bundles (`NEXT_PUBLIC_*`, `VITE_*`, or browser code). Keep it strictly in server-only runtimes for admin operations.
3. **MFA (TOTP) & `aal2` Enforcement**:
   - Use the native sequence: `mfa.enroll()` -> `mfa.challenge()` -> `mfa.verify()`.
   - Inspect `mfa.getAuthenticatorAssuranceLevel()` (`currentLevel` vs `nextLevel`) and enforce `aal2` in **BOTH** server middleware AND PostgreSQL RLS (`(auth.jwt() ->> 'aal') = 'aal2'`).
4. **Form, Bot & Redirect Hardening**:
   - **Generic Error Messages**: Never reveal whether an email or phone exists (return e.g. `"Invalid login credentials"` / `"อีเมลหรือรหัสผ่านไม่ถูกต้อง"`).
   - **Password Policy**: Enforce minimum **8–12+ characters** client + server/Auth config and enable **Leaked Password Protection** (HIBP) in Supabase Auth.
   - **Bot & Abuse Protection**: Require **Cloudflare Turnstile** (`options.captchaToken`) on Register, Login, Password Reset, and SMS OTP requests.
   - **Open Redirect Protection**: Validate `redirectTo` / `next` before redirecting—allow ONLY safe relative paths starting with a single `/` (reject `//`, `/\`, `http:`, `@`, or control characters; default to `/`).

## 2. Routing Rule (Progressive Disclosure)

Load **ONLY** the reference file(s) required for the current task to save tokens:

| Task / Channel | Load File |
|---|---|
| SSR client setup, Email/Password sign-up/login, Email verification, Password reset | `references/email-password.md` |
| Google / Facebook OAuth, PKCE `/auth/callback`, Account linking | `references/oauth-social.md` |
| Phone / SMS OTP, E.164 formatting, Rate limits, Turnstile against SMS pumping | `references/phone-otp.md` |
| 2FA (TOTP) enroll/QR, `challenge`/`verify`, `aal2` Middleware + RLS | `references/mfa-totp.md` |
| Account Security Settings (2FA manage/unenroll, password/social links, sign-out devices, server-side account deletion, login history & alerts) | `references/user-security-settings.md` |
| *(Future Mobile / Desktop)* Expo/React Native/Flutter/Electron PKCE adapters | Add `references/mobile-desktop.md` without modifying rules above |

## 3. Anti-Patterns (`DON'T` vs `DO`)

| Anti-Pattern (`NEVER DO`) | Required Standard (`ALWAYS DO`) |
|---|---|
| `supabase.auth.getSession()` in server routes/middleware | `await supabase.auth.getUser()` for server auth checks |
| Installing `otplib`, `speakeasy`, or custom password hashing | Native `supabase.auth.mfa` & Supabase Auth password storage |
| Trusting `req.body.userId` or client-supplied `user_id` | Derive `user.id` exclusively from server `getUser()` |
| `SUPABASE_SERVICE_ROLE_KEY` in `NEXT_PUBLIC_*` / `VITE_*` | Keep service role key strictly server-side; use `ANON` / publishable key on client |
| `redirect(searchParams.get('next'))` directly | Sanitize `next` via single-leading-`/` allowlist check |
| "Email not found" vs "Wrong password" errors | Generic message: `"Invalid email or password"` |
| Enforcing `aal2` in React UI routes only | Enforce `aal2` in Middleware **AND** Postgres RLS `(auth.jwt() ->> 'aal') = 'aal2'` |
| Allowing Register / Login / SMS OTP without Captcha | Require Cloudflare Turnstile `captchaToken` + Auth rate limits |

## 4. Pre-Completion Security Checklist

Verify all applicable items before marking any auth implementation done:

- [ ] `@supabase/ssr` uses `getAll` / `setAll` cookies and middleware refreshes tokens via `getUser()`.
- [ ] Zero `getSession()` calls used for server authorization; zero client-supplied `user_id` trusted.
- [ ] `SUPABASE_SERVICE_ROLE_KEY` never referenced in browser/client code.
- [ ] No custom crypto/OTP/session packages (`otplib`, `speakeasy`, custom JWT) introduced.
- [ ] Cloudflare Turnstile `captchaToken` attached to Sign Up, Sign In, Reset Password, and SMS OTP.
- [ ] Generic error messages on Login/Reset/OTP; minimum 8–12 char password + Leaked Password Protection enabled.
- [ ] All `next` / `redirectTo` targets pass strict relative-path sanitization.
- [ ] MFA flows use `enroll -> challenge -> verify` and sensitive tables enforce `(auth.jwt() ->> 'aal') = 'aal2'` in RLS.
