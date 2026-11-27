# Account Security Settings (2FA, Sessions, Deletion & Login Alerts)

Patterns for user profile / security dashboards using native **Supabase Auth** (`@supabase/ssr`), server-only Admin APIs, and **Resend** login alerts.

---

## 1. 2FA (TOTP) Device Management (Strict `aal2` Before Disabling)

- List active factors via `supabase.auth.mfa.listFactors()`.
- Start setup via `supabase.auth.mfa.enroll({ factorType: 'totp', friendlyName })` (see `references/mfa-totp.md` for QR + verify).
- **ALWAYS require `aal2`** (`currentLevel === 'aal2'`) before calling `mfa.unenroll({ factorId })` to disable 2FA.

```ts
// src/lib/auth/security-mfa.ts
import { createClient } from '@/lib/supabase/client';

export async function listUserMfaFactors() {
  const supabase = createClient();
  const { data, error } = await supabase.auth.mfa.listFactors();
  if (error || !data) return { error: 'Unable to load 2FA devices.' };

  return {
    factors: data.totp.filter((f) => f.status === 'verified'),
  };
}

export async function disableTotpFactor(factorId: string) {
  const supabase = createClient();

  // 1. Verify current session is already at aal2
  const { data: aalData, error: aalErr } =
    await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aalErr || !aalData || aalData.currentLevel !== 'aal2') {
    return {
      requiresMfaStepUp: true,
      error: 'Please verify your 2FA code before disabling two-factor authentication.',
    };
  }

  // 2. Unenroll only at aal2
  const { error } = await supabase.auth.mfa.unenroll({ factorId });
  if (error) return { error: 'Failed to remove 2FA device.' };

  return { ok: true };
}
```

---

## 2. Change Password & Connected Social Accounts

### Change Password (`auth.updateUser`) + Revoke Other Sessions
```ts
// src/lib/auth/security-password.ts
import { createClient } from '@/lib/supabase/client';

export async function changeAccountPassword(newPassword: string) {
  if (newPassword.length < 10) {
    return { error: 'Password must be at least 10 characters.' };
  }

  const supabase = createClient();

  // Require aal2 if user has 2FA enabled
  const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aal?.nextLevel === 'aal2' && aal.currentLevel !== 'aal2') {
    return { requiresMfaStepUp: true, error: 'Verify 2FA before changing your password.' };
  }

  const { error } = await supabase.auth.updateUser({ password: newPassword });
  if (error) {
    return { error: 'Unable to update password. Check password requirements and try again.' };
  }

  // Invalidate all other sessions/devices immediately after password change
  await supabase.auth.signOut({ scope: 'others' });
  return { ok: true };
}
```

### Connected Social Accounts (`linkIdentity` / `unlinkIdentity`)
- Always verify at least one remaining sign-in method before unlinking so the user is never locked out.

```ts
// src/lib/auth/security-identities.ts
import { createClient } from '@/lib/supabase/client';

export async function getConnectedIdentities() {
  const supabase = createClient();
  const { data, error } = await supabase.auth.getUserIdentities();
  if (error || !data) return { error: 'Unable to load connected accounts.' };
  return { identities: data.identities };
}

export async function connectSocialAccount(provider: 'google' | 'facebook') {
  const supabase = createClient();
  const { error } = await supabase.auth.linkIdentity({
    provider,
    options: {
      redirectTo: `${window.location.origin}/auth/callback?next=/settings/security`,
    },
  });
  if (error) return { error: 'Unable to link social account.' };
  return { ok: true };
}

export async function disconnectSocialAccount(identityId: string) {
  const supabase = createClient();
  const { data, error: listErr } = await supabase.auth.getUserIdentities();
  if (listErr || !data || data.identities.length <= 1) {
    return { error: 'Cannot unlink your only remaining sign-in method.' };
  }

  const target = data.identities.find((item) => item.id === identityId);
  if (!target) return { error: 'Connected account not found.' };

  const { error } = await supabase.auth.unlinkIdentity(target);
  if (error) return { error: 'Failed to unlink social account.' };
  return { ok: true };
}
```

---

## 3. Session Management (`global` vs `others`)

```ts
// src/lib/auth/security-sessions.ts
import { createClient } from '@/lib/supabase/client';

// Sign out current browser AND all other devices
export async function signOutAllDevices() {
  const supabase = createClient();
  const { error } = await supabase.auth.signOut({ scope: 'global' });
  if (error) return { error: 'Failed to sign out all devices.' };
  return { ok: true };
}

// Keep current session active; revoke all other devices
export async function signOutOtherDevices() {
  const supabase = createClient();
  const { error } = await supabase.auth.signOut({ scope: 'others' });
  if (error) return { error: 'Failed to sign out other devices.' };
  return { ok: true };
}
```

---

## 4. Server-Side Account Deletion (Service Role Key Never Exposed)

- **NEVER** delete accounts from client code or expose `SUPABASE_SERVICE_ROLE_KEY`.
- Authenticate caller on the server with `await supabase.auth.getUser()` (derive `user.id` exclusively from server verification).
- Enforce `aal2` if the user has MFA enabled, purge storage/application data, and call `supabaseAdmin.auth.admin.deleteUser(user.id)`.

```ts
// src/app/api/account/delete/route.ts
import { createClient as createAdminClient } from '@supabase/supabase-js';
import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';

function getServerAdminClient() {
  // Server-only env vars (NEVER prefix with NEXT_PUBLIC_ or VITE_)
  return createAdminClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.SUPABASE_SERVICE_ROLE_KEY!,
    {
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    }
  );
}

export async function POST(request: NextRequest) {
  const body = await request.json().catch(() => null);
  if (body?.confirmation !== 'DELETE') {
    return NextResponse.json({ error: 'Explicit DELETE confirmation required.' }, { status: 400 });
  }

  // 1. Verify caller identity server-side via getUser() (NEVER getSession())
  const supabase = await createClient();
  const {
    data: { user },
    error: authErr,
  } = await supabase.auth.getUser();

  if (authErr || !user) {
    return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  }

  // 2. Enforce aal2 if user has a verified MFA factor
  const { data: aalData } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aalData?.nextLevel === 'aal2' && aalData.currentLevel !== 'aal2') {
    return NextResponse.json({ error: '2FA verification (aal2) required.' }, { status: 403 });
  }

  const admin = getServerAdminClient();

  // 3. Clean up storage & relational data owned by user.id (cascades / anonymizes per schema)
  await admin.from('user_login_events').delete().eq('user_id', user.id);

  // 4. Permanently delete Auth user server-side
  const { error: deleteErr } = await admin.auth.admin.deleteUser(user.id);
  if (deleteErr) {
    return NextResponse.json({ error: 'Account deletion failed.' }, { status: 500 });
  }

  await supabase.auth.signOut({ scope: 'local' });
  return NextResponse.json({ deleted: true });
}
```

---

## 5. Login History & New-Device Email Alerts (Resend)

### Database Table & RLS (`user_login_events`)
- Users can **only `SELECT`** their own login history; only the server-side Admin client writes audit rows (no client `INSERT`/`UPDATE`/`DELETE` policy).
- Store a masked IP + keyed HMAC fingerprint (`device_fingerprint`) rather than leaking raw sensitive tokens.

```sql
CREATE TABLE IF NOT EXISTS public.user_login_events (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id            UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  ip_masked          TEXT NOT NULL,
  device_fingerprint TEXT NOT NULL, -- HMAC-SHA256(ip + normalized user-agent)
  user_agent_summary TEXT NOT NULL, -- e.g., "Chrome on Windows"
  geo_country        TEXT NULL,
  is_new_device      BOOLEAN NOT NULL DEFAULT FALSE,
  logged_in_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_login_events_user_time
  ON public.user_login_events (user_id, logged_in_at DESC);

ALTER TABLE public.user_login_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can read own login history"
ON public.user_login_events
FOR SELECT
TO authenticated
USING ((SELECT auth.uid()) = user_id);
```

### Server Logger & Resend Alert Helper
Invoke from your server-side `/auth/callback`, `/auth/confirm`, or post-login API route after `getUser()` / `exchangeCodeForSession()` succeeds:

```ts
// src/lib/auth/login-history.ts
import crypto from 'node:crypto';
import { createClient as createAdminClient } from '@supabase/supabase-js';
import { Resend } from 'resend';

const resend = new Resend(process.env.RESEND_API_KEY!);

function maskIp(ip: string): string {
  if (ip.includes('.')) {
    const parts = ip.split('.');
    return parts.length === 4 ? `${parts[0]}.${parts[1]}.x.x` : 'unknown';
  }
  return ip.includes(':') ? `${ip.split(':').slice(0, 3).join(':')}::` : 'unknown';
}

function summarizeUserAgent(ua: string): string {
  const browser = /Edg\//.test(ua)
    ? 'Edge'
    : /Chrome\//.test(ua)
      ? 'Chrome'
      : /Firefox\//.test(ua)
        ? 'Firefox'
        : /Safari\//.test(ua)
          ? 'Safari'
          : 'Browser';
  const os = /Windows/.test(ua)
    ? 'Windows'
    : /Mac OS X/.test(ua)
      ? 'macOS'
      : /iPhone|iPad/.test(ua)
        ? 'iOS'
        : /Android/.test(ua)
          ? 'Android'
          : /Linux/.test(ua)
            ? 'Linux'
            : 'Unknown OS';
  return `${browser} on ${os}`;
}

export async function recordLoginAndAlert(params: {
  userId: string;
  email: string;
  ip: string;
  userAgent: string;
  geoCountry?: string | null;
  securitySettingsUrl: string;
}) {
  const secret = process.env.LOGIN_FINGERPRINT_SECRET;
  if (!secret || secret.length < 32) {
    throw new Error('LOGIN_FINGERPRINT_SECRET must be at least 32 characters');
  }

  const uaSummary = summarizeUserAgent(params.userAgent);
  const fingerprint = crypto
    .createHmac('sha256', secret)
    .update(`${params.ip.trim()}|${uaSummary}`)
    .digest('hex');

  const admin = createAdminClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.SUPABASE_SERVICE_ROLE_KEY!,
    { auth: { autoRefreshToken: false, persistSession: false } }
  );

  // Check if this device/IP fingerprint was already seen for this user
  const { data: prior } = await admin
    .from('user_login_events')
    .select('id')
    .eq('user_id', params.userId)
    .eq('device_fingerprint', fingerprint)
    .limit(1);

  const isNewDevice = !prior || prior.length === 0;
  const nowIso = new Date().toISOString();

  await admin.from('user_login_events').insert({
    user_id: params.userId,
    ip_masked: maskIp(params.ip),
    device_fingerprint: fingerprint,
    user_agent_summary: uaSummary,
    geo_country: params.geoCountry ?? null,
    is_new_device: isNewDevice,
    logged_in_at: nowIso,
  });

  if (isNewDevice && process.env.RESEND_API_KEY) {
    await resend.emails.send({
      from: process.env.SECURITY_ALERT_FROM_EMAIL ?? 'security@example.com',
      to: params.email,
      subject: 'New sign-in detected on your account',
      text: [
        'We detected a sign-in from a new device or IP address.',
        `Device: ${uaSummary}`,
        `IP: ${maskIp(params.ip)}${params.geoCountry ? ` (${params.geoCountry})` : ''}`,
        `Time (UTC): ${nowIso}`,
        '',
        `If this was not you, sign out all devices and change your password immediately: ${params.securitySettingsUrl}`,
      ].join('\n'),
    });
  }
}
```
