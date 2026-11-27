# Native MFA (TOTP), QR Code & `aal2` Enforcement (Middleware + RLS)

Use ONLY `supabase.auth.mfa`—never install `otplib`, `speakeasy`, or `qrcode` secret generators.

---

## 1. Enroll TOTP (`enroll` -> QR Code -> `challenge` -> `verify`)

`mfa.enroll({ factorType: 'totp' })` returns `data.totp.qr_code` (ready-to-render SVG data URI) and `data.totp.secret` (manual entry fallback).

```tsx
// src/components/MfaEnrollPanel.tsx
'use client';

import React, { useState } from 'react';
import { createClient } from '@/lib/supabase/client';

export function MfaEnrollPanel({ onEnrolled }: { onEnrolled: () => void }) {
  const [factorId, setFactorId] = useState<string | null>(null);
  const [qrCode, setQrCode] = useState<string | null>(null);
  const [secret, setSecret] = useState<string | null>(null);
  const [code, setCode] = useState('');
  const [error, setError] = useState<string | null>(null);

  async function startEnroll() {
    setError(null);
    const supabase = createClient();
    const { data, error: enrollErr } = await supabase.auth.mfa.enroll({
      factorType: 'totp',
      friendlyName: 'Authenticator App',
    });
    if (enrollErr || !data) {
      setError('Could not start 2FA enrollment.');
      return;
    }
    setFactorId(data.id);
    setQrCode(data.totp.qr_code);
    setSecret(data.totp.secret);
  }

  async function confirmEnroll(e: React.FormEvent) {
    e.preventDefault();
    if (!factorId) return;
    setError(null);

    const supabase = createClient();
    const { data: challengeData, error: challengeErr } = await supabase.auth.mfa.challenge({
      factorId,
    });
    if (challengeErr || !challengeData) {
      setError('Failed to create MFA challenge.');
      return;
    }

    const { error: verifyErr } = await supabase.auth.mfa.verify({
      factorId,
      challengeId: challengeData.id,
      code: code.trim(),
    });

    if (verifyErr) {
      setError('Invalid 6-digit authenticator code.');
      return;
    }
    onEnrolled();
  }

  if (!factorId) {
    return (
      <button type="button" onClick={startEnroll}>
        Enable Two-Factor Authentication (TOTP)
      </button>
    );
  }

  return (
    <form onSubmit={confirmEnroll} className="space-y-3">
      {qrCode && <img src={qrCode} alt="Scan TOTP QR code" width={180} height={180} />}
      {secret && <p className="text-xs">Manual key: <code>{secret}</code></p>}
      <input
        type="text"
        inputMode="numeric"
        maxLength={6}
        value={code}
        onChange={(e) => setCode(e.target.value)}
        placeholder="6-digit code"
        required
      />
      {error && <p role="alert">{error}</p>}
      <button type="submit">Verify & Activate 2FA</button>
    </form>
  );
}
```

---

## 2. Step-Up Verification on Sign In (`aal1` -> `aal2`)

After primary login, inspect `getAuthenticatorAssuranceLevel()`. If `currentLevel === 'aal1'` and `nextLevel === 'aal2'`, prompt for the TOTP code and call `mfa.challenge()` + `mfa.verify()` to elevate the JWT to `aal2`.

```ts
// src/lib/auth/mfa-verify.ts
import { createClient } from '@/lib/supabase/client';

export async function verifyExistingTotp(code: string) {
  const supabase = createClient();
  const { data: factorsData, error: listErr } = await supabase.auth.mfa.listFactors();
  if (listErr) return { error: 'Unable to load MFA factors.' };

  const totpFactor = factorsData.totp.find((f) => f.status === 'verified');
  if (!totpFactor) return { error: 'No verified TOTP factor found.' };

  const { data: challenge, error: chErr } = await supabase.auth.mfa.challenge({
    factorId: totpFactor.id,
  });
  if (chErr || !challenge) return { error: 'Unable to initiate MFA challenge.' };

  const { error: verErr } = await supabase.auth.mfa.verify({
    factorId: totpFactor.id,
    challengeId: challenge.id,
    code: code.trim(),
  });
  if (verErr) return { error: 'Invalid verification code.' };

  return { ok: true };
}
```

---

## 3. Server Middleware Enforcing `aal2`

```ts
// Inside src/middleware.ts after `const { data: { user } } = await supabase.auth.getUser()`
if (user && request.nextUrl.pathname.startsWith('/dashboard/sensitive')) {
  const { data: aalData } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();

  // Require aal2 for enrolled users—or require ALL users to enroll & verify aal2 for sensitive routes
  if (!aalData || aalData.currentLevel !== 'aal2') {
    const target =
      aalData?.nextLevel === 'aal2' ? '/mfa-verify' : '/settings/security?mfa=required';
    return NextResponse.redirect(new URL(target, request.url));
  }
}
```

---

## 4. Database Enforcement via Supabase RLS (`aal2`)

UI/Middleware checks alone can be bypassed if direct Supabase PostgREST queries are allowed. Enforce `aal2` at the PostgreSQL layer:

### Option A: Strict `aal2` Required for High-Risk Tables
```sql
ALTER TABLE api_keys ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Require AAL2 for sensitive API keys"
ON api_keys
AS RESTRICTIVE
FOR ALL
TO authenticated
USING (
  (auth.jwt() ->> 'aal') = 'aal2'
  AND (SELECT auth.uid()) = user_id
)
WITH CHECK (
  (auth.jwt() ->> 'aal') = 'aal2'
  AND (SELECT auth.uid()) = user_id
);
```

### Option B: Enforce `aal2` Whenever the User Has Enrolled MFA
```sql
CREATE POLICY "Enforce AAL2 if user has verified MFA factor"
ON user_profiles
AS RESTRICTIVE
FOR ALL
TO authenticated
USING (
  array[(auth.jwt() ->> 'aal')] <@ (
    SELECT
      CASE
        WHEN count(id) > 0 THEN ARRAY['aal2']
        ELSE ARRAY['aal1', 'aal2']
      END
    FROM auth.mfa_factors
    WHERE user_id = (SELECT auth.uid()) AND status = 'verified'
  )
);
```

---

## 5. Unenrolling / Disabling MFA Safely

- Only permit `supabase.auth.mfa.unenroll({ factorId })` when the current session is ALREADY `aal2` (Supabase enforces this server-side for verified factors).
- Always ask the user to re-authenticate or confirm a fresh TOTP code before disabling 2FA.
