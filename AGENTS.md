# AGENTS.md — Supabase Auth & Security Standard

This repository enforces native **Supabase Auth** (`@supabase/ssr` for Web, extensible to Mobile/Desktop) security standards across authentication, session handling, MFA, and RLS.

## Non-Negotiable Rules

1. **Native Auth Only — Zero Custom Crypto/OTP**: Use ONLY `@supabase/ssr` (`getAll`/`setAll` cookies) and `supabase.auth.mfa`. Never install `otplib`, `speakeasy`, `bcryptjs`, or write custom password hashing or session stores.
2. **Server Verification & Key Security**: Always verify users server-side with `await supabase.auth.getUser()` (NEVER `getSession()`). Never read `user_id` from client request bodies; derive `user.id` from `getUser()`. Never expose `SUPABASE_SERVICE_ROLE_KEY` in client code.
3. **MFA (TOTP) & `aal2` Enforcement**: Follow `mfa.enroll()` -> `mfa.challenge()` -> `mfa.verify()`. Check `mfa.getAuthenticatorAssuranceLevel()` and enforce `aal2` in BOTH server Middleware AND Postgres RLS (`(auth.jwt() ->> 'aal') = 'aal2'`).
4. **Form, Bot & Redirect Hardening**: Return generic login/reset errors (no account enumeration), enforce 8–12+ char passwords + Leaked Password Protection, attach Cloudflare Turnstile (`options.captchaToken`) on Register/Login/Reset/SMS OTP, normalize phones to E.164, and sanitize `next`/`redirectTo` against Open Redirects.

## Progressive Disclosure Routing

When `skills/supabase-auth/` exists, load ONLY the file needed for the task:
- `skills/supabase-auth/SKILL.md` — Core guardrails, Anti-Patterns, Checklist.
- `skills/supabase-auth/references/email-password.md` — `@supabase/ssr`, Email/Password, Verification, Reset, Safe Redirect.
- `skills/supabase-auth/references/oauth-social.md` — Google/Facebook PKCE OAuth, `/auth/callback`, Account Linking.
- `skills/supabase-auth/references/phone-otp.md` — E.164 Phone/SMS OTP, Rate Limits, Turnstile.
- `skills/supabase-auth/references/mfa-totp.md` — TOTP QR Enrollment, `aal2` Middleware & RLS.
- `skills/supabase-auth/references/user-security-settings.md` — Account Security Settings (2FA toggle, password/social links, session sign-out, server-side deletion, login history & alerts).
