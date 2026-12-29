// Gene - Nov, 05, 2026: Supabase Edge Function dispatching automated 24-hour and 2-hour appointment reminders
// Gene - Nov, 08, 2026: Hardened endpoint with CRON_SECRET / authenticated admin authorization guard
// Gene - December, 2, 2026: Scoped owner triggers to own business_id, added real Resend/Twilio delivery, business-timezone formatting, atomic claim, and dynamic responseCors
import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.43.0';
// Gene - Dec, 23, 2026: import timingSafeEqual for constant-time secret checks
// Gene - Dec, 24, 2026: import getSupabaseAdminEnv to fail closed when env vars are missing
// Gene - Dec, 29, 2026: import unwrapRelation to handle joined relation types in Deno check
// import { getCorsHeaders, getPublicAppUrl, timingSafeEqual, getSupabaseAdminEnv } from '../_shared/stripe.ts';
import { getCorsHeaders, getPublicAppUrl, timingSafeEqual, getSupabaseAdminEnv, unwrapRelation } from '../_shared/stripe.ts';

/*
async function sendResendEmail(to: string, subject: string, html: string): Promise<boolean> {
  const apiKey = Deno.env.get('RESEND_API_KEY')?.trim();
  if (!apiKey) return false;
  const from = Deno.env.get('RESEND_FROM_EMAIL')?.trim() || 'BookIt Reminders <reminders@bookit.genexis.dev>';
  const res = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ from, to: [to], subject, html }),
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) {
    console.warn(`[dispatch-reminders] Resend failed with status ${res.status}`);
  }
  return res.ok;
}

async function sendTwilioSms(to: string, body: string): Promise<boolean> {
  const sid = Deno.env.get('TWILIO_ACCOUNT_SID')?.trim();
  const authToken = Deno.env.get('TWILIO_AUTH_TOKEN')?.trim();
  const from = Deno.env.get('TWILIO_FROM_NUMBER')?.trim();
  if (!sid || !authToken || !from) return false;

  const credentials = btoa(`${sid}:${authToken}`);
  const params = new URLSearchParams({ To: to, From: from, Body: body });
  const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
    method: 'POST',
    headers: {
      Authorization: `Basic ${credentials}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: params.toString(),
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) {
    console.warn(`[dispatch-reminders] Twilio failed with status ${res.status}`);
  }
  return res.ok;
}
*/
// Gene - Dec, 23, 2026: catch fetch errors and timeouts per recipient so one failure does not abort the batch
async function sendResendEmail(to: string, subject: string, html: string): Promise<boolean> {
  const apiKey = Deno.env.get('RESEND_API_KEY')?.trim();
  if (!apiKey) return false;
  const from = Deno.env.get('RESEND_FROM_EMAIL')?.trim() || 'BookIt Reminders <reminders@bookit.genexis.dev>';
  try {
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ from, to: [to], subject, html }),
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) {
      console.warn(`[dispatch-reminders] Resend failed with status ${res.status}`);
    }
    return res.ok;
  } catch (err) {
    console.warn('[dispatch-reminders] Resend request error:', err);
    return false;
  }
}

async function sendTwilioSms(to: string, body: string): Promise<boolean> {
  const sid = Deno.env.get('TWILIO_ACCOUNT_SID')?.trim();
  const authToken = Deno.env.get('TWILIO_AUTH_TOKEN')?.trim();
  const from = Deno.env.get('TWILIO_FROM_NUMBER')?.trim();
  if (!sid || !authToken || !from) return false;

  const credentials = btoa(`${sid}:${authToken}`);
  const params = new URLSearchParams({ To: to, From: from, Body: body });
  try {
    const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
      method: 'POST',
      headers: {
        Authorization: `Basic ${credentials}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: params.toString(),
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) {
      console.warn(`[dispatch-reminders] Twilio failed with status ${res.status}`);
    }
    return res.ok;
  } catch (err) {
    console.warn('[dispatch-reminders] Twilio request error:', err);
    return false;
  }
}

function formatInTimezone(isoString: string, timeZone: string): string {
  try {
    return new Intl.DateTimeFormat('en-US', {
      timeZone,
      weekday: 'short',
      month: 'short',
      day: 'numeric',
      hour: 'numeric',
      minute: '2-digit',
    }).format(new Date(isoString));
  } catch {
    return new Date(isoString).toUTCString();
  }
}

// Gene - Dec, 3, 2026: escape user-supplied names before embedding them in reminder HTML emails
function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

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
    /*
    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    */
    // Gene - Dec, 24, 2026: fail closed if Supabase admin env vars are missing
    let adminEnv: { url: string; serviceRoleKey: string };
    try {
      adminEnv = getSupabaseAdminEnv();
    } catch {
      return new Response(
        JSON.stringify({ error: 'Reminder service is not configured.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 503 },
      );
    }
    const supabaseUrl = adminEnv.url;
    const serviceRoleKey = adminEnv.serviceRoleKey;
    const cronSecret = Deno.env.get('CRON_SECRET') ?? '';

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey);

    const authHeader = req.headers.get('Authorization') ?? '';
    const cronHeader = req.headers.get('x-cron-secret') ?? '';
    const bearerToken = authHeader.startsWith('Bearer ') ? authHeader.replace('Bearer ', '').trim() : '';

    let isGlobalAuthorized = false;
    let scopedBusinessIds: string[] | null = null;

    /*
    if (cronSecret && (cronHeader === cronSecret || bearerToken === cronSecret)) {
      isGlobalAuthorized = true;
    } else if (serviceRoleKey && bearerToken === serviceRoleKey) {
      isGlobalAuthorized = true;
    } else if (bearerToken) {
    */
    // Gene - Dec, 23, 2026: compare secrets in constant time
    if (
      cronSecret &&
      ((cronHeader && timingSafeEqual(cronHeader, cronSecret)) ||
        (bearerToken && timingSafeEqual(bearerToken, cronSecret)))
    ) {
      isGlobalAuthorized = true;
    } else if (serviceRoleKey && bearerToken && timingSafeEqual(bearerToken, serviceRoleKey)) {
      isGlobalAuthorized = true;
    } else if (bearerToken) {
      const { data: { user }, error: authErr } = await supabaseAdmin.auth.getUser(bearerToken);
      if (!authErr && user) {
        const { data: profile } = await supabaseAdmin
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .single();

        if (profile?.role === 'admin') {
          isGlobalAuthorized = true;
        } else if (profile?.role === 'business_owner') {
          // Scope business owners strictly to their own businesses (#21)
          const { data: owned } = await supabaseAdmin
            .from('businesses')
            .select('id')
            .eq('owner_id', user.id);
          scopedBusinessIds = (owned ?? []).map((b: { id: string }) => b.id);
        }
      }
    }

    if (!isGlobalAuthorized && (!scopedBusinessIds || scopedBusinessIds.length === 0)) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized: CRON_SECRET or authenticated business owner/admin token required.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 401 },
      );
    }

    const now = new Date();
    const in24Hours = new Date(now.getTime() + 24 * 60 * 60 * 1000);
    const in2Hours = new Date(now.getTime() + 2 * 60 * 60 * 1000);
    const appBaseUrl = getPublicAppUrl();

    /*
    // First expire any stale payment holds automatically
    const { error: expireErr } = await supabaseAdmin.rpc('expire_stale_payment_holds');
    if (expireErr) {
      console.warn('[dispatch-reminders] expire_stale_payment_holds failed:', expireErr);
    }
    */
    // Gene - Dec, 24, 2026: only run global hold expiry on cron or platform admin calls
    if (isGlobalAuthorized) {
      const { error: expireErr } = await supabaseAdmin.rpc('expire_stale_payment_holds');
      if (expireErr) {
        console.warn('[dispatch-reminders] expire_stale_payment_holds failed:', expireErr);
      }
    }

    let query24 = supabaseAdmin
      .from('bookings')
      .select(`
        id, start_time, business_id, client_id,
        businesses (name, address, settings),
        services (name),
        profiles:client_id (full_name, email, phone)
      `)
      .eq('status', 'confirmed')
      .is('reminder_24h_sent', null)
      /*
      .gte('start_time', now.toISOString())
      .lte('start_time', in24Hours.toISOString());
      */
      // Gene - Dec, 23, 2026: skip bookings already inside the 2h window and cap batch size
      .gt('start_time', in2Hours.toISOString())
      .lte('start_time', in24Hours.toISOString())
      .limit(200);

    if (scopedBusinessIds) {
      query24 = query24.in('business_id', scopedBusinessIds);
    }

    const { data: upcoming24h, error: err24 } = await query24;
    if (err24) throw err24;

    let query2 = supabaseAdmin
      .from('bookings')
      .select(`
        id, start_time, business_id, client_id,
        businesses (name, address, settings),
        services (name),
        profiles:client_id (full_name, email, phone)
      `)
      .eq('status', 'confirmed')
      .is('reminder_2h_sent', null)
      .gte('start_time', now.toISOString())
      .lte('start_time', in2Hours.toISOString())
      .limit(200);

    if (scopedBusinessIds) {
      query2 = query2.in('business_id', scopedBusinessIds);
    }

    const { data: upcoming2h, error: err2 } = await query2;
    if (err2) throw err2;

    /*
    const dispatched = {
      reminders_24h: 0,
      reminders_2h: 0,
      emails_sent: 0,
      sms_sent: 0,
    };
    */
    // Gene - Dec, 25, 2026: include expired waitlist offer sweep counters
    const dispatched = {
      reminders_24h: 0,
      reminders_2h: 0,
      emails_sent: 0,
      sms_sent: 0,
      waitlist_expired: 0,
      waitlist_cascaded: 0,
    };

    for (const booking of upcoming24h ?? []) {
      // Atomic idempotency claim before sending
      const { data: claimed } = await supabaseAdmin
        .from('bookings')
        .update({ reminder_24h_sent: now.toISOString() })
        .eq('id', booking.id)
        .is('reminder_24h_sent', null)
        .select('id');

      if (!claimed || claimed.length === 0) continue;

      // Gene - Dec, 29, 2026: unwrap joined relations so Deno type-checking matches runtime objects
      const business = unwrapRelation(booking.businesses);
      const service = unwrapRelation(booking.services);
      const profile = unwrapRelation(booking.profiles);

      // const tz = booking.businesses?.settings?.timezone || 'Asia/Manila';
      const tz = business?.settings?.timezone || 'Asia/Manila';
      const formattedTime = formatInTimezone(booking.start_time, tz);
      // const bizName = booking.businesses?.name ?? 'Your Provider';
      // const srvName = booking.services?.name ?? 'Appointment';
      const bizName = business?.name ?? 'Your Provider';
      const srvName = service?.name ?? 'Appointment';
      const rescheduleUrl = `${appBaseUrl}/my-bookings?reschedule=${booking.id}`;

      if (booking.client_id) {
        await supabaseAdmin.from('notifications').insert({
          user_id: booking.client_id,
          business_id: booking.business_id,
          booking_id: booking.id,
          title: `Reminder: ${srvName} tomorrow`,
          body: `Your booking at ${bizName} is scheduled for ${formattedTime}.`,
          type: 'reminder_24h',
        });
      }

      /*
      if (booking.profiles?.email) {
        const sent = await sendResendEmail(
          booking.profiles.email,
          `Reminder: ${srvName} at ${bizName}`,
          `<p>Hi ${booking.profiles.full_name ?? 'there'},</p><p>Your booking for <strong>${srvName}</strong> at <strong>${bizName}</strong> is scheduled for <strong>${formattedTime}</strong>.</p><p><a href="${rescheduleUrl}">Manage or reschedule your booking</a></p>`,
        );
        if (sent) dispatched.emails_sent++;
      }
      */
      // Gene - Dec, 3, 2026: escape dynamic fields in HTML body to block HTML injection
      // Gene - Dec, 29, 2026: read email and full_name from unwrapped profile relation
      // if (booking.profiles?.email) {
      //   const safeClient = escapeHtml(booking.profiles.full_name ?? 'there');
      if (profile?.email) {
        const safeClient = escapeHtml(profile.full_name ?? 'there');
        const safeSrv = escapeHtml(srvName);
        const safeBiz = escapeHtml(bizName);
        const safeTime = escapeHtml(formattedTime);
        const safeUrl = encodeURI(rescheduleUrl);
        /*
        const sent = await sendResendEmail(
          booking.profiles.email,
          `Reminder: ${srvName} at ${bizName}`,
          `<p>Hi ${safeClient},</p><p>Your booking for <strong>${safeSrv}</strong> with <strong>${safeBiz}</strong> is scheduled for <strong>${safeTime}</strong>.</p><p><a href="${safeUrl}">Manage or reschedule your booking</a></p>`,
        );
        */
        // Gene - Dec, 24, 2026: strip CR/LF from email subject header values
        const cleanSubjectSrv = srvName.replace(/[\r\n]+/g, ' ').trim();
        const cleanSubjectBiz = bizName.replace(/[\r\n]+/g, ' ').trim();
        // const sent = await sendResendEmail(
        //   booking.profiles.email,
        const sent = await sendResendEmail(
          profile.email,
          `Reminder: ${cleanSubjectSrv} at ${cleanSubjectBiz}`,
          `<p>Hi ${safeClient},</p><p>Your booking for <strong>${safeSrv}</strong> with <strong>${safeBiz}</strong> is scheduled for <strong>${safeTime}</strong>.</p><p><a href="${safeUrl}">Manage or reschedule your booking</a></p>`,
        );
        if (sent) dispatched.emails_sent++;
      }

      dispatched.reminders_24h++;
    }

    for (const booking of upcoming2h ?? []) {
      const { data: claimed } = await supabaseAdmin
        .from('bookings')
        .update({ reminder_2h_sent: now.toISOString() })
        .eq('id', booking.id)
        .is('reminder_2h_sent', null)
        .select('id');

      if (!claimed || claimed.length === 0) continue;

      // Gene - Dec, 29, 2026: unwrap joined relations so Deno type-checking matches runtime objects
      const business = unwrapRelation(booking.businesses);
      const service = unwrapRelation(booking.services);
      const profile = unwrapRelation(booking.profiles);

      // const tz = booking.businesses?.settings?.timezone || 'Asia/Manila';
      const tz = business?.settings?.timezone || 'Asia/Manila';
      const formattedTime = formatInTimezone(booking.start_time, tz);
      // const bizName = booking.businesses?.name ?? 'Your Provider';
      // const srvName = booking.services?.name ?? 'Appointment';
      const bizName = business?.name ?? 'Your Provider';
      const srvName = service?.name ?? 'Appointment';

      if (booking.client_id) {
        await supabaseAdmin.from('notifications').insert({
          user_id: booking.client_id,
          business_id: booking.business_id,
          booking_id: booking.id,
          title: `Starting Soon: ${srvName}`,
          body: `Your booking at ${bizName} starts at ${formattedTime}.`,
          type: 'reminder_2h',
        });
      }

      /*
      if (booking.profiles?.phone) {
        const sent = await sendTwilioSms(
          booking.profiles.phone,
          `BookIt Reminder: Your ${srvName} at ${bizName} starts at ${formattedTime}.`,
        );
        if (sent) dispatched.sms_sent++;
      }
      */
      // Gene - Dec, 24, 2026: skip malformed phone numbers before calling Twilio
      // Gene - Dec, 29, 2026: read phone from unwrapped profile relation
      // const phoneRaw = typeof booking.profiles?.phone === 'string' ? booking.profiles.phone.trim() : '';
      const phoneRaw = typeof profile?.phone === 'string' ? profile.phone.trim() : '';
      if (phoneRaw && /^\+?[0-9()\-\s]{7,20}$/.test(phoneRaw)) {
        const sent = await sendTwilioSms(
          phoneRaw,
          `BookIt Reminder: Your ${srvName} at ${bizName} starts at ${formattedTime}.`,
        );
        if (sent) dispatched.sms_sent++;
      }

      dispatched.reminders_2h++;
    }

    // Gene - Dec, 25, 2026: sweep expired 30-min waitlist offers and cascade each slot to the next waiting client
    let expiredWaitlistQuery = supabaseAdmin
      .from('waitlist_entries')
      .select('id, business_id, staff_id, offered_slot_start, offered_slot_end')
      .eq('status', 'offered')
      .lte('offer_expires_at', now.toISOString())
      .limit(100);

    if (scopedBusinessIds) {
      expiredWaitlistQuery = expiredWaitlistQuery.in('business_id', scopedBusinessIds);
    }

    const { data: expiredOffers } = await expiredWaitlistQuery;
    for (const offer of expiredOffers ?? []) {
      const { data: expiredRows } = await supabaseAdmin
        .from('waitlist_entries')
        .update({ status: 'expired', updated_at: now.toISOString() })
        .eq('id', offer.id)
        .eq('status', 'offered')
        .select('id');

      if (!expiredRows || expiredRows.length === 0) continue;
      dispatched.waitlist_expired++;

      if (offer.offered_slot_start && offer.offered_slot_end) {
        const { data: nextId } = await supabaseAdmin.rpc('offer_next_waitlist_slot', {
          p_business_id: offer.business_id,
          p_slot_start: offer.offered_slot_start,
          p_slot_end: offer.offered_slot_end,
          p_staff_id: offer.staff_id ?? null,
        });
        if (nextId) {
          dispatched.waitlist_cascaded++;
        }
      }
    }

    return new Response(
      JSON.stringify({ ok: true, timestamp: now.toISOString(), dispatched }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
    );
  } catch (err) {
    console.error('[dispatch-reminders] Error:', err);
    return new Response(
      JSON.stringify({ error: 'Unable to dispatch reminders.' }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
    );
  }
});
