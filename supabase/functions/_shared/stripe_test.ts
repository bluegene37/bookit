// Gene - Dec, 25, 2026: Deno unit tests for shared Stripe security, currency, CORS, and env helpers
import { assertEquals, assertThrows } from 'https://deno.land/std@0.177.0/testing/asserts.ts';
import {
  calculatePlatformFee,
  fromStripeMinorUnits,
  getAllowedOrigins,
  getSupabaseAdminEnv,
  isAllowedRedirectUrl,
  isTrustedOrigin,
  isZeroDecimalCurrency,
  sanitizeIdempotencySuffix,
  timingSafeEqual,
  toStripeMinorUnits,
  unwrapRelation,
} from './stripe.ts';

Deno.test('isZeroDecimalCurrency and Stripe minor unit conversions handle USD and JPY', () => {
  assertEquals(isZeroDecimalCurrency('JPY'), true);
  assertEquals(isZeroDecimalCurrency('USD'), false);
  assertEquals(toStripeMinorUnits(125.5, 'USD'), 12550);
  assertEquals(toStripeMinorUnits(3500, 'JPY'), 3500);
  assertEquals(fromStripeMinorUnits(12550, 'USD'), 125.5);
  assertEquals(fromStripeMinorUnits(3500, 'JPY'), 3500);
});

Deno.test('calculatePlatformFee applies percent plus fixed cents', () => {
  assertEquals(calculatePlatformFee(10000, 2.5, 30), 280);
});

Deno.test('timingSafeEqual compares equal and mismatched secrets safely', () => {
  assertEquals(timingSafeEqual('secret-abc', 'secret-abc'), true);
  assertEquals(timingSafeEqual('secret-abc', 'secret-xyz'), false);
  assertEquals(timingSafeEqual('short', 'longer-string'), false);
});

Deno.test('sanitizeIdempotencySuffix strips unsafe chars and caps length at 64', () => {
  assertEquals(sanitizeIdempotencySuffix('  bk:123/456?a=b  '), 'bk123456ab');
  assertEquals(sanitizeIdempotencySuffix('a'.repeat(100)).length, 64);
});

Deno.test('CORS and redirect validation reject wildcards and untrusted origins', () => {
  const prevAllowed = Deno.env.get('ALLOWED_ORIGINS');
  const prevLocal = Deno.env.get('ALLOW_LOCALHOST_REDIRECTS');
  try {
    Deno.env.set('ALLOWED_ORIGINS', '*, https://clinic.example.com/');
    Deno.env.set('ALLOW_LOCALHOST_REDIRECTS', 'false');

    const origins = getAllowedOrigins();
    assertEquals(origins.includes('*'), false);
    assertEquals(origins.includes('https://clinic.example.com'), true);

    assertEquals(isTrustedOrigin('https://clinic.example.com/bookings'), true);
    assertEquals(isAllowedRedirectUrl('https://evil.example.org/phish'), false);
    assertEquals(isTrustedOrigin('http://localhost:3000'), false);
  } finally {
    if (prevAllowed === undefined) Deno.env.delete('ALLOWED_ORIGINS');
    else Deno.env.set('ALLOWED_ORIGINS', prevAllowed);
    if (prevLocal === undefined) Deno.env.delete('ALLOW_LOCALHOST_REDIRECTS');
    else Deno.env.set('ALLOW_LOCALHOST_REDIRECTS', prevLocal);
  }
});

Deno.test('getSupabaseAdminEnv fails closed when env vars are missing', () => {
  const prevUrl = Deno.env.get('SUPABASE_URL');
  const prevKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  try {
    Deno.env.delete('SUPABASE_URL');
    Deno.env.delete('SUPABASE_SERVICE_ROLE_KEY');
    assertThrows(() => getSupabaseAdminEnv());
  } finally {
    if (prevUrl !== undefined) Deno.env.set('SUPABASE_URL', prevUrl);
    if (prevKey !== undefined) Deno.env.set('SUPABASE_SERVICE_ROLE_KEY', prevKey);
  }
});

// Gene - Dec, 29, 2026: verify unwrapRelation handles both single objects and PostgREST array inferences
Deno.test('unwrapRelation normalizes single objects, arrays, and empty values', () => {
  assertEquals(unwrapRelation({ name: 'Apex' }), { name: 'Apex' });
  assertEquals(unwrapRelation([{ name: 'Apex' }, { name: 'Other' }]), { name: 'Apex' });
  assertEquals(unwrapRelation([] as { name: string }[]), null);
  assertEquals(unwrapRelation(null), null);
  assertEquals(unwrapRelation(undefined), null);
});
