// Gene - Nov, 04, 2026: Supabase Edge Function creating Stripe Checkout Sessions with Connect destination charges
// Gene - Nov, 08, 2026: Hardened authentication, booking ownership check, and redirect URL allowlist validation
// Gene - Nov, 22, 2026: Server-computed deposit_required / multi-day totals, dynamic currency, and direct transfers handled before Stripe secret check
// Gene - December, 2, 2026: Fixed invalid-token auth bypass (require valid user), routed manual transfers strictly to pending_verification, guarded $0 Stripe fee crash, and enforced dynamic CORS
import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.43.0';
import {
  getCorsHeaders,
  getStripeClient,
  calculatePlatformFee,
  isAllowedRedirectUrl,
  getPublicAppUrl,
  // Gene - Dec, 3, 2026: import zero-decimal currency converter for JPY/KRW support
  toStripeMinorUnits,
  // Gene - Dec, 23, 2026: safe JSON parser helper
  parseJsonBody,
  // Gene - Dec, 24, 2026: fail-closed env check and safe idempotency suffix helper
  getSupabaseAdminEnv,
  sanitizeIdempotencySuffix,
} from '../_shared/stripe.ts';

serve(async (req: Request) => {
  const responseCors = getCorsHeaders(req);
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: responseCors });
  }
  // Gene - Dec, 23, 2026: reject non-POST methods
  if (req.method !== 'POST') {
    return new Response(
      JSON.stringify({ error: 'Method not allowed.' }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 405 },
    );
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized: Authentication required to create a checkout session.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 401 },
      );
    }

    /*
    const body = await req.json();
    */
    // Gene - Dec, 23, 2026: return 400 on malformed JSON body
    const parsedBody = await parseJsonBody(req);
    if (!parsedBody.ok) {
      return new Response(
        JSON.stringify({ error: 'Invalid JSON request body.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }
    const body = parsedBody.data;
    const booking_id = typeof body.booking_id === 'string' ? body.booking_id : undefined;
    const success_url = typeof (body.success_url ?? body.return_url) === 'string'
      ? String(body.success_url ?? body.return_url)
      : undefined;
    const cancel_url = typeof body.cancel_url === 'string' ? body.cancel_url : undefined;
    const payment_method = typeof body.payment_method === 'string' ? body.payment_method : 'stripe_card';
    const payment_reference = body.payment_reference ?? body.reference_number;
    const payment_sender = body.payment_sender ?? body.sender_account;

    if (!booking_id) {
      return new Response(
        JSON.stringify({ error: 'booking_id is required.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    if (success_url && !isAllowedRedirectUrl(success_url)) {
      return new Response(
        JSON.stringify({ error: 'Invalid success_url: Redirect destination is not permitted.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }
    if (cancel_url && !isAllowedRedirectUrl(cancel_url)) {
      return new Response(
        JSON.stringify({ error: 'Invalid cancel_url: Redirect destination is not permitted.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    /*
    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
    );
    */
    // Gene - Dec, 24, 2026: return 503 if Supabase admin env vars are missing
    let adminEnv: { url: string; serviceRoleKey: string };
    try {
      adminEnv = getSupabaseAdminEnv();
    } catch {
      return new Response(
        JSON.stringify({ error: 'Payment service is not configured.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 503 },
      );
    }
    const supabaseAdmin = createClient(adminEnv.url, adminEnv.serviceRoleKey);

    const token = authHeader.replace('Bearer ', '').trim();
    const { data: { user }, error: authError } = await supabaseAdmin.auth.getUser(token);
    if (authError || !user) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized: Invalid or expired authentication token.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 401 },
      );
    }

    const { data: booking, error: bookingError } = await supabaseAdmin
      .from('bookings')
      .select(`
        *,
        businesses (id, name, owner_id, settings, stripe_account_id, stripe_charges_enabled, platform_fee_percent, platform_fee_fixed),
        services (id, name, price, currency, payment_policy, deposit_type, deposit_amount)
      `)
      .eq('id', booking_id)
      .single();

    if (bookingError || !booking) {
      return new Response(
        JSON.stringify({ error: 'Booking not found.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 404 },
      );
    }

    const business = booking.businesses;
    const isOwner = business?.owner_id === user.id;
    const isClient = booking.client_id === user.id;
    if (!isClient && !isOwner) {
      return new Response(
        JSON.stringify({ error: 'Forbidden: You do not own this booking.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 403 },
      );
    }

    if (['cancelled', 'rejected', 'completed', 'no_show'].includes(booking.status)) {
      return new Response(
        JSON.stringify({ error: `Cannot pay for a ${booking.status} booking.` }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
      );
    }

    // Gene - Dec, 24, 2026: reject expired awaiting_payment holds
    if (
      booking.status === 'awaiting_payment' &&
      typeof booking.hold_expires_at === 'string' &&
      Date.parse(booking.hold_expires_at) <= Date.now()
    ) {
      return new Response(
        JSON.stringify({ error: 'This booking hold has expired. Please create a new booking.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
      );
    }

    if (booking.payment_status === 'paid_in_full') {
      return new Response(
        JSON.stringify({ error: 'This booking is already paid in full.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
      );
    }

    const service = booking.services;
    const currencyCode = (
      booking.currency ||
      business?.settings?.currency ||
      service?.currency ||
      'USD'
    ).toString().toUpperCase();
    const stripeCurrency = currencyCode.toLowerCase();

    /*
    let totalPrice = Number(booking.total_price ?? service?.price ?? 0);
    if (booking.booking_model === 'date_range' && booking.date_from && booking.date_to && service?.price) {
      const fromMs = Date.parse(booking.date_from);
      const toMs = Date.parse(booking.date_to);
      if (!Number.isNaN(fromMs) && !Number.isNaN(toMs) && toMs > fromMs) {
        const nights = Math.max(1, Math.round((toMs - fromMs) / (1000 * 60 * 60 * 24)));
        totalPrice = Number((nights * Number(service.price)).toFixed(2));
      }
    }
    const travelFee = Math.max(0, Number(booking.travel_fee ?? 0));
    const grandTotal = Number((totalPrice + travelFee).toFixed(2));
    */
    /*
    // Gene - Dec, 3, 2026: compute base price from service so home_service travel_fee is not added twice on top of booking.total_price
    const isHomeService = booking.fulfillment_type === 'home_service';
    const travelFee = isHomeService ? Math.max(0, Number(booking.travel_fee ?? 0)) : 0;
    let grandTotal: number;
    if (service?.price !== undefined && service?.price !== null) {
      let baseServicePrice = Number(service.price);
      if (booking.booking_model === 'date_range' && booking.date_from && booking.date_to) {
        const fromMs = Date.parse(booking.date_from);
        const toMs = Date.parse(booking.date_to);
        if (!Number.isNaN(fromMs) && !Number.isNaN(toMs) && toMs > fromMs) {
          const nights = Math.max(1, Math.round((toMs - fromMs) / (1000 * 60 * 60 * 24)));
          baseServicePrice = Number((nights * Number(service.price)).toFixed(2));
        }
      }
      grandTotal = Number((baseServicePrice + travelFee).toFixed(2));
    } else {
      grandTotal = Math.max(0, Number(booking.total_price ?? 0));
    }
    const paymentPolicy = service?.payment_policy ?? 'full_upfront';

    let amountToCharge = grandTotal;
    let paymentType = 'full';

    if (paymentPolicy === 'deposit' || paymentPolicy === 'deposit_required') {
      paymentType = 'deposit';
      const depVal = Number(service?.deposit_amount ?? 20);
      if (service?.deposit_type === 'percentage') {
        amountToCharge = Number((grandTotal * (depVal / 100)).toFixed(2));
      } else {
        amountToCharge = Math.min(grandTotal, depVal);
      }
    } else if (paymentPolicy === 'pay_at_venue' || paymentPolicy === 'free_consultation') {
      amountToCharge = 0;
      paymentType = 'pay_at_venue';
    }
    */
    // Gene - Dec, 25, 2026: recompute totals from booking_items, verify promo_redemptions discount, and apply strictest bundled payment policy
    const isHomeService = booking.fulfillment_type === 'home_service';
    const travelFee = isHomeService ? Math.max(0, Number(booking.travel_fee ?? 0)) : 0;
    const { data: bookingItems } = await supabaseAdmin
      .from('booking_items')
      .select('service_id, service_name_snapshot, unit_price, services (id, name, price, payment_policy, deposit_type, deposit_amount)')
      .eq('booking_id', booking.id)
      .order('sort_order', { ascending: true });

    let nights = 1;
    if (booking.booking_model === 'date_range' && booking.date_from && booking.date_to) {
      const fromMs = Date.parse(booking.date_from);
      const toMs = Date.parse(booking.date_to);
      if (!Number.isNaN(fromMs) && !Number.isNaN(toMs) && toMs > fromMs) {
        nights = Math.max(1, Math.round((toMs - fromMs) / (1000 * 60 * 60 * 24)));
      }
    }

    type CheckoutServiceRow = {
      name?: string | null;
      price?: number | null;
      payment_policy?: string | null;
      deposit_type?: string | null;
      deposit_amount?: number | null;
    };

    const itemServices: CheckoutServiceRow[] = [];
    let baseServiceSubtotal = 0;
    if (Array.isArray(bookingItems) && bookingItems.length > 0) {
      for (const row of bookingItems) {
        const joined = (row.services ?? null) as CheckoutServiceRow | null;
        const unit = joined?.price !== undefined && joined?.price !== null
          ? Number(joined.price)
          : Number(row.unit_price ?? 0);
        baseServiceSubtotal += Number((unit * nights).toFixed(2));
        if (joined) itemServices.push(joined);
      }
    } else if (service?.price !== undefined && service?.price !== null) {
      baseServiceSubtotal = Number((Number(service.price) * nights).toFixed(2));
      itemServices.push(service);
    } else {
      baseServiceSubtotal = Math.max(0, Number(booking.total_price ?? 0) - travelFee);
    }

    let discountAmount = 0;
    if (booking.promo_code_id) {
      const { data: redemption } = await supabaseAdmin
        .from('promo_redemptions')
        .select('discount_amount')
        .eq('booking_id', booking.id)
        .eq('promo_code_id', booking.promo_code_id)
        .maybeSingle();
      if (redemption?.discount_amount !== undefined && redemption?.discount_amount !== null) {
        discountAmount = Math.min(baseServiceSubtotal, Math.max(0, Number(redemption.discount_amount)));
      }
    }

    const grandTotal = Number(Math.max(0, baseServiceSubtotal - discountAmount + travelFee).toFixed(2));

    const policyRank = (p?: string | null) => {
      if (p === 'full_upfront') return 3;
      if (p === 'deposit' || p === 'deposit_required') return 2;
      return 1;
    };
    let strictestPolicy = service?.payment_policy ?? 'full_upfront';
    let maxDepositPct = 0;
    let fixedDepositSum = 0;
    if (itemServices.length > 0) {
      strictestPolicy = 'pay_at_venue';
      for (const item of itemServices) {
        const pol = item.payment_policy ?? 'full_upfront';
        if (policyRank(pol) > policyRank(strictestPolicy)) {
          strictestPolicy = pol;
        }
        if (pol === 'deposit' || pol === 'deposit_required') {
          const val = Number(item.deposit_amount ?? 20);
          if (item.deposit_type === 'percentage') {
            maxDepositPct = Math.max(maxDepositPct, val);
          } else {
            fixedDepositSum += val;
          }
        }
      }
    }

    let amountToCharge = grandTotal;
    let paymentType = 'full';
    if (strictestPolicy === 'deposit' || strictestPolicy === 'deposit_required') {
      paymentType = 'deposit';
      if (maxDepositPct > 0) {
        amountToCharge = Number((grandTotal * (maxDepositPct / 100)).toFixed(2));
      } else {
        const fallbackFixed = fixedDepositSum > 0 ? fixedDepositSum : Number(service?.deposit_amount ?? 20);
        amountToCharge = Math.min(grandTotal, fallbackFixed);
      }
    } else if (strictestPolicy === 'pay_at_venue' || strictestPolicy === 'free_consultation') {
      amountToCharge = 0;
      paymentType = 'pay_at_venue';
    }

    const alreadyPaid = Number(booking.amount_paid ?? 0);
    amountToCharge = Number(Math.max(0, Math.min(grandTotal - alreadyPaid, amountToCharge)).toFixed(2));

    // Settle $0 promo-discounted bookings directly without calling Stripe
    if (grandTotal <= 0 && discountAmount > 0) {
      const requiresApproval = Boolean(business?.settings?.requires_approval);
      const nextStatus = requiresApproval ? 'pending' : 'confirmed';
      await supabaseAdmin
        .from('bookings')
        .update({
          status: nextStatus,
          payment_status: 'paid_in_full',
          total_price: 0,
          amount_due: 0,
          hold_expires_at: null,
          updated_at: new Date().toISOString(),
        })
        .eq('id', booking.id);

      const defaultTarget = `${getPublicAppUrl()}/my-bookings`;
      const target = success_url || defaultTarget;
      return new Response(
        JSON.stringify({
          session_id: `promo_free_${booking.id.slice(0, 8)}`,
          checkout_url: `${target}${target.includes('?') ? '&' : '?'}status=success&booking_id=${booking.id}`,
          amount_due_now: 0,
          currency: currencyCode,
          payment_status: 'paid_in_full',
          free_promo_settled: true,
        }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
      );
    }

    // Handle direct transfer methods (GCash, Maya, Bank Transfer) BEFORE checking STRIPE_SECRET_KEY
    if (payment_method !== 'stripe_card') {
      if (!['gcash', 'maya', 'bank_transfer'].includes(payment_method)) {
        return new Response(
          JSON.stringify({ error: `Unsupported payment method: ${payment_method}` }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
        );
      }

      /*
      const referenceCode = typeof payment_reference === 'string' ? payment_reference.trim() : '';
      if (referenceCode.length < 4) {
        return new Response(
          JSON.stringify({ error: 'A valid payment reference number (minimum 4 characters) is required.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
        );
      }

      const senderStr = typeof payment_sender === 'string' && payment_sender.trim() ? payment_sender.trim() : null;
      */
      /*
      // Gene - Dec, 24, 2026: reject disabled manual methods and cap reference/sender lengths
      const pmConfig = business?.settings?.payment_methods as Record<string, unknown> | undefined;
      const enabledKey = payment_method === 'bank_transfer' ? 'bank_enabled' : `${payment_method}_enabled`;
      if (pmConfig && pmConfig[enabledKey] === false) {
        return new Response(
          JSON.stringify({ error: `${payment_method} is not enabled for this business.` }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
        );
      }
      */
      // Gene - Dec, 25, 2026: require explicit opt-in (=== true) for manual transfer methods
      const pmConfig = business?.settings?.payment_methods as Record<string, unknown> | undefined;
      const enabledKey = payment_method === 'bank_transfer' ? 'bank_enabled' : `${payment_method}_enabled`;
      if (pmConfig?.[enabledKey] !== true) {
        return new Response(
          JSON.stringify({ error: `${payment_method} is not enabled for this business.` }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
        );
      }

      const referenceCode = typeof payment_reference === 'string' ? payment_reference.trim() : '';
      if (referenceCode.length < 4 || referenceCode.length > 120) {
        return new Response(
          JSON.stringify({ error: 'A valid payment reference number (4 to 120 characters) is required.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
        );
      }

      const senderStr = typeof payment_sender === 'string' && payment_sender.trim()
        ? payment_sender.trim().slice(0, 120)
        : null;
      const holdUntil = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();

      // Gene - Dec, 23, 2026: return idempotent 200 on duplicate pending reference and block conflicting pending refs
      const { data: existingPending } = await supabaseAdmin
        .from('payments')
        .select('id')
        .eq('booking_id', booking.id)
        .eq('payment_status', 'pending')
        .eq('payment_reference', referenceCode)
        .maybeSingle();

      if (existingPending) {
        const defaultTarget = `${getPublicAppUrl()}/my-bookings`;
        const target = success_url || defaultTarget;
        return new Response(
          JSON.stringify({
            session_id: `manual_${payment_method}_${booking.id.slice(0, 8)}`,
            checkout_url: `${target}${target.includes('?') ? '&' : '?'}payment_pending=true&booking_id=${booking.id}&method=${payment_method}`,
            amount_due_now: amountToCharge,
            currency: currencyCode,
            payment_method,
            payment_reference: referenceCode,
            payment_status: 'pending_verification',
            direct_transfer: true,
          }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
        );
      }

      if (booking.payment_status === 'pending_verification') {
        return new Response(
          JSON.stringify({ error: 'A manual payment reference is already pending verification for this booking.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
        );
      }

      // Security fix (#5): NEVER mark unverified direct transfers as paid_in_full/succeeded from client call.
      const { error: updErr } = await supabaseAdmin
        .from('bookings')
        .update({
          status: 'pending',
          payment_status: 'pending_verification',
          hold_expires_at: holdUntil,
          payment_method,
          payment_reference: referenceCode,
          payment_sender: senderStr,
          updated_at: new Date().toISOString(),
        })
        .eq('id', booking.id);

      if (updErr) {
        console.error('[create-checkout-session] Failed to update booking for manual transfer:', updErr);
        return new Response(
          JSON.stringify({ error: 'Failed to submit manual payment reference.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
        );
      }

      const { error: payInsErr } = await supabaseAdmin.from('payments').insert({
        booking_id: booking.id,
        business_id: business.id,
        client_id: booking.client_id,
        gross_amount: amountToCharge > 0 ? amountToCharge : grandTotal,
        platform_fee: 0,
        net_amount: amountToCharge > 0 ? amountToCharge : grandTotal,
        currency: currencyCode,
        payment_type: paymentType === 'deposit' ? 'deposit' : 'full',
        payment_status: 'pending',
        payment_method,
        payment_reference: referenceCode,
        payment_sender: senderStr,
      });

      if (payInsErr) {
        console.error('[create-checkout-session] Failed to record pending manual payment:', payInsErr);
        return new Response(
          JSON.stringify({ error: 'Failed to record manual payment.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
        );
      }

      if (business.owner_id) {
        await supabaseAdmin.from('notifications').insert({
          user_id: business.owner_id,
          business_id: business.id,
          booking_id: booking.id,
          title: 'Manual Payment Verification Required',
          body: `${payment_method.toUpperCase()} Ref #${referenceCode} submitted for booking #${booking.id.slice(0, 8).toUpperCase()}.`,
          type: 'payment_verification_required',
        });
      }

      const defaultTarget = `${getPublicAppUrl()}/my-bookings`;
      const target = success_url || defaultTarget;
      return new Response(
        JSON.stringify({
          session_id: `manual_${payment_method}_${booking.id.slice(0, 8)}`,
          checkout_url: `${target}${target.includes('?') ? '&' : '?'}payment_pending=true&booking_id=${booking.id}&method=${payment_method}`,
          amount_due_now: amountToCharge,
          currency: currencyCode,
          payment_method,
          payment_reference: referenceCode,
          payment_status: 'pending_verification',
          direct_transfer: true,
        }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
      );
    }

    if (amountToCharge <= 0) {
      return new Response(
        JSON.stringify({ error: 'No upfront card payment is due for this booking.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    const stripeKey = Deno.env.get('STRIPE_SECRET_KEY');
    if (!stripeKey) {
      return new Response(
        JSON.stringify({ error: 'Online card payments are not currently configured on this server.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 503 },
      );
    }

    const stripe = getStripeClient();
    /*
    const amountCents = Math.round(amountToCharge * 100);
    const feePercent = Number(business.platform_fee_percent ?? 2.5);
    const feeFixedCents = Math.round(Number(business.platform_fee_fixed ?? 0.3) * 100);
    */
    // Gene - Dec, 3, 2026: convert amounts with zero-decimal currency check
    const amountCents = toStripeMinorUnits(amountToCharge, currencyCode);
    const feePercent = Number(business.platform_fee_percent ?? 2.5);
    const feeFixedCents = toStripeMinorUnits(Number(business.platform_fee_fixed ?? 0.3), currencyCode);
    const platformFeeCents = Math.min(
      Math.max(0, amountCents - 1),
      calculatePlatformFee(amountCents, feePercent, feeFixedCents),
    );

    const publicBase = getPublicAppUrl();
    const resolvedSuccessUrl = success_url || `${publicBase}/booking-return?booking_id=${booking.id}&status=success`;
    const resolvedCancelUrl = cancel_url || `${publicBase}/booking-return?booking_id=${booking.id}&status=cancelled`;
    // Gene - Dec, 24, 2026: match booking hold expiry to the 30-minute Stripe Checkout session
    const expiresAtSec = Math.floor(Date.now() / 1000) + 1800;

    const sessionParams: Record<string, unknown> = {
      payment_method_types: ['card'],
      mode: 'payment',
      line_items: [
        {
          price_data: {
            currency: stripeCurrency,
            unit_amount: amountCents,
            product_data: {
              name: `${service?.name ?? 'Booking'} — ${business.name}`,
              description: paymentType === 'deposit'
                ? `Deposit payment (${currencyCode} ${amountToCharge.toFixed(2)} of ${currencyCode} ${grandTotal.toFixed(2)})`
                : 'Full upfront booking payment',
            },
          },
          quantity: 1,
        },
      ],
      metadata: {
        booking_id: booking.id,
        business_id: business.id,
        payment_type: paymentType,
      },
      success_url: resolvedSuccessUrl,
      cancel_url: resolvedCancelUrl,
      /*
      expires_at: Math.floor(Date.now() / 1000) + 1800,
      */
      expires_at: expiresAtSec,
    };

    if (business.stripe_account_id && business.stripe_charges_enabled) {
      sessionParams.payment_intent_data = {
        application_fee_amount: platformFeeCents,
        transfer_data: {
          destination: business.stripe_account_id,
        },
      };
    }

    /*
    const session = await stripe.checkout.sessions.create(sessionParams);
    */
    /*
    // Gene - Dec, 23, 2026: pass idempotency key so retries don't create duplicate Checkout Sessions
    const clientKey = typeof body.idempotency_key === 'string' && body.idempotency_key.trim().length > 0
      ? body.idempotency_key.trim()
      : null;
    const idempotencyKey =
      clientKey ||
      `checkout_${booking.id}_${toStripeMinorUnits(alreadyPaid, currencyCode)}_${amountCents}_${Math.floor(Date.now() / 30000)}`;
    const session = await stripe.checkout.sessions.create(sessionParams, { idempotencyKey });
    */
    // Gene - Dec, 24, 2026: scope client idempotency keys to this booking so callers cannot collide across bookings
    const rawClientKey = typeof body.idempotency_key === 'string' ? sanitizeIdempotencySuffix(body.idempotency_key) : '';
    const idempotencyKey = rawClientKey
      ? `checkout_${booking.id}_${rawClientKey}`
      : `checkout_${booking.id}_${toStripeMinorUnits(alreadyPaid, currencyCode)}_${amountCents}_${Math.floor(Date.now() / 30000)}`;
    const session = await stripe.checkout.sessions.create(sessionParams, { idempotencyKey });

    await supabaseAdmin
      .from('bookings')
      .update({
        hold_expires_at: new Date(expiresAtSec * 1000).toISOString(),
        updated_at: new Date().toISOString(),
      })
      .eq('id', booking.id)
      .eq('status', 'awaiting_payment');

    return new Response(
      JSON.stringify({
        session_id: session.id,
        checkout_url: session.url,
        url: session.url,
        amount_due_now: amountToCharge,
        currency: currencyCode,
        payment_type: paymentType,
      }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
    );
  } catch (err) {
    console.error('[create-checkout-session] Error:', err);
    return new Response(
      JSON.stringify({ error: 'Unable to create checkout session.' }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
    );
  }
});
