-- Gene - Dec, 3, 2026: align payments columns, sync legacy/v2 payment fields, fix deposit calculation in submit_manual_payment, and clamp travel_fee on insert

-- 1. Ensure payments supports walk-in POS rows (nullable client_id) and all v2 columns
ALTER TABLE public.payments ALTER COLUMN client_id DROP NOT NULL;
ALTER TABLE public.payments
    ADD COLUMN IF NOT EXISTS stripe_checkout_session_id TEXT,
    ADD COLUMN IF NOT EXISTS platform_fee NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    ADD COLUMN IF NOT EXISTS payment_type TEXT NOT NULL DEFAULT 'full',
    ADD COLUMN IF NOT EXISTS payment_reference TEXT,
    ADD COLUMN IF NOT EXISTS payment_sender TEXT;

-- Backfill mirrored columns on existing payment rows
UPDATE public.payments
SET stripe_checkout_session_id = COALESCE(stripe_checkout_session_id, stripe_session_id),
    stripe_session_id = COALESCE(stripe_session_id, stripe_checkout_session_id),
    platform_fee = CASE WHEN platform_fee = 0 AND application_fee_amount > 0 THEN application_fee_amount ELSE platform_fee END,
    application_fee_amount = CASE WHEN application_fee_amount = 0 AND platform_fee > 0 THEN platform_fee ELSE application_fee_amount END,
    payment_reference = COALESCE(payment_reference, reference_number),
    reference_number = COALESCE(reference_number, payment_reference),
    payment_sender = COALESCE(payment_sender, sender_account),
    sender_account = COALESCE(sender_account, payment_sender);

CREATE UNIQUE INDEX IF NOT EXISTS idx_payments_unique_stripe_session
    ON public.payments (stripe_checkout_session_id)
    WHERE stripe_checkout_session_id IS NOT NULL;

-- 2. Keep v1 and v2 payment column names synced on insert and update
CREATE OR REPLACE FUNCTION public.sync_payment_column_aliases()
RETURNS TRIGGER AS $$
BEGIN
    NEW.stripe_checkout_session_id := COALESCE(NEW.stripe_checkout_session_id, NEW.stripe_session_id);
    NEW.stripe_session_id := COALESCE(NEW.stripe_session_id, NEW.stripe_checkout_session_id);
    NEW.payment_reference := COALESCE(NEW.payment_reference, NEW.reference_number);
    NEW.reference_number := COALESCE(NEW.reference_number, NEW.payment_reference);
    NEW.payment_sender := COALESCE(NEW.payment_sender, NEW.sender_account);
    NEW.sender_account := COALESCE(NEW.sender_account, NEW.payment_sender);

    IF COALESCE(NEW.platform_fee, 0) > 0 AND COALESCE(NEW.application_fee_amount, 0) = 0 THEN
        NEW.application_fee_amount := NEW.platform_fee;
    ELSIF COALESCE(NEW.application_fee_amount, 0) > 0 AND COALESCE(NEW.platform_fee, 0) = 0 THEN
        NEW.platform_fee := NEW.application_fee_amount;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_sync_payment_column_aliases ON public.payments;
CREATE TRIGGER trg_sync_payment_column_aliases
    BEFORE INSERT OR UPDATE ON public.payments
    FOR EACH ROW EXECUTE FUNCTION public.sync_payment_column_aliases();

-- 3. Drop stale 4-argument RPC overloads so PostgREST never hits PGRST203 ambiguity
DROP FUNCTION IF EXISTS public.get_available_slots(UUID, DATE, INT, UUID);
DROP FUNCTION IF EXISTS public.submit_manual_payment(UUID, TEXT, TEXT, TEXT);

-- 4. Compute service deposit amount when p_amount is omitted in submit_manual_payment
CREATE OR REPLACE FUNCTION public.submit_manual_payment(
    p_booking_id UUID,
    p_payment_method TEXT,
    p_payment_reference TEXT,
    p_payment_sender TEXT DEFAULT NULL,
    p_amount NUMERIC DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_service public.services;
    v_clean_ref TEXT;
    v_total NUMERIC(10, 2);
    v_policy_due NUMERIC(10, 2);
    v_pay_amount NUMERIC(10, 2);
BEGIN
    IF p_payment_method NOT IN ('gcash', 'maya', 'bank_transfer') THEN
        RAISE EXCEPTION 'Invalid manual payment method: %', p_payment_method;
    END IF;

    v_clean_ref := trim(COALESCE(p_payment_reference, ''));
    IF length(v_clean_ref) < 4 THEN
        RAISE EXCEPTION 'A valid payment reference number is required.';
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected', 'completed', 'no_show') THEN
        RAISE EXCEPTION 'Cannot submit payment for a % booking.', v_booking.status;
    END IF;

    IF v_booking.payment_status IN ('paid_in_full', 'refunded') THEN
        RAISE EXCEPTION 'Booking is already paid or refunded.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (v_booking.client_id IS DISTINCT FROM auth.uid() AND v_business.owner_id IS DISTINCT FROM auth.uid()) THEN
            RAISE EXCEPTION 'Forbidden: You cannot submit payment for this booking.';
        END IF;
    END IF;

    v_total := GREATEST(0.01, COALESCE(v_booking.total_price, 0.01));
    v_policy_due := GREATEST(0.01, COALESCE(v_booking.amount_due, v_total));

    IF p_amount IS NULL AND v_booking.service_id IS NOT NULL AND COALESCE(v_booking.amount_paid, 0) = 0 THEN
        SELECT * INTO v_service FROM public.services WHERE id = v_booking.service_id;
        IF FOUND AND v_service.payment_policy IN ('deposit', 'deposit_required') THEN
            IF v_service.deposit_type = 'percentage' THEN
                v_policy_due := ROUND((v_total * (COALESCE(v_service.deposit_amount, 20) / 100.0))::numeric, 2);
            ELSE
                v_policy_due := LEAST(v_total, GREATEST(0.01, COALESCE(v_service.deposit_amount, v_total)));
            END IF;
        END IF;
    END IF;

    v_pay_amount := GREATEST(0.01, LEAST(COALESCE(p_amount, v_policy_due), v_total));

    UPDATE public.bookings
    SET payment_method = p_payment_method,
        payment_reference = v_clean_ref,
        payment_sender = NULLIF(trim(COALESCE(p_payment_sender, '')), ''),
        payment_status = 'pending_verification',
        status = 'pending',
        hold_expires_at = now() + interval '24 hours',
        updated_at = now()
    WHERE id = p_booking_id
    RETURNING * INTO v_booking;

    INSERT INTO public.payments (
        booking_id, business_id, client_id, gross_amount, platform_fee, net_amount,
        currency, payment_type, payment_status, payment_method, payment_reference, payment_sender
    ) VALUES (
        v_booking.id,
        v_booking.business_id,
        v_booking.client_id,
        v_pay_amount,
        0.00,
        v_pay_amount,
        COALESCE(v_booking.currency, 'PHP'),
        CASE WHEN v_pay_amount < COALESCE(v_booking.total_price, v_pay_amount) THEN 'deposit' ELSE 'full' END,
        'pending',
        p_payment_method,
        v_clean_ref,
        NULLIF(trim(COALESCE(p_payment_sender, '')), '')
    );

    IF v_business.owner_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_business.owner_id,
            v_booking.business_id,
            v_booking.id,
            'Manual Payment Verification Required',
            upper(p_payment_method) || ' Ref #' || v_clean_ref || ' submitted for booking #' || upper(left(v_booking.id::text, 8)) || '. Verify before dispatch.',
            'payment_verification_required'
        );
    END IF;

    RETURN jsonb_build_object(
        'booking_id', v_booking.id,
        'status', v_booking.status,
        'payment_status', v_booking.payment_status,
        'payment_reference', v_booking.payment_reference
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT, NUMERIC) FROM anon;
GRANT EXECUTE ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT, NUMERIC) TO authenticated, service_role;

-- 5. Zero out travel_fee for in_venue bookings and cap to max_travel_fee on direct client inserts
CREATE OR REPLACE FUNCTION public.enforce_booking_insert_integrity()
RETURNS TRIGGER AS $$
DECLARE
    v_business public.businesses;
    v_service public.services;
    v_is_owner_or_staff BOOLEAN := false;
    v_nights INTEGER := 1;
    v_expected_base NUMERIC(10, 2) := 0.00;
    v_travel_fee NUMERIC(10, 2) := 0.00;
    v_max_travel_fee NUMERIC(10, 2) := 350.00;
    v_expected_total NUMERIC(10, 2) := 0.00;
    v_requires_approval BOOLEAN := false;
BEGIN
    UPDATE public.bookings
    SET status = 'cancelled',
        cancellation_reason = COALESCE(cancellation_reason, 'Payment hold expired automatically'),
        updated_at = now()
    WHERE business_id = NEW.business_id
      AND status = 'awaiting_payment'
      AND hold_expires_at IS NOT NULL
      AND hold_expires_at <= now();

    IF auth.role() NOT IN ('anon', 'authenticated') THEN
        RETURN NEW;
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = NEW.business_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Business not found.';
    END IF;

    SELECT (
        v_business.owner_id = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = NEW.business_id
              AND bs.user_id = auth.uid()
              AND bs.is_active = true
        )
        OR EXISTS (
            SELECT 1 FROM public.profiles p
            WHERE p.id = auth.uid() AND p.role = 'admin'
        )
    ) INTO v_is_owner_or_staff;

    IF NOT v_is_owner_or_staff THEN
        IF NEW.client_id IS DISTINCT FROM auth.uid() THEN
            RAISE EXCEPTION 'Forbidden: client_id must match authenticated user.';
        END IF;

        IF NEW.service_id IS NOT NULL THEN
            SELECT * INTO v_service
            FROM public.services
            WHERE id = NEW.service_id AND business_id = NEW.business_id;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'Invalid service for this business.';
            END IF;

            IF NEW.booking_model = 'date_range' AND NEW.date_from IS NOT NULL AND NEW.date_to IS NOT NULL THEN
                v_nights := GREATEST(1, (NEW.date_to - NEW.date_from));
                v_expected_base := ROUND((v_service.price * v_nights)::numeric, 2);
            ELSE
                v_expected_base := COALESCE(v_service.price, 0.00);
            END IF;
        ELSE
            v_expected_base := GREATEST(0.00, COALESCE(NEW.total_price, 0.00));
        END IF;

        IF COALESCE(NEW.fulfillment_type, 'in_venue') = 'home_service' THEN
            v_max_travel_fee := GREATEST(0.00, COALESCE((v_business.service_area->>'max_travel_fee')::numeric, 350.00));
            v_travel_fee := LEAST(v_max_travel_fee, GREATEST(0.00, COALESCE(NEW.travel_fee, 0.00)));
        ELSE
            v_travel_fee := 0.00;
        END IF;

        v_expected_total := ROUND((v_expected_base + v_travel_fee)::numeric, 2);
        v_requires_approval := COALESCE((v_business.settings->>'requires_approval')::boolean, false);

        NEW.total_price := v_expected_total;
        NEW.travel_fee := v_travel_fee;
        NEW.amount_paid := 0.00;
        NEW.amount_due := v_expected_total;
        NEW.payment_status := 'unpaid';
        NEW.currency := COALESCE(NULLIF(trim(COALESCE(v_business.settings->>'currency', '')), ''), 'USD');

        IF v_service.id IS NOT NULL AND v_service.payment_policy IN ('full_upfront', 'deposit', 'deposit_required') AND v_expected_total > 0 THEN
            NEW.status := 'awaiting_payment';
            NEW.hold_expires_at := COALESCE(NEW.hold_expires_at, now() + interval '15 minutes');
        ELSIF v_requires_approval THEN
            NEW.status := 'pending';
            NEW.hold_expires_at := NULL;
        ELSE
            NEW.status := 'confirmed';
            NEW.hold_expires_at := NULL;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;
