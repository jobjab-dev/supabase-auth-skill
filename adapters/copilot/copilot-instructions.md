# Supabase Auth & Security Instructions (GitHub Copilot)

When writing, reviewing, or auditing authentication and authorization with **Supabase Auth**, enforce these non-negotiable Web security rules:

## Mandatory Guardrails

1. **Native Supabase Auth Only**:
   - Use ONLY native `@supabase/ssr` (`createServerClient` / `createBrowserClient` with `getAll`/`setAll` cookies) and native `supabase.auth.mfa`.
   - NEVER install `otplib`, `speakeasy`, `bcryptjs`, or write custom OTP, password hashing, or session logic.
2. **Server Verification & Key Safety**:
   - ALWAYS call `await supabase.auth.getUser()` in Middleware, Server Components, Route Handlers, and Server Actions. NEVER trust `getSession()` on the server.
   - NEVER trust client-supplied `user_id`; derive `user.id` strictly from server `getUser()`.
   - NEVER expose `SUPABASE_SERVICE_ROLE_KEY` in client bundles (`NEXT_PUBLIC_*`, `VITE_*`).
3. **TOTP MFA & `aal2` Enforcement**:
   - Use `mfa.enroll()` -> `mfa.challenge()` -> `mfa.verify()`.
   - Inspect `mfa.getAuthenticatorAssuranceLevel()` and enforce `aal2` in BOTH Middleware and Supabase RLS (`(auth.jwt() ->> 'aal') = 'aal2'`).
4. **Form, Bot & Redirect Hardening**:
   - Return generic error messages (`"Invalid email or password"`) to prevent account enumeration.
   - Enforce minimum 8–12+ character passwords + Supabase Leaked Password Protection (HIBP).
   - Attach Cloudflare Turnstile (`options.captchaToken`) on Register, Login, Reset Password, and SMS OTP (with strict E.164 normalization).
   - Sanitize `next` / `redirectTo` URLs (allow single-leading-`/` relative paths only; reject `//`, `/\`, protocols, `@`).
