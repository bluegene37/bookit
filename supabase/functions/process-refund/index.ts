// Gene - Nov, 04, 2026: Supabase Edge Function processing full & partial Stripe Connect refunds
// Gene - December, 2, 2026: Fixed cross-tenant IDOR (verify payment.booking_id === booking_id), unconditional JWT auth, idempotency key, remaining refundable balance check, and server-derived created_by
import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.43.0';
// import { getCorsHeaders, getStripeClient } from '../_shared/stripe.ts';
// Gene - Dec, 3, 2026: import toStripeMinorUnits for zero-decimal currency refunds
// Gene - Dec, 23, 2026: import parseJsonBody helper
// Gene - Dec, 24, 2026: import getSupabaseAdminEnv to fail closed when env vars are missing
// Gene - Dec, 29, 2026: import unwrapRelation to handle joined business relation types in Deno check
// import { getCorsHeaders, getStripeClient, toStripeMinorUnits, parseJsonBody, getSupabaseAdminEnv } from '../_shared/stripe.ts';
import { getCorsHeaders, getStripeClient, toStripeMinorUnits, parseJsonBody, getSupabaseAdminEnv, unwrapRelation } from '../_shared/stripe.ts';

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
        JSON.stringify({ error: 'Unauthorized: Missing or invalid Authorization header.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 401 },
      );
    }

    /*
    const { payment_id, booking_id, amount, reason = 'requested_by_customer' } = await req.json();
    */
    // Gene - Dec, 23, 2026: return 400 on malformed JSON body
    const parsedBody = await parseJsonBody(req);
    if (!parsedBody.ok) {
      return new Response(
        JSON.stringify({ error: 'Invalid JSON request body.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }
    const payment_id = typeof parsedBody.data.payment_id === 'string' ? parsedBody.data.payment_id : undefined;
    const booking_id = typeof parsedBody.data.booking_id === 'string' ? parsedBody.data.booking_id : undefined;
    const amount = parsedBody.data.amount;
    /*
    const reason = typeof parsedBody.data.reason === 'string' ? parsedBody.data.reason : 'requested_by_customer';
    */
    // Gene - Dec, 24, 2026: trim and bound refund reason length
    const rawReason = typeof parsedBody.data.reason === 'string' ? parsedBody.data.reason.trim() : '';
    const reason = rawReason.slice(0, 500) || 'requested_by_customer';

    if (!payment_id || !booking_id) {
      return new Response(
        JSON.stringify({ error: 'payment_id and booking_id are required.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    /*
    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
    );
    */
    // Gene - Dec, 24, 2026: fail closed if Supabase admin env vars are missing
    let adminEnv: { url: string; serviceRoleKey: string };
    try {
      adminEnv = getSupabaseAdminEnv();
    } catch {
      return new Response(
        JSON.stringify({ error: 'Refund service is not configured.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 503 },
      );
    }
    const supabaseAdmin = createClient(adminEnv.url, adminEnv.serviceRoleKey);

    const token = authHeader.replace('Bearer ', '').trim();
    const { data: { user }, error: authError } = await supabaseAdmin.auth.getUser(token);
    if (authError || !user) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized: Invalid user token.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 401 },
      );
    }

    // Fetch booking + business + payment and verify strict cross-tenant ownership
    const { data: booking, error: bkErr } = await supabaseAdmin
      .from('bookings')
      // .select('id, business_id, client_id, total_price, amount_paid, businesses (owner_id, name)')
      // Gene - Dec, 3, 2026: include booking status so amount_due stays reconciled after refunds
      // .select('id, business_id, client_id, status, total_price, amount_paid, businesses (owner_id, name)')
      // Gene - Dec, 23, 2026: include Connect fields so reverse_transfer only runs on Connect charges
      .select('id, business_id, client_id, status, total_price, amount_paid, businesses (owner_id, name, stripe_account_id, stripe_charges_enabled)')
      .eq('id', booking_id)
      .single();

    if (bkErr || !booking) {
      return new Response(
        JSON.stringify({ error: 'Booking not found.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 404 },
      );
    }

    const { data: callerProfile } = await supabaseAdmin
      .from('profiles')
      .select('role')
      .eq('id', user.id)
      .maybeSingle();

    const isPlatformAdmin = callerProfile?.role === 'admin';
    // Gene - Dec, 29, 2026: unwrap booking.businesses so Deno sees a single object or null
    const business = unwrapRelation(booking.businesses);
    // const isBusinessOwner = booking.businesses?.owner_id === user.id;
    const isBusinessOwner = business?.owner_id === user.id;

    if (!isBusinessOwner && !isPlatformAdmin) {
      return new Response(
        JSON.stringify({ error: 'Forbidden: Only the business owner or administrator can issue refunds.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 403 },
      );
    }

    const { data: payment, error: payError } = await supabaseAdmin
      .from('payments')
      .select('*')
      .eq('id', payment_id)
      .single();

    if (payError || !payment) {
      return new Response(
        JSON.stringify({ error: 'Payment transaction not found.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 404 },
      );
    }

    // Security fix (#6): Strictly bind payment to the verified booking and tenant business (prevents cross-tenant IDOR)
    if (payment.booking_id !== booking.id || payment.business_id !== booking.business_id) {
      return new Response(
        JSON.stringify({ error: 'Forbidden: Payment does not belong to the specified booking.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 403 },
      );
    }

    /*
    if (payment.payment_status === 'refunded' || payment.payment_status === 'failed') {
      return new Response(
        JSON.stringify({ error: `Cannot refund a payment with status ${payment.payment_status}.` }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
      );
    }
    */
    // Gene - Dec, 3, 2026: only allow refunding settled or partially refunded payments, blocking unverified pending transfers
    if (!['succeeded', 'partially_refunded'].includes(payment.payment_status)) {
      return new Response(
        JSON.stringify({ error: `Cannot refund a payment with status ${payment.payment_status}.` }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
      );
    }

    /*
    // Check remaining refundable balance across prior refunds to block double-refund races
    const { data: priorRefunds, error: refLookupErr } = await supabaseAdmin
      .from('refunds')
      .select('amount, status')
      .eq('payment_id', payment.id)
      .in('status', ['succeeded', 'pending']);

    if (refLookupErr) {
      return new Response(
        JSON.stringify({ error: 'Could not verify prior refunds.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
      );
    }

    const alreadyRefunded = (priorRefunds ?? []).reduce((sum, r) => sum + Number(r.amount ?? 0), 0);
    const grossAmount = Number(payment.gross_amount ?? 0);
    const remainingRefundable = Number(Math.max(0, grossAmount - alreadyRefunded).toFixed(2));

    if (remainingRefundable <= 0) {
      return new Response(
        JSON.stringify({ error: 'This payment has already been fully refunded.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
      );
    }

    const requestedAmount = amount !== undefined && amount !== null ? Number(amount) : remainingRefundable;
    if (!Number.isFinite(requestedAmount) || requestedAmount <= 0 || requestedAmount > remainingRefundable + 0.001) {
      return new Response(
        JSON.stringify({ error: `Refund amount must be between 0.01 and ${remainingRefundable.toFixed(2)}.` }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    const refundAmount = Number(Math.min(remainingRefundable, requestedAmount).toFixed(2));
    const totalRefundedAfter = Number((alreadyRefunded + refundAmount).toFixed(2));
    const isFullRefund = totalRefundedAfter >= grossAmount - 0.009;
    let stripeRefundId: string | null = null;

    if (payment.stripe_payment_intent_id) {
      const stripeKey = Deno.env.get('STRIPE_SECRET_KEY');
      if (!stripeKey) {
        return new Response(
          JSON.stringify({ error: 'Stripe secret key is not configured for card refunds.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 503 },
        );
      }

      const stripe = getStripeClient();
      const payCurrency = (payment.currency || 'USD').toString().toUpperCase();
      const refundAmountCents = toStripeMinorUnits(refundAmount, payCurrency);
      const idempotencyKey = `refund_${payment.id}_${toStripeMinorUnits(alreadyRefunded, payCurrency)}_${refundAmountCents}`;

      // Gene - Dec, 23, 2026: only set reverse_transfer when the business uses Stripe Connect
      const isConnectCharge = Boolean(
        booking.businesses?.stripe_account_id && booking.businesses?.stripe_charges_enabled,
      );
      const refundParams: Record<string, unknown> = {
        payment_intent: payment.stripe_payment_intent_id,
        amount: refundAmountCents,
        reason: ['duplicate', 'fraudulent', 'requested_by_customer'].includes(reason)
          ? reason
          : 'requested_by_customer',
      };
      if (isConnectCharge) {
        refundParams.reverse_transfer = true;
      }
      const stripeRefund = await stripe.refunds.create(refundParams, { idempotencyKey });
      stripeRefundId = stripeRefund.id;
    }

    // Record refund using server-verified user.id (never trust client-supplied created_by)
    const { data: refundRow, error: insRefErr } = await supabaseAdmin
      .from('refunds')
      .insert({
        payment_id: payment.id,
        booking_id: booking.id,
        stripe_refund_id: stripeRefundId,
        amount: refundAmount,
        reason,
        status: 'succeeded',
        created_by: user.id,
      })
      .select()
      .single();

    if (insRefErr) {
      if (insRefErr.code === '23505' && stripeRefundId) {
        const { data: existingRef } = await supabaseAdmin
          .from('refunds')
          .select('id, amount')
          .eq('stripe_refund_id', stripeRefundId)
          .maybeSingle();
        if (existingRef) {
          return new Response(
            JSON.stringify({
              refund_id: existingRef.id,
              stripe_refund_id: stripeRefundId,
              amount_refunded: Number(existingRef.amount ?? refundAmount),
              status: payment.payment_status,
            }),
            { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
          );
        }
      }
      console.error('[process-refund] Failed to insert refund record:', insRefErr);
      return new Response(
        JSON.stringify({ error: 'Failed to record refund ledger entry.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
      );
    }

    const newPaymentStatus = isFullRefund ? 'refunded' : 'partially_refunded';
    const { error: updPayErr } = await supabaseAdmin
      .from('payments')
      .update({ payment_status: newPaymentStatus })
      .eq('id', payment.id);

    if (updPayErr) {
      console.error('[process-refund] Failed to update payment status:', updPayErr);
      return new Response(
        JSON.stringify({ error: 'Refund recorded, but payment status update failed.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
      );
    }

    const updatedPaid = Number(Math.max(0, Number(booking.amount_paid ?? 0) - refundAmount).toFixed(2));
    const isCancelledOrRejected = booking.status === 'cancelled' || booking.status === 'rejected';
    const updatedDue = isCancelledOrRejected
      ? 0
      : Number(Math.max(0, Number(booking.total_price ?? 0) - updatedPaid).toFixed(2));
    const { error: updBkErr } = await supabaseAdmin
      .from('bookings')
      .update({
        payment_status: newPaymentStatus,
        amount_paid: updatedPaid,
        amount_due: updatedDue,
        updated_at: new Date().toISOString(),
      })
      .eq('id', booking.id);

    if (updBkErr) {
      console.error('[process-refund] Failed to update booking payment status:', updBkErr);
      return new Response(
        JSON.stringify({ error: 'Refund recorded, but booking balance update failed.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
      );
    }

    if (booking.client_id) {
      const currencyCode = (payment.currency || 'USD').toString().toUpperCase();
      await supabaseAdmin.from('notifications').insert({
        user_id: booking.client_id,
        business_id: booking.business_id,
        booking_id: booking.id,
        title: isFullRefund ? 'Full Refund Processed' : 'Partial Refund Processed',
        body: `A refund of ${currencyCode} ${refundAmount.toFixed(2)} was processed for your booking at ${booking.businesses?.name ?? 'your provider'}.`,
        type: 'refund_processed',
      });
    }

    return new Response(
      JSON.stringify({
        refund_id: refundRow.id,
        stripe_refund_id: stripeRefundId,
        amount_refunded: refundAmount,
        status: newPaymentStatus,
      }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
    );
    */
    // Gene - Dec, 24, 2026: use atomic row-locking refund RPCs to eliminate concurrent double-refund races
    const requestedAmount = amount !== undefined && amount !== null ? Number(amount) : null;
    if (requestedAmount !== null && (!Number.isFinite(requestedAmount) || requestedAmount <= 0)) {
      return new Response(
        JSON.stringify({ error: 'Refund amount must be greater than 0.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    const mapRpcErrorStatus = (code?: string): number => {
      if (code === 'P0002') return 404;
      if (code === '42501') return 403;
      if (code === '22023') return 400;
      if (code === 'P0001' || code === '23505') return 409;
      return 500;
    };

    const currencyCode = (payment.currency || 'USD').toString().toUpperCase();

    if (!payment.stripe_payment_intent_id) {
      const { data: manualRes, error: manualErr } = await supabaseAdmin.rpc(
        'record_manual_refund_atomic',
        {
          p_payment_id: payment.id,
          p_booking_id: booking.id,
          p_amount: requestedAmount,
          p_reason: reason,
          p_created_by: user.id,
        },
      );

      if (manualErr || !manualRes) {
        console.error('[process-refund] record_manual_refund_atomic failed:', manualErr);
        const status = mapRpcErrorStatus(manualErr?.code);
        return new Response(
          JSON.stringify({ error: status < 500 ? (manualErr?.message ?? 'Refund request rejected.') : 'Failed to record refund.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status },
        );
      }

      const resData = manualRes as {
        refund_id: string;
        amount_refunded: number;
        status: string;
        is_full_refund: boolean;
      };
      const refundedAmt = Number(resData.amount_refunded ?? 0);

      if (booking.client_id) {
        await supabaseAdmin.from('notifications').insert({
          user_id: booking.client_id,
          business_id: booking.business_id,
          booking_id: booking.id,
          title: resData.is_full_refund ? 'Full Refund Processed' : 'Partial Refund Processed',
          // Gene - Dec, 29, 2026: use unwrapped business relation for provider name
          // body: `A refund of ${currencyCode} ${refundedAmt.toFixed(2)} was processed for your booking at ${booking.businesses?.name ?? 'your provider'}.`,
          body: `A refund of ${currencyCode} ${refundedAmt.toFixed(2)} was processed for your booking at ${business?.name ?? 'your provider'}.`,
          type: 'refund_processed',
        });
      }

      return new Response(
        JSON.stringify({
          refund_id: resData.refund_id,
          stripe_refund_id: null,
          amount_refunded: refundedAmt,
          status: resData.status,
        }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
      );
    }

    const stripeKey = Deno.env.get('STRIPE_SECRET_KEY');
    if (!stripeKey) {
      return new Response(
        JSON.stringify({ error: 'Stripe secret key is not configured for card refunds.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 503 },
      );
    }

    const { data: reservation, error: reserveErr } = await supabaseAdmin.rpc(
      'reserve_stripe_refund',
      {
        p_payment_id: payment.id,
        p_booking_id: booking.id,
        p_amount: requestedAmount,
        p_reason: reason,
        p_created_by: user.id,
      },
    );

    if (reserveErr || !reservation) {
      console.error('[process-refund] reserve_stripe_refund failed:', reserveErr);
      const status = mapRpcErrorStatus(reserveErr?.code);
      return new Response(
        JSON.stringify({ error: status < 500 ? (reserveErr?.message ?? 'Refund request rejected.') : 'Could not reserve refund.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status },
      );
    }

    const resv = reservation as {
      reservation_id: string;
      refund_amount: number;
      is_full_refund: boolean;
      currency: string;
    };
    const payCurrency = (resv.currency || currencyCode).toUpperCase();
    const refundAmount = Number(resv.refund_amount ?? 0);
    const refundAmountCents = toStripeMinorUnits(refundAmount, payCurrency);
    const idempotencyKey = `refund_${resv.reservation_id}`;

    // Only reverse Connect transfer when this charge actually carried a Connect platform fee
    const recordedFee = Number(payment.platform_fee ?? payment.application_fee_amount ?? 0);
    // Gene - Dec, 29, 2026: use unwrapped business relation for Connect flags
    // const isConnectCharge = Boolean(
    //   booking.businesses?.stripe_account_id &&
    //     booking.businesses?.stripe_charges_enabled &&
    //     recordedFee > 0,
    // );
    const isConnectCharge = Boolean(
      business?.stripe_account_id &&
        business?.stripe_charges_enabled &&
        recordedFee > 0,
    );
    const refundParams: Record<string, unknown> = {
      payment_intent: payment.stripe_payment_intent_id,
      amount: refundAmountCents,
      reason: ['duplicate', 'fraudulent', 'requested_by_customer'].includes(reason)
        ? reason
        : 'requested_by_customer',
    };
    if (isConnectCharge) {
      refundParams.reverse_transfer = true;
    }

    let stripeRefundId: string;
    try {
      const stripe = getStripeClient();
      const stripeRefund = await stripe.refunds.create(refundParams, { idempotencyKey });
      stripeRefundId = stripeRefund.id;
    } catch (stripeErr) {
      console.error('[process-refund] Stripe refund failed, releasing reservation:', stripeErr);
      await supabaseAdmin.rpc('finalize_stripe_refund', {
        p_reservation_id: resv.reservation_id,
        p_stripe_refund_id: null,
        p_success: false,
      });
      return new Response(
        JSON.stringify({ error: 'Stripe could not process this refund.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 502 },
      );
    }

    const { data: finalized, error: finalizeErr } = await supabaseAdmin.rpc(
      'finalize_stripe_refund',
      {
        p_reservation_id: resv.reservation_id,
        p_stripe_refund_id: stripeRefundId,
        p_success: true,
      },
    );

    if (finalizeErr || !finalized) {
      console.error('[process-refund] finalize_stripe_refund failed:', finalizeErr);
      return new Response(
        JSON.stringify({ error: 'Refund succeeded on Stripe, but ledger finalization failed.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
      );
    }

    const finData = finalized as {
      already_reconciled: boolean;
      refund_id: string;
      amount_refunded: number;
      status: string;
      is_full_refund: boolean;
    };
    const finalAmount = Number(finData.amount_refunded ?? refundAmount);

    if (!finData.already_reconciled && booking.client_id) {
      await supabaseAdmin.from('notifications').insert({
        user_id: booking.client_id,
        business_id: booking.business_id,
        booking_id: booking.id,
        title: finData.is_full_refund ? 'Full Refund Processed' : 'Partial Refund Processed',
        // Gene - Dec, 29, 2026: use unwrapped business relation for provider name
        // body: `A refund of ${payCurrency} ${finalAmount.toFixed(2)} was processed for your booking at ${booking.businesses?.name ?? 'your provider'}.`,
        body: `A refund of ${payCurrency} ${finalAmount.toFixed(2)} was processed for your booking at ${business?.name ?? 'your provider'}.`,
        type: 'refund_processed',
      });
    }

    return new Response(
      JSON.stringify({
        refund_id: finData.refund_id,
        stripe_refund_id: stripeRefundId,
        amount_refunded: finalAmount,
        status: finData.status,
      }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
    );
  } catch (err) {
    console.error('[process-refund] Error:', err);
    return new Response(
      JSON.stringify({ error: 'Unable to process refund.' }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
    );
  }
});
