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

    return parsed.hostname === 'bookit.genexis.dev' || parsed.hostname.endsWith('.genexis.dev');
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

export function fromStripeMinorUnits(minorAmount: number, currency: string): number {
  return isZeroDecimalCurrency(currency)
    ? Math.round(minorAmount)
    : Number((minorAmount / 100).toFixed(2));
}
