// Gene - Nov, 04, 2026: Shared Stripe SDK initialization and helper utilities for BookIt Edge Functions
// Gene - Nov, 08, 2026: Hardened dynamic CORS allowlist & redirect origin validator for Vercel Web Beta
// Gene - December, 2, 2026: Removed wildcard *.vercel.app / *.supabase.co trust; enforce explicit ALLOWED_ORIGINS allowlist
import Stripe from 'https://esm.sh/stripe@14.25.0?target=deno';

const DEFAULT_PUBLIC_ORIGIN = 'https://bookit.genexis.dev';

export function getAllowedOrigins(): string[] {
  const configured = new Set<string>();
  const single = Deno.env.get('ALLOWED_ORIGIN')?.trim();
  const multi = Deno.env.get('ALLOWED_ORIGINS')?.trim();
  const publicUrl = Deno.env.get('PUBLIC_APP_URL')?.trim();

  if (single && single !== '*') configured.add(single.replace(/\/+$/, ''));
  if (publicUrl && publicUrl !== '*') configured.add(publicUrl.replace(/\/+$/, ''));
  if (multi) {
    for (const entry of multi.split(',')) {
      const cleaned = entry.trim().replace(/\/+$/, '');
      if (cleaned && cleaned !== '*') configured.add(cleaned);
    }
  }

  if (configured.size === 0) {
    configured.add(DEFAULT_PUBLIC_ORIGIN);
  }
  return Array.from(configured);
}

export function getPublicAppUrl(): string {
  const raw = Deno.env.get('PUBLIC_APP_URL')?.trim() || Deno.env.get('ALLOWED_ORIGIN')?.trim() || DEFAULT_PUBLIC_ORIGIN;
  if (raw === '*') return DEFAULT_PUBLIC_ORIGIN;
  return raw.replace(/\/+$/, '');
}

export function isTrustedOrigin(originOrUrl: string): boolean {
  try {
    const parsed = new URL(originOrUrl);
    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') return false;

    const allowLocal = Deno.env.get('ALLOW_LOCALHOST_REDIRECTS') === 'true';
    const isLocal = parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1';
    if (isLocal) return allowLocal;

    if (parsed.protocol !== 'https:') return false;

    const normalizedOrigin = `${parsed.protocol}//${parsed.host}`.toLowerCase();
    const allowlist = getAllowedOrigins().map((o) => o.toLowerCase());
    if (allowlist.includes(normalizedOrigin)) return true;

    /*
    return parsed.hostname === 'bookit.genexis.dev' || parsed.hostname.endsWith('.genexis.dev');
    */
    // Gene - Dec, 23, 2026: only trust exact primary hostname unless explicitly listed in ALLOWED_ORIGINS
    return parsed.hostname === 'bookit.genexis.dev';
  } catch {
    return false;
  }
}

export function isAllowedRedirectUrl(rawUrl?: string | null): boolean {
  if (!rawUrl || typeof rawUrl !== 'string') return false;
  return isTrustedOrigin(rawUrl);
}

export function getCorsHeaders(req?: Request): Record<string, string> {
  const requestOrigin = req?.headers.get('origin') ?? '';
  const fallbackOrigin = getAllowedOrigins()[0] ?? DEFAULT_PUBLIC_ORIGIN;
  const allowOrigin = requestOrigin && isTrustedOrigin(requestOrigin) ? requestOrigin : fallbackOrigin;

  return {
    'Access-Control-Allow-Origin': allowOrigin,
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, stripe-signature',
    'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
    'Vary': 'Origin',
  };
}

// Legacy constant preserved for backwards compatibility (defaults to primary trusted origin, never '*')
export const corsHeaders = getCorsHeaders();

export function getStripeClient(): Stripe {
  const apiKey = Deno.env.get('STRIPE_SECRET_KEY');
  if (!apiKey) {
    throw new Error('STRIPE_SECRET_KEY is not configured in Supabase Edge Function secrets.');
  }
  return new Stripe(apiKey, {
    apiVersion: '2024-06-20',
    httpClient: Stripe.createFetchHttpClient(),
  });
}

export function calculatePlatformFee(grossAmountCents: number, feePercent = 2.5, feeFixedCents = 30): number {
  const percentFee = Math.round(grossAmountCents * (feePercent / 100));
  return percentFee + feeFixedCents;
}

// Gene - Dec, 3, 2026: handle zero-decimal currencies like JPY and KRW without multiplying by 100
const ZERO_DECIMAL_CURRENCIES = new Set([
  'BIF', 'CLP', 'DJF', 'GNF', 'JPY', 'KMF', 'KRW', 'MGA',
  'PYG', 'RWF', 'UGX', 'VND', 'VUV', 'XAF', 'XOF', 'XPF',
]);

export function isZeroDecimalCurrency(currency: string): boolean {
  return ZERO_DECIMAL_CURRENCIES.has((currency || 'USD').trim().toUpperCase());
}

export function toStripeMinorUnits(amount: number, currency: string): number {
  return isZeroDecimalCurrency(currency) ? Math.round(amount) : Math.round(amount * 100);
}

// Gene - Dec, 23, 2026: constant-time string comparison for cron and service secrets
export function timingSafeEqual(a: string, b: string): boolean {
  const encoder = new TextEncoder();
  const aBytes = encoder.encode(a);
  const bBytes = encoder.encode(b);
  const maxLen = Math.max(aBytes.length, bBytes.length);
  let diff = aBytes.length ^ bBytes.length;
  for (let i = 0; i < maxLen; i++) {
    diff |= (aBytes[i] ?? 0) ^ (bBytes[i] ?? 0);
  }
  return diff === 0;
}

// Gene - Dec, 23, 2026: parse JSON body safely so bad payloads return 400 instead of 500
export async function parseJsonBody(
  req: Request,
): Promise<{ ok: true; data: Record<string, unknown> } | { ok: false }> {
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return { ok: false };
    }
    return { ok: true, data: parsed as Record<string, unknown> };
  } catch {
    return { ok: false };
  }
}

export function fromStripeMinorUnits(minorAmount: number, currency: string): number {
  return isZeroDecimalCurrency(currency)
    ? Math.round(minorAmount)
    : Number((minorAmount / 100).toFixed(2));
}

// Gene - Dec, 24, 2026: fail closed when required Supabase env vars are missing
export function getSupabaseAdminEnv(): { url: string; serviceRoleKey: string } {
  const url = Deno.env.get('SUPABASE_URL')?.trim() ?? '';
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim() ?? '';
  if (!url || !serviceRoleKey) {
    throw new Error('SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY is missing.');
  }
  return { url, serviceRoleKey };
}

// Gene - Dec, 24, 2026: keep client idempotency suffixes safe and bounded
export function sanitizeIdempotencySuffix(raw: string): string {
  return raw.trim().replace(/[^A-Za-z0-9_-]/g, '').slice(0, 64);
}

// Gene - Dec, 29, 2026: normalize PostgREST joined relations that TypeScript infers as arrays
export type UnwrappedRelation<T> = T extends readonly (infer U)[] ? U : T;

export function unwrapRelation<T>(
  value: T | null | undefined,
): UnwrappedRelation<T> | null {
  if (Array.isArray(value)) {
    return (value.length > 0 ? value[0] : null) as UnwrappedRelation<T> | null;
  }
  return (value ?? null) as UnwrappedRelation<T> | null;
}
