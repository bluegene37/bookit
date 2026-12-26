// Gene - Dec, 25, 2026: pure multi-service checkout subtotal, promo cap, and zero-dollar settlement calculator

export interface CheckoutLineItem {
  unitPrice: number;
  quantity?: number;
}

export interface PromoSpec {
  discountType: 'percent' | 'fixed';
  discountValue: number;
  maxDiscountCap?: number | null;
  minBookingTotal?: number | null;
}

export interface CheckoutPricingResult {
  subtotal: number;
  travelFee: number;
  grossBeforeDiscount: number;
  discountAmount: number;
  grandTotal: number;
  isFreeSettlement: boolean;
}

function roundMoney(value: number): number {
  return Number(Math.max(0, value).toFixed(2));
}

export function computeCheckoutPricing(params: {
  items: CheckoutLineItem[];
  travelFee?: number;
  promo?: PromoSpec | null;
}): CheckoutPricingResult {
  const rawSubtotal = params.items.reduce((sum, item) => {
    const qty = Math.max(1, item.quantity ?? 1);
    const price = Math.max(0, Number(item.unitPrice) || 0);
    return sum + price * qty;
  }, 0);
  const subtotal = roundMoney(rawSubtotal);
  const travelFee = roundMoney(Math.max(0, Number(params.travelFee ?? 0) || 0));
  const grossBeforeDiscount = roundMoney(subtotal + travelFee);

  let discountAmount = 0;
  const promo = params.promo;
  if (promo && grossBeforeDiscount > 0) {
    const minReq = Math.max(0, Number(promo.minBookingTotal ?? 0) || 0);
    if (grossBeforeDiscount >= minReq) {
      if (promo.discountType === 'percent') {
        const pct = Math.min(100, Math.max(0, Number(promo.discountValue) || 0));
        discountAmount = roundMoney(grossBeforeDiscount * (pct / 100));
        if (
          promo.maxDiscountCap !== undefined &&
          promo.maxDiscountCap !== null &&
          promo.maxDiscountCap >= 0
        ) {
          discountAmount = Math.min(discountAmount, roundMoney(promo.maxDiscountCap));
        }
      } else {
        discountAmount = roundMoney(Math.max(0, Number(promo.discountValue) || 0));
      }
      discountAmount = Math.min(discountAmount, grossBeforeDiscount);
    }
  }

  const grandTotal = roundMoney(grossBeforeDiscount - discountAmount);
  return {
    subtotal,
    travelFee,
    grossBeforeDiscount,
    discountAmount,
    grandTotal,
    isFreeSettlement: grandTotal <= 0.009,
  };
}
