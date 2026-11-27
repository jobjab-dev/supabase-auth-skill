# OAuth Social Login (Google & Facebook — PKCE Flow)

## 1. Initiate OAuth with PKCE (`@supabase/ssr`)

`createBrowserClient` in `@supabase/ssr` defaults to **PKCE flow** (`flowType: 'pkce'`), returning an authorization `code` instead of exposing tokens in URL hash fragments.

```ts
// Trigger Google or Facebook OAuth
import { createClient } from '@/lib/supabase/client';
import { sanitizeNextPath } from '@/lib/auth/safe-redirect';

export async function signInWithOAuthProvider(
  provider: 'google' | 'facebook',
  nextPath = '/dashboard'
) {
  const supabase = createClient();
  const safeNext = sanitizeNextPath(nextPath, '/dashboard');
  const redirectTo = `${window.location.origin}/auth/callback?next=${encodeURIComponent(safeNext)}`;

  const { error } = await supabase.auth.signInWithOAuth({
    provider,
    options: {
      redirectTo,
      // Request minimal scopes (default email/profile; avoid excessive permissions)
      queryParams:
        provider === 'google'
          ? { access_type: 'online', prompt: 'select_account' }
          : undefined,
    },
  });

  if (error) {
    return { error: 'Unable to start social sign-in. Please try again.' };
  }
  return { ok: true };
}
```

### Dashboard Allowlist (Mandatory)
Register exact callback URLs in Supabase Dashboard -> `Authentication -> URL Configuration -> Redirect URLs`:
- Production: `https://app.example.com/auth/callback`
- Local dev: `http://localhost:3000/auth/callback`
- **NEVER** add wildcard `*` redirect URLs like `https://**` in production.

---

## 2. Server PKCE Callback Route (`/auth/callback`)

Exchange `code` on the server and sanitize `next` against Open Redirects. When behind a reverse proxy, allowlist `x-forwarded-host` against trusted domains rather than blindly trusting headers.

```ts
// src/app/auth/callback/route.ts
import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';
import { sanitizeNextPath } from '@/lib/auth/safe-redirect';

const ALLOWED_HOSTS = new Set(
  (process.env.ALLOWED_APP_HOSTS ?? 'localhost:3000').split(',').map((h) => h.trim())
);

export async function GET(request: NextRequest) {
  const { searchParams, origin } = new URL(request.url);
  const code = searchParams.get('code');
  const next = sanitizeNextPath(searchParams.get('next'), '/dashboard');

  if (code) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);

    if (!error) {
      const forwardedHost = request.headers.get('x-forwarded-host');
      const isLocal = process.env.NODE_ENV === 'development';

      if (!isLocal && forwardedHost && ALLOWED_HOSTS.has(forwardedHost)) {
        return NextResponse.redirect(`https://${forwardedHost}${next}`);
      }
      return NextResponse.redirect(`${origin}${next}`);
    }
  }

  return NextResponse.redirect(`${origin}/login?error=oauth_callback_failed`);
}
```

---

## 3. Account Linking (`linkIdentity` / `unlinkIdentity`)

### Automatic vs. Manual Linking Security
- **Automatic Linking**: Supabase automatically links identities sharing a **verified** email from trusted providers. Never rely on unverified email claims from custom/untrusted providers (risk of pre-account takeover).
- **Manual Linking**: Requires an already-authenticated user (`getUser()` verified). Enable **Manual Linking** in Supabase Auth settings if users should attach Google/Facebook inside Account Settings.

```ts
// Link an additional provider while already signed in
export async function linkSocialIdentity(provider: 'google' | 'facebook') {
  const supabase = createClient();
  const { error } = await supabase.auth.linkIdentity({
    provider,
    options: {
      redirectTo: `${window.location.origin}/auth/callback?next=/settings/security`,
    },
  });
  if (error) return { error: 'Could not link account.' };
  return { ok: true };
}

// Unlink an identity (only allow if user still has >= 1 other login method)
export async function unlinkSocialIdentity(identityId: string) {
  const supabase = createClient();
  const { data: identitiesData, error: listErr } = await supabase.auth.getUserIdentities();
  if (listErr || !identitiesData || identitiesData.identities.length <= 1) {
    return { error: 'Cannot remove your only sign-in method.' };
  }

  const target = identitiesData.identities.find((id) => id.id === identityId);
  if (!target) return { error: 'Identity not found.' };

  const { error } = await supabase.auth.unlinkIdentity(target);
  if (error) return { error: 'Failed to unlink identity.' };
  return { ok: true };
}
```

---

## 4. Future Mobile / Desktop OAuth Extension Note

When adding React Native / Expo / Tauri / Electron clients later:
- Use `skipBrowserRedirect: true` with `signInWithOAuth({ provider, options: { redirectTo: deepLinkUrl, skipBrowserRedirect: true } })`, open an in-app auth session (`ASWebAuthenticationSession` / Custom Tabs), and call `exchangeCodeForSession(authCode)` using the exact deep-link URI allowlisted in Supabase.
