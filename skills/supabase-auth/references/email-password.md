# Email / Password, Verification & Password Reset (`@supabase/ssr`)

## 1. Web Client & Server Setup (`@supabase/ssr`)

Use `@supabase/ssr` (never legacy `@supabase/auth-helpers-*`).

### Browser Client
```ts
// src/lib/supabase/client.ts
import { createBrowserClient } from '@supabase/ssr';

export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!
  );
}
```

### Server Client (Server Components / Route Handlers / Server Actions)
```ts
// src/lib/supabase/server.ts
import { createServerClient } from '@supabase/ssr';
import { cookies } from 'next/headers';

export async function createClient() {
  const cookieStore = await cookies();

  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll();
        },
        setAll(cookiesToSet) {
          try {
            cookiesToSet.forEach(({ name, value, options }) => {
              cookieStore.set(name, value, options);
            });
          } catch {
            // Safe no-op when called from a read-only Server Component; Middleware handles refresh.
          }
        },
      },
    }
  );
}
```

### Middleware Token Refresh & Auth Guard
```ts
// src/middleware.ts
import { createServerClient } from '@supabase/ssr';
import { NextResponse, type NextRequest } from 'next/server';

export async function middleware(request: NextRequest) {
  let response = NextResponse.next({ request });

  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll();
        },
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
          response = NextResponse.next({ request });
          cookiesToSet.forEach(({ name, value, options }) =>
            response.cookies.set(name, value, options)
          );
        },
      },
    }
  );

  // ALWAYS use getUser() on the server — NEVER getSession()
  const {
    data: { user },
  } = await supabase.auth.getUser();

  const isProtected = request.nextUrl.pathname.startsWith('/dashboard');
  if (isProtected && !user) {
    const loginUrl = new URL('/login', request.url);
    loginUrl.searchParams.set('next', request.nextUrl.pathname);
    return NextResponse.redirect(loginUrl);
  }

  return response;
}
```

---

## 2. Password Policy & Leaked Password Protection

- Enforce **minimum 8–12 characters** (prefer `>= 12` or `>= 8` with complexity/HIBP) in UI/Zod validation AND Supabase Dashboard (`Authentication -> Providers -> Email -> Minimum password length`).
- Enable **Prevent use of leaked passwords (HaveIBeenPwned)** in Supabase Auth settings (`Authentication -> Attack Protection` / `Email` settings).

---

## 3. Sign Up & Sign In with Cloudflare Turnstile + Generic Errors

Pass `options.captchaToken` from the Cloudflare Turnstile widget on **every** Sign Up, Sign In, and Reset Password call.

```ts
// Safe Sign Up
export async function signUpWithEmail(params: {
  email: string;
  password: string;
  captchaToken: string;
  origin: string;
}) {
  if (params.password.length < 10) {
    return { error: 'Password must be at least 10 characters.' };
  }

  const supabase = createClient();
  const { error } = await supabase.auth.signUp({
    email: params.email.trim(),
    password: params.password,
    options: {
      captchaToken: params.captchaToken,
      emailRedirectTo: `${params.origin}/auth/confirm?next=/dashboard`,
    },
  });

  if (error) {
    // Do NOT expose whether the email already exists
    return { error: 'Unable to complete registration. Check your inputs or try again.' };
  }
  return { ok: true };
}

// Safe Sign In (Anti-Enumeration)
export async function signInWithEmail(params: {
  email: string;
  password: string;
  captchaToken: string;
}) {
  const supabase = createClient();
  const { error } = await supabase.auth.signInWithPassword({
    email: params.email.trim(),
    password: params.password,
    options: {
      captchaToken: params.captchaToken,
    },
  });

  if (error) {
    // Generic message regardless of user-not-found vs wrong-password
    return { error: 'Invalid email or password.' };
  }
  return { ok: true };
}
```

---

## 4. Email Verification & Recovery Confirmation (`/auth/confirm`)

Use `verifyOtp` with `token_hash` and strictly sanitize `next` against Open Redirect attacks.

```ts
// src/lib/auth/safe-redirect.ts
export function sanitizeNextPath(raw: string | null | undefined, fallback = '/'): string {
  if (!raw) return fallback;
  const trimmed = raw.trim();
  // Must start with a single '/' and never '//' or '/\' or contain protocol/control chars
  if (!trimmed.startsWith('/') || trimmed.startsWith('//') || trimmed.startsWith('/\\')) {
    return fallback;
  }
  if (/[\r\n\t\\]/.test(trimmed)) return fallback;
  try {
    const parsed = new URL(trimmed, 'http://localhost');
    if (parsed.origin !== 'http://localhost') return fallback;
    return `${parsed.pathname}${parsed.search}${parsed.hash}`;
  } catch {
    return fallback;
  }
}
```

```ts
// src/app/auth/confirm/route.ts
import { type EmailOtpType } from '@supabase/supabase-js';
import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';
import { sanitizeNextPath } from '@/lib/auth/safe-redirect';

export async function GET(request: NextRequest) {
  const { searchParams } = new URL(request.url);
  const token_hash = searchParams.get('token_hash');
  const type = searchParams.get('type') as EmailOtpType | null;
  const next = sanitizeNextPath(searchParams.get('next'), '/dashboard');

  if (token_hash && type) {
    const supabase = await createClient();
    const { error } = await supabase.auth.verifyOtp({ type, token_hash });
    if (!error) {
      return NextResponse.redirect(new URL(next, request.url));
    }
  }

  return NextResponse.redirect(new URL('/login?error=verification_failed', request.url));
}
```

---

## 5. Password Reset Flow

1. Request reset with Turnstile (`captchaToken`) and return a generic confirmation regardless of whether the email exists:
   ```ts
   await supabase.auth.resetPasswordForEmail(email.trim(), {
     captchaToken,
     redirectTo: `${origin}/auth/confirm?next=/account/update-password`,
   });
   // Always show: "If an account exists for that email, a reset link has been sent."
   ```
2. On `/account/update-password`, verify `getUser()` server-side (or authenticated session after `/auth/confirm` `recovery`), check password length (`>= 10`), and call `await supabase.auth.updateUser({ password: newPassword })`.
3. Optionally call `await supabase.auth.signOut({ scope: 'others' })` after password reset to revoke other active sessions.
