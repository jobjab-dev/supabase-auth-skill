# Phone / SMS OTP Authentication & Anti-Abuse

## 1. Strict E.164 Phone Normalization & Validation

Supabase Auth requires **E.164** format (`+<country_code><subscriber_number>`, no spaces, dashes, or parentheses). Always validate before calling `signInWithOtp`.

```ts
// src/lib/auth/phone.ts
const E164_REGEX = /^\+[1-9]\d{6,14}$/;

export function normalizeToE164(raw: string, defaultCountryCode = '+66'): string | null {
  const cleaned = raw.trim().replace(/[\s\-().]/g, '');
  if (E164_REGEX.test(cleaned)) return cleaned;

  // Convert local leading '0' (e.g. 0812345678 -> +66812345678) when country code is explicit
  if (/^0\d{7,11}$/.test(cleaned) && /^\+[1-9]\d{0,2}$/.test(defaultCountryCode)) {
    const candidate = `${defaultCountryCode}${cleaned.slice(1)}`;
    return E164_REGEX.test(candidate) ? candidate : null;
  }

  return null;
}
```

---

## 2. Send & Verify SMS OTP (with Mandatory Cloudflare Turnstile)

**NEVER** expose an SMS OTP send button without **Cloudflare Turnstile** (`captchaToken`) to prevent SMS pumping / toll fraud.

```ts
// Request SMS OTP
import { createClient } from '@/lib/supabase/client';
import { normalizeToE164 } from '@/lib/auth/phone';

export async function requestSmsOtp(params: {
  rawPhone: string;
  captchaToken: string;
  countryCode?: string;
}) {
  const phone = normalizeToE164(params.rawPhone, params.countryCode);
  if (!phone) {
    return { error: 'Enter a valid phone number in international format.' };
  }
  if (!params.captchaToken) {
    return { error: 'Please complete the security verification.' };
  }

  const supabase = createClient();
  const { error } = await supabase.auth.signInWithOtp({
    phone,
    options: {
      captchaToken: params.captchaToken,
      // Set false on login-only forms if you do not want auto-signup
      shouldCreateUser: true,
    },
  });

  if (error) {
    // Avoid exposing account status or internal provider errors
    return { error: 'Unable to send verification code. Please wait and try again.' };
  }
  return { ok: true, phone };
}

// Verify 6-digit SMS OTP
export async function verifySmsOtp(params: { phone: string; code: string }) {
  const token = params.code.trim();
  if (!/^\d{6}$/.test(token)) {
    return { error: 'Enter the 6-digit verification code.' };
  }

  const supabase = createClient();
  const { data, error } = await supabase.auth.verifyOtp({
    phone: params.phone,
    token,
    type: 'sms',
  });

  if (error || !data.user) {
    return { error: 'Invalid or expired verification code.' };
  }
  return { ok: true };
}
```

---

## 3. Rate Limits & SMS Pumping Defense Checklist

1. **Cloudflare Turnstile**: Mandatory on every `signInWithOtp({ phone })` and resend action (reset widget token after each attempt).
2. **UI Resend Cooldown**: Enforce a client + server resend timer (e.g., 60 seconds minimum between sends).
3. **Supabase Rate Limits**: Configure `Authentication -> Rate Limits` (`SMS sent per hour`, `OTP verification attempts`)—never disable rate limits in production.
4. **Provider Geo-Allowlisting**: In Twilio / MessageBird / Vonage, restrict SMS delivery ONLY to supported country prefixes to block international toll-fraud / SMS pumping routes.
5. **No Custom OTP Storage**: Never generate or store SMS OTP codes in your own Postgres tables or via `otplib`; let Supabase Auth issue, hash, expire, and lock out brute-force attempts natively.
