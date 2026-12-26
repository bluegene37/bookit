// Gene - Dec, 25, 2026: Deno unit tests for multi-service checkout pricing, promo caps, and free settlement
import { assertEquals } from 'https://deno.land/std@0.177.0/testing/asserts.ts';
import { computeCheckoutPricing } from './pricing.ts';

Deno.test('computeCheckoutPricing sums multi-service cart plus travel fee with percentage promo cap', () => {
  const result = computeCheckoutPricing({
    items: [{ unitPrice: 120 }, { unitPrice: 80 }],
    travelFee: 50,
    promo: {
      discountType: 'percent',
      discountValue: 20,
      maxDiscountCap: 35,
      minBookingTotal: 100,
    },
  });

  assertEquals(result.subtotal, 200);
  assertEquals(result.travelFee, 50);
  assertEquals(result.grossBeforeDiscount, 250);
  assertEquals(result.discountAmount, 35);
  assertEquals(result.grandTotal, 215);
  assertEquals(result.isFreeSettlement, false);
});

Deno.test('computeCheckoutPricing clamps fixed promo to gross total and flags zero-dollar settlement', () => {
  const result = computeCheckoutPricing({
    items: [{ unitPrice: 40 }],
    promo: {
      discountType: 'fixed',
      discountValue: 100,
    },
  });

  assertEquals(result.discountAmount, 40);
  assertEquals(result.grandTotal, 0);
  assertEquals(result.isFreeSettlement, true);
});

Deno.test('computeCheckoutPricing skips promo when minimum booking total is not met', () => {
  const result = computeCheckoutPricing({
    items: [{ unitPrice: 50 }],
    promo: {
      discountType: 'fixed',
      discountValue: 15,
      minBookingTotal: 100,
    },
  });

  assertEquals(result.discountAmount, 0);
  assertEquals(result.grandTotal, 50);
});
