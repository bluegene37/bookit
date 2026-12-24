// Gene - Nov, 04, 2026: Supabase Edge Function listening for Stripe Checkout & Connect Webhook Events
// Gene - December, 2, 2026: Fixed Deno WebCrypto constructEventAsync, added session idempotency, DB error checks, real receipt_url, and requires_approval handling
import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.43.0';
// import { getStripeClient } from '../_shared/stripe.ts';
// Gene - Dec, 3, 2026: import fromStripeMinorUnits for zero-decimal currency webhooks
// Gene - Dec, 23, 2026: import isZeroDecimalCurrency for platform fee clamping
// Gene - Dec, 24, 2026: import getSupabaseAdminEnv to fail closed when env vars are missing
import { getStripeClient, fromStripeMinorUnits, isZeroDecimalCurrency, getSupabaseAdminEnv } from '../_shared/stripe.ts';

serve(async (req: Request) => {
  // Gene - Dec, 23, 2026: reject non-POST webhook requests
  if (req.method !== 'POST') {
    return new Response('Method not allowed', { status: 405 });
  }
  const signature = req.headers.get('stripe-signature');
  const webhookSecret = Deno.env.get('STRIPE_WEBHOOK_SECRET');

  if (!signature || !webhookSecret) {
    return new Response('Missing Stripe signature or webhook secret.', { status: 400 });
  }

  let event;
  const stripe = getStripeClient();

  try {
    const body = await req.text();
    /*
    // Previous synchronous call crashes on Deno WebCrypto runtime:
    event = stripe.webhooks.constructEvent(body, signature, webhookSecret);
    */
    event = await stripe.webhooks.constructEventAsync(body, signature, webhookSecret);
  } catch (err) {
    console.error('[stripe-webhook] Signature verification failed:', err);
    return new Response('Invalid webhook signature', { status: 400 });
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
    return new Response('Webhook server is not configured.', { status: 503 });
  }
  const supabaseAdmin = createClient(adminEnv.url, adminEnv.serviceRoleKey);

  // Gene - Dec, 23, 2026: shared handler for paid checkout sessions (sync and async) plus cancellation-race alerts
  const settleCheckoutSession = async (session: {
    id: string;
    metadata?: Record<string, string> | null;
    currency?: string | null;
    amount_total?: number | null;
    payment_intent?: unknown;
    payment_status?: string | null;
  }) => {
    const metadata = session.metadata ?? {};
    const bookingId = metadata.booking_id;
    /*
    const businessId = metadata.business_id;
    */
    const paymentType = metadata.payment_type || 'full';

    if (!bookingId) {
      console.warn('[stripe-webhook] checkout session missing booking_id metadata');
      return null;
    }

    const { data: existingPayment, error: lookupErr } = await supabaseAdmin
      .from('payments')
      .select('id')
      .eq('stripe_checkout_session_id', session.id)
      .maybeSingle();

    if (lookupErr) {
      console.error('[stripe-webhook] Payment idempotency lookup failed:', lookupErr);
      return new Response('Database lookup error', { status: 500 });
    }
    if (existingPayment) {
      console.log(`[stripe-webhook] Duplicate delivery ignored for session ${session.id}`);
      return null;
    }

    const { data: booking, error: bkErr } = await supabaseAdmin
      .from('bookings')
      .select('*, businesses (name, owner_id, settings, stripe_account_id, stripe_charges_enabled, platform_fee_percent, platform_fee_fixed)')
      .eq('id', bookingId)
      .single();

    if (bkErr || !booking) {
      console.error('[stripe-webhook] Booking fetch failed:', bkErr);
      return new Response('Booking not found', { status: 500 });
    }

    const currencyCode = (session.currency || booking.currency || 'usd').toUpperCase();
    const grossAmount = fromStripeMinorUnits(session.amount_total ?? 0, currencyCode);
    const hasConnectCharges = Boolean(
      booking.businesses?.stripe_account_id && booking.businesses?.stripe_charges_enabled,
    );
    const feePercent = Number(booking.businesses?.platform_fee_percent ?? 2.5);
    const feeFixed = Number(booking.businesses?.platform_fee_fixed ?? 0.3);
    const rawPlatformFee = hasConnectCharges
      ? Number(((grossAmount * (feePercent / 100)) + feeFixed).toFixed(2))
      : 0;
    const minRemainder = isZeroDecimalCurrency(currencyCode) ? 1 : 0.01;
    const platformFee = hasConnectCharges
      ? Number(Math.min(Math.max(0, grossAmount - minRemainder), rawPlatformFee).toFixed(2))
      : 0;
    const netAmount = Number(Math.max(0, grossAmount - platformFee).toFixed(2));

    let receiptUrl: string | null = null;
    if (typeof session.payment_intent === 'string' && session.payment_intent.length > 0) {
      try {
        const pi = await stripe.paymentIntents.retrieve(session.payment_intent, {
          expand: ['latest_charge'],
        });
        const latestCharge = pi.latest_charge as { receipt_url?: string } | null;
        receiptUrl = latestCharge?.receipt_url ?? null;
      } catch (receiptErr) {
        console.warn('[stripe-webhook] Could not retrieve charge receipt_url:', receiptErr);
      }
    }

    const { error: insertPayErr } = await supabaseAdmin.from('payments').insert({
      booking_id: bookingId,
      /*
      business_id: businessId || booking.business_id,
      */
      // Gene - Dec, 24, 2026: always record payment under the booking's canonical business_id
      business_id: booking.business_id,
      client_id: booking.client_id,
      stripe_checkout_session_id: session.id,
      stripe_payment_intent_id: typeof session.payment_intent === 'string' ? session.payment_intent : null,
      gross_amount: grossAmount,
      platform_fee: platformFee,
      net_amount: netAmount,
      currency: currencyCode,
      payment_type: paymentType,
      payment_status: 'succeeded',
      payment_method: 'stripe_card',
      receipt_url: receiptUrl,
    });

    if (insertPayErr) {
      if (insertPayErr.code === '23505') {
        console.log(`[stripe-webhook] Concurrent duplicate session ${session.id} ignored.`);
        return null;
      }
      console.error('[stripe-webhook] Failed to insert payment row:', insertPayErr);
      return new Response('Failed to record payment', { status: 500 });
    }

    // Record the payment even if the hold expired and cancelled the booking, then alert the owner
    if (booking.status === 'cancelled' || booking.status === 'rejected') {
      console.warn(`[stripe-webhook] Payment succeeded after booking ${bookingId} became ${booking.status}`);
      if (booking.businesses?.owner_id) {
        await supabaseAdmin.from('notifications').insert({
          user_id: booking.businesses.owner_id,
          business_id: booking.business_id,
          booking_id: bookingId,
          title: 'Payment Received on Cancelled Booking',
          body: `A card payment of ${currencyCode} ${grossAmount.toFixed(2)} cleared after booking #${bookingId.slice(0, 8).toUpperCase()} was marked ${booking.status}. Please refund or reinstate it.`,
          type: 'payment_after_cancellation',
        });
      }
      return null;
    }

    const totalPrice = Number(booking.total_price ?? grossAmount);
    const previousPaid = Number(booking.amount_paid ?? 0);
    const newAmountPaid = Number(Math.min(totalPrice, previousPaid + grossAmount).toFixed(2));
    const newAmountDue = Number(Math.max(0, totalPrice - newAmountPaid).toFixed(2));
    const newPaymentStatus = newAmountDue <= 0.009 ? 'paid_in_full' : 'deposit_paid';
    const requiresApproval = Boolean(booking.businesses?.settings?.requires_approval);
    const nextStatus = requiresApproval ? 'pending' : 'confirmed';

    const { error: updBkErr } = await supabaseAdmin
      .from('bookings')
      .update({
        status: nextStatus,
        payment_status: newPaymentStatus,
        amount_paid: newAmountPaid,
        amount_due: newAmountDue,
        hold_expires_at: null,
        payment_method: 'stripe_card',
        updated_at: new Date().toISOString(),
      })
      .eq('id', bookingId);

    if (updBkErr) {
      console.error('[stripe-webhook] Failed to update booking after payment:', updBkErr);
      return new Response('Failed to update booking', { status: 500 });
    }

    if (booking.client_id) {
      await supabaseAdmin.from('notifications').insert({
        user_id: booking.client_id,
        business_id: booking.business_id,
        booking_id: bookingId,
        title: nextStatus === 'confirmed' ? 'Payment Successful & Booking Confirmed' : 'Payment Received, Pending Approval',
        body: `Your payment of ${currencyCode} ${grossAmount.toFixed(2)} for ${booking.businesses?.name ?? 'your booking'} was received.`,
        type: 'payment_succeeded',
      });
    }
    return null;
  };

  try {
    switch (event.type) {
      case 'checkout.session.completed': {
        /*
        const session = event.data.object;
        const metadata = session.metadata ?? {};
        const bookingId = metadata.booking_id;
        const businessId = metadata.business_id;
        const paymentType = metadata.payment_type || 'full';

        if (!bookingId) {
          console.warn('[stripe-webhook] checkout.session.completed missing booking_id metadata');
          break;
        }

        // Idempotency guard: skip if this Stripe Checkout Session was already recorded
        const { data: existingPayment, error: lookupErr } = await supabaseAdmin
          .from('payments')
          .select('id')
          .eq('stripe_checkout_session_id', session.id)
          .maybeSingle();

        if (lookupErr) {
          console.error('[stripe-webhook] Payment idempotency lookup failed:', lookupErr);
          return new Response('Database lookup error', { status: 500 });
        }
        if (existingPayment) {
          console.log(`[stripe-webhook] Duplicate delivery ignored for session ${session.id}`);
          break;
        }

        const { data: booking, error: bkErr } = await supabaseAdmin
          .from('bookings')
          .select('*, businesses (name, owner_id, settings, platform_fee_percent, platform_fee_fixed)')
          .eq('id', bookingId)
          .single();

        if (bkErr || !booking) {
          console.error('[stripe-webhook] Booking fetch failed:', bkErr);
          return new Response('Booking not found', { status: 500 });
        }

        if (booking.status === 'cancelled' || booking.status === 'rejected') {
          console.warn(`[stripe-webhook] Ignoring payment webhook for ${booking.status} booking ${bookingId}`);
          break;
        }

        const currencyCode = (session.currency || booking.currency || 'usd').toUpperCase();
        const grossAmount = fromStripeMinorUnits(session.amount_total ?? 0, currencyCode);
        const feePercent = Number(booking.businesses?.platform_fee_percent ?? 2.5);
        const feeFixed = Number(booking.businesses?.platform_fee_fixed ?? 0.3);
        const platformFee = Number(((grossAmount * (feePercent / 100)) + feeFixed).toFixed(2));
        const netAmount = Number(Math.max(0, grossAmount - platformFee).toFixed(2));
        const totalPrice = Number(booking.total_price ?? grossAmount);
        const previousPaid = Number(booking.amount_paid ?? 0);
        const newAmountPaid = Number(Math.min(totalPrice, previousPaid + grossAmount).toFixed(2));
        const newAmountDue = Number(Math.max(0, totalPrice - newAmountPaid).toFixed(2));
        const newPaymentStatus = newAmountDue <= 0.009 ? 'paid_in_full' : 'deposit_paid';
        const requiresApproval = Boolean(booking.businesses?.settings?.requires_approval);
        const nextStatus = requiresApproval ? 'pending' : 'confirmed';

        let receiptUrl: string | null = null;
        if (typeof session.payment_intent === 'string' && session.payment_intent.length > 0) {
          try {
            const pi = await stripe.paymentIntents.retrieve(session.payment_intent, {
              expand: ['latest_charge'],
            });
            const latestCharge = pi.latest_charge as { receipt_url?: string } | null;
            receiptUrl = latestCharge?.receipt_url ?? null;
          } catch (receiptErr) {
            console.warn('[stripe-webhook] Could not retrieve charge receipt_url:', receiptErr);
          }
        }

        const { error: insertPayErr } = await supabaseAdmin.from('payments').insert({
          booking_id: bookingId,
          business_id: businessId || booking.business_id,
          client_id: booking.client_id,
          stripe_checkout_session_id: session.id,
          stripe_payment_intent_id: typeof session.payment_intent === 'string' ? session.payment_intent : null,
          gross_amount: grossAmount,
          platform_fee: platformFee,
          net_amount: netAmount,
          currency: currencyCode,
          payment_type: paymentType,
          payment_status: 'succeeded',
          payment_method: 'stripe_card',
          receipt_url: receiptUrl,
        });

        if (insertPayErr) {
          if (insertPayErr.code === '23505') {
            console.log(`[stripe-webhook] Concurrent duplicate session ${session.id} ignored.`);
            break;
          }
          console.error('[stripe-webhook] Failed to insert payment row:', insertPayErr);
          return new Response('Failed to record payment', { status: 500 });
        }

        const { error: updBkErr } = await supabaseAdmin
          .from('bookings')
          .update({
            status: nextStatus,
            payment_status: newPaymentStatus,
            amount_paid: newAmountPaid,
            amount_due: newAmountDue,
            hold_expires_at: null,
            payment_method: 'stripe_card',
            updated_at: new Date().toISOString(),
          })
          .eq('id', bookingId);

        if (updBkErr) {
          console.error('[stripe-webhook] Failed to update booking after payment:', updBkErr);
          return new Response('Failed to update booking', { status: 500 });
        }

        if (booking.client_id) {
          await supabaseAdmin.from('notifications').insert({
            user_id: booking.client_id,
            business_id: booking.business_id,
            booking_id: bookingId,
            title: nextStatus === 'confirmed' ? 'Payment Successful & Booking Confirmed' : 'Payment Received — Pending Approval',
            body: `Your payment of ${currencyCode} ${grossAmount.toFixed(2)} for ${booking.businesses?.name ?? 'your booking'} was received.`,
            type: 'payment_succeeded',
          });
        }
        */
        const session = event.data.object;
        if (session.payment_status !== 'paid') {
          console.log(`[stripe-webhook] Session ${session.id} not yet paid (${session.payment_status}); waiting for async_payment_succeeded.`);
          break;
        }
        const res = await settleCheckoutSession(session);
        if (res) return res;
        break;
      }

      case 'checkout.session.async_payment_succeeded': {
        const res = await settleCheckoutSession(event.data.object);
        if (res) return res;
        break;
      }

      // Gene - Dec, 23, 2026: reconcile refunds started from the Stripe Dashboard idempotently
      case 'charge.refunded': {
        const charge = event.data.object;
        const paymentIntentId = typeof charge.payment_intent === 'string' ? charge.payment_intent : null;
        if (!paymentIntentId) break;

        const { data: payment } = await supabaseAdmin
          .from('payments')
          .select('id, booking_id, business_id, gross_amount, currency, payment_status')
          .eq('stripe_payment_intent_id', paymentIntentId)
          .maybeSingle();

        if (!payment) break;

        const currencyCode = (charge.currency || payment.currency || 'usd').toUpperCase();
        const refundsList = Array.isArray(charge.refunds?.data) ? charge.refunds.data : [];
        let newlyRecordedTotal = 0;

        for (const refObj of refundsList) {
          const refId = typeof refObj?.id === 'string' ? refObj.id : null;
          if (!refId) continue;

          const { data: existingRef } = await supabaseAdmin
            .from('refunds')
            .select('id')
            .eq('stripe_refund_id', refId)
            .maybeSingle();

          if (existingRef) continue;

          const refAmount = fromStripeMinorUnits(Number(refObj.amount ?? 0), currencyCode);
          if (refAmount <= 0) continue;

          const { error: insErr } = await supabaseAdmin.from('refunds').insert({
            payment_id: payment.id,
            booking_id: payment.booking_id,
            stripe_refund_id: refId,
            amount: refAmount,
            reason: refObj.reason || 'requested_by_customer',
            status: refObj.status === 'failed' ? 'failed' : 'succeeded',
          });

          if (!insErr && refObj.status !== 'failed') {
            newlyRecordedTotal += refAmount;
          } else if (insErr && insErr.code !== '23505') {
            console.error('[stripe-webhook] Failed to insert reconciled refund:', insErr);
            return new Response('Failed to record refund', { status: 500 });
          }
        }

        if (newlyRecordedTotal > 0) {
          const totalRefunded = fromStripeMinorUnits(Number(charge.amount_refunded ?? 0), currencyCode);
          const grossAmount = Number(payment.gross_amount ?? 0);
          const isFull = totalRefunded >= grossAmount - 0.009;
          const nextPayStatus = isFull ? 'refunded' : 'partially_refunded';

          const { error: updPayErr } = await supabaseAdmin
            .from('payments')
            .update({ payment_status: nextPayStatus })
            .eq('id', payment.id);
          if (updPayErr) {
            console.error('[stripe-webhook] Failed to update payment on charge.refunded:', updPayErr);
            return new Response('Failed to update payment', { status: 500 });
          }

          const { data: booking } = await supabaseAdmin
            .from('bookings')
            .select('id, status, total_price, amount_paid')
            .eq('id', payment.booking_id)
            .maybeSingle();

          if (booking) {
            const nextPaid = Number(Math.max(0, Number(booking.amount_paid ?? 0) - newlyRecordedTotal).toFixed(2));
            const isClosed = booking.status === 'cancelled' || booking.status === 'rejected';
            const nextDue = isClosed
              ? 0
              : Number(Math.max(0, Number(booking.total_price ?? 0) - nextPaid).toFixed(2));
            const { error: updBkErr } = await supabaseAdmin
              .from('bookings')
              .update({
                payment_status: nextPayStatus,
                amount_paid: nextPaid,
                amount_due: nextDue,
                updated_at: new Date().toISOString(),
              })
              .eq('id', booking.id);
            if (updBkErr) {
              console.error('[stripe-webhook] Failed to update booking on charge.refunded:', updBkErr);
              return new Response('Failed to update booking', { status: 500 });
            }
          }
        }
        break;
      }

      case 'checkout.session.expired': {
        const session = event.data.object;
        const bookingId = session.metadata?.booking_id;
        if (bookingId) {
          const { error: expErr } = await supabaseAdmin
            .from('bookings')
            .update({
              status: 'cancelled',
              cancellation_reason: 'Payment session expired',
              updated_at: new Date().toISOString(),
            })
            .eq('id', bookingId)
            .eq('status', 'awaiting_payment');

          if (expErr) {
            console.error('[stripe-webhook] Failed to cancel expired booking:', expErr);
            return new Response('Failed to update expired booking', { status: 500 });
          }
        }
        break;
      }

      case 'account.updated': {
        const account = event.data.object;
        const { error: acctErr } = await supabaseAdmin
          .from('businesses')
          .update({
            stripe_charges_enabled: Boolean(account.charges_enabled),
          })
          .eq('stripe_account_id', account.id);

        if (acctErr) {
          console.error('[stripe-webhook] Failed to sync connected account:', acctErr);
          return new Response('Failed to sync account', { status: 500 });
        }
        break;
      }

      default:
        console.log(`[stripe-webhook] Unhandled event type: ${event.type}`);
    }

    return new Response(JSON.stringify({ received: true }), {
      headers: { 'Content-Type': 'application/json' },
      status: 200,
    });
  } catch (err) {
    console.error('[stripe-webhook] Processing error:', err);
    return new Response('Webhook processing failed', { status: 500 });
  }
});
