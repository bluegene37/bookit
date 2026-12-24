// Gene - Nov, 04, 2026: Supabase Edge Function managing Stripe Connect Express account onboarding & dashboard links
// Gene - Nov, 08, 2026: Hardened JWT authentication, business ownership verification, and redirect URL allowlist validation
// Gene - December, 2, 2026: Aligned 'login_link'/'dashboard' actions, removed wildcard subdomain trust, and enforced dynamic CORS
import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.43.0';
import {
  getCorsHeaders,
  getStripeClient,
  isAllowedRedirectUrl,
  getPublicAppUrl,
  // Gene - Dec, 23, 2026: safe JSON parser helper
  parseJsonBody,
  // Gene - Dec, 24, 2026: fail-closed env check helper
  getSupabaseAdminEnv,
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
        JSON.stringify({ error: 'Unauthorized: Authentication required for Stripe Connect onboarding.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 401 },
      );
    }

    /*
    const { business_id, action = 'onboard', return_url, refresh_url } = await req.json();
    */
    // Gene - Dec, 23, 2026: return 400 on malformed JSON body
    const parsedBody = await parseJsonBody(req);
    if (!parsedBody.ok) {
      return new Response(
        JSON.stringify({ error: 'Invalid JSON request body.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }
    const business_id = typeof parsedBody.data.business_id === 'string' ? parsedBody.data.business_id : undefined;
    const action = typeof parsedBody.data.action === 'string' ? parsedBody.data.action : 'onboard';
    const return_url = typeof parsedBody.data.return_url === 'string' ? parsedBody.data.return_url : undefined;
    const refresh_url = typeof parsedBody.data.refresh_url === 'string' ? parsedBody.data.refresh_url : undefined;

    if (!business_id) {
      return new Response(
        JSON.stringify({ error: 'business_id is required.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    // Gene - Dec, 24, 2026: allow only expected Stripe Connect actions
    if (!['onboard', 'login_link', 'dashboard'].includes(action)) {
      return new Response(
        JSON.stringify({ error: 'Invalid action.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }

    if (return_url && !isAllowedRedirectUrl(return_url)) {
      return new Response(
        JSON.stringify({ error: 'Invalid return_url: Redirect destination is not permitted.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 400 },
      );
    }
    if (refresh_url && !isAllowedRedirectUrl(refresh_url)) {
      return new Response(
        JSON.stringify({ error: 'Invalid refresh_url: Redirect destination is not permitted.' }),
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
        JSON.stringify({ error: 'Stripe Connect service is not configured.' }),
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

    const { data: business, error: bizError } = await supabaseAdmin
      .from('businesses')
      .select('id, name, owner_id, contact_email, stripe_account_id')
      .eq('id', business_id)
      .single();

    if (bizError || !business) {
      return new Response(
        JSON.stringify({ error: 'Business not found.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 404 },
      );
    }

    const { data: callerProfile } = await supabaseAdmin
      .from('profiles')
      .select('role')
      .eq('id', user.id)
      .maybeSingle();

    if (business.owner_id !== user.id && callerProfile?.role !== 'admin') {
      return new Response(
        JSON.stringify({ error: 'Forbidden: Only the business owner can manage Stripe Connect.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 403 },
      );
    }

    const stripeKey = Deno.env.get('STRIPE_SECRET_KEY');
    if (!stripeKey) {
      return new Response(
        JSON.stringify({ error: 'Stripe Connect is not configured on this server.' }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 503 },
      );
    }

    const stripe = getStripeClient();
    let stripeAccountId = business.stripe_account_id;

    if (!stripeAccountId) {
      /*
      const account = await stripe.accounts.create({
        type: 'express',
        email: business.contact_email || user.email || undefined,
        capabilities: {
          card_payments: { requested: true },
          transfers: { requested: true },
        },
        business_profile: {
          name: business.name,
        },
      });
      */
      // Gene - Dec, 23, 2026: pass idempotency key so double-clicks don't create duplicate Express accounts
      const account = await stripe.accounts.create(
        {
          type: 'express',
          email: business.contact_email || user.email || undefined,
          capabilities: {
            card_payments: { requested: true },
            transfers: { requested: true },
          },
          business_profile: {
            name: business.name,
          },
        },
        { idempotencyKey: `connect_acct_${business.id}` },
      );
      stripeAccountId = account.id;

      const { error: saveErr } = await supabaseAdmin
        .from('businesses')
        .update({ stripe_account_id: stripeAccountId })
        .eq('id', business_id);

      if (saveErr) {
        console.error('[connect-onboarding] Failed to persist stripe_account_id:', saveErr);
        return new Response(
          JSON.stringify({ error: 'Failed to save Stripe Connect account.' }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
        );
      }
    }

    if (action === 'login_link' || action === 'dashboard') {
      /*
      const loginLink = await stripe.accounts.createLoginLink(stripeAccountId);
      return new Response(
        JSON.stringify({ url: loginLink.url, stripe_account_id: stripeAccountId }),
        { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
      );
      */
      // Gene - Dec, 23, 2026: check onboarding completion before requesting Express login link
      try {
        const accountInfo = await stripe.accounts.retrieve(stripeAccountId);
        if (!accountInfo.details_submitted) {
          return new Response(
            JSON.stringify({ error: 'Please complete Stripe Connect onboarding before opening the Express dashboard.' }),
            { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
          );
        }
        const loginLink = await stripe.accounts.createLoginLink(stripeAccountId);
        return new Response(
          JSON.stringify({ url: loginLink.url, stripe_account_id: stripeAccountId }),
          { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
        );
      } catch (loginErr) {
        const msg = loginErr instanceof Error ? loginErr.message.toLowerCase() : '';
        if (msg.includes('onboarding') || msg.includes('not completed')) {
          return new Response(
            JSON.stringify({ error: 'Please complete Stripe Connect onboarding before opening the Express dashboard.' }),
            { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 409 },
          );
        }
        throw loginErr;
      }
    }

    const defaultAdminUrl = `${getPublicAppUrl()}/admin`;
    const accountLink = await stripe.accountLinks.create({
      account: stripeAccountId,
      refresh_url: refresh_url || `${defaultAdminUrl}?stripe_refresh=true`,
      return_url: return_url || `${defaultAdminUrl}?stripe_connected=true`,
      type: 'account_onboarding',
    });

    return new Response(
      JSON.stringify({
        url: accountLink.url,
        stripe_account_id: stripeAccountId,
      }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 200 },
    );
  } catch (err) {
    console.error('[connect-onboarding] Error:', err);
    return new Response(
      JSON.stringify({ error: 'Unable to create Stripe Connect link.' }),
      { headers: { ...responseCors, 'Content-Type': 'application/json' }, status: 500 },
    );
  }
});
