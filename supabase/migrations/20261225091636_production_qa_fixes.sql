-- Gene - Dec, 25, 2026: fail closed on disabled manual payment methods in submit_manual_payment and allow participant UPDATE on booking-evidence storage objects

-- 1. Enforce explicit opt-in for GCash, Maya, and Bank Transfer inside submit_manual_payment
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
    v_enabled_key TEXT;
    v_method_enabled BOOLEAN := false;
    v_total NUMERIC(10, 2);
    v_remaining_due NUMERIC(10, 2);
    v_policy_due NUMERIC(10, 2);
    v_pay_amount NUMERIC(10, 2);
    v_existing_pending_id UUID;
    v_is_owner_or_admin BOOLEAN := false;
    v_caller UUID;
BEGIN
    IF p_payment_method NOT IN ('gcash', 'maya', 'bank_transfer') THEN
        RAISE EXCEPTION 'Invalid manual payment method: %', p_payment_method;
    END IF;

    v_clean_ref := trim(COALESCE(p_payment_reference, ''));
    IF length(v_clean_ref) < 4 OR length(v_clean_ref) > 120 THEN
        RAISE EXCEPTION 'A valid payment reference number is required.';
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected', 'completed', 'no_show') THEN
        RAISE EXCEPTION 'Cannot submit payment for a % booking.', v_booking.status;
    END IF;

    IF v_booking.status = 'awaiting_payment'
       AND v_booking.hold_expires_at IS NOT NULL
       AND v_booking.hold_expires_at <= now() THEN
        RAISE EXCEPTION 'This booking hold has expired. Please create a new booking.';
    END IF;

    IF v_booking.payment_status IN ('paid_in_full', 'refunded') THEN
        RAISE EXCEPTION 'Booking is already paid or refunded.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;
    v_caller := (SELECT auth.uid());
    v_is_owner_or_admin := (
        NOT public.is_end_user_request()
        OR v_business.owner_id = v_caller
        OR public.is_platform_admin()
    );

    IF public.is_end_user_request() THEN
        IF v_caller IS NULL OR (
            v_booking.client_id IS DISTINCT FROM v_caller
            AND NOT v_is_owner_or_admin
        ) THEN
            RAISE EXCEPTION 'Forbidden: You cannot submit payment for this booking.';
        END IF;
    END IF;

    v_enabled_key := CASE
        WHEN p_payment_method = 'bank_transfer' THEN 'bank_enabled'
        ELSE p_payment_method || '_enabled'
    END;
    v_method_enabled := COALESCE(
        (v_business.settings->'payment_methods'->>v_enabled_key)::boolean,
        false
    );
    IF NOT v_method_enabled THEN
        RAISE EXCEPTION '% is not enabled for this business.', p_payment_method;
    END IF;

    -- Idempotent retry when the same pending reference is submitted again
    SELECT id INTO v_existing_pending_id
    FROM public.payments
    WHERE booking_id = p_booking_id
      AND payment_status = 'pending'
      AND payment_reference = v_clean_ref
    LIMIT 1;

    IF v_existing_pending_id IS NOT NULL THEN
        RETURN jsonb_build_object(
            'booking_id', v_booking.id,
            'status', v_booking.status,
            'payment_status', v_booking.payment_status,
            'payment_reference', v_booking.payment_reference
        );
    END IF;

    IF v_booking.payment_status = 'pending_verification' THEN
        RAISE EXCEPTION 'A manual payment reference is already pending verification for this booking.';
    END IF;

    v_total := GREATEST(0.01, COALESCE(v_booking.total_price, 0.01));
    v_remaining_due := GREATEST(0.00, v_total - COALESCE(v_booking.amount_paid, 0.00));
    IF v_remaining_due <= 0 THEN
        RAISE EXCEPTION 'No payment balance is due for this booking.';
    END IF;

    v_policy_due := v_remaining_due;
    IF v_booking.service_id IS NOT NULL AND COALESCE(v_booking.amount_paid, 0) = 0 THEN
        SELECT * INTO v_service FROM public.services WHERE id = v_booking.service_id;
        IF FOUND AND v_service.payment_policy IN ('deposit', 'deposit_required') THEN
            IF v_service.deposit_type = 'percentage' THEN
                v_policy_due := ROUND((v_total * (COALESCE(v_service.deposit_amount, 20) / 100.0))::numeric, 2);
            ELSE
                v_policy_due := LEAST(v_total, GREATEST(0.01, COALESCE(v_service.deposit_amount, v_total)));
            END IF;
        END IF;
    END IF;

    -- Ignore client-supplied p_amount so clients cannot submit 0.01 transfers
    IF v_is_owner_or_admin AND p_amount IS NOT NULL THEN
        v_pay_amount := GREATEST(0.01, LEAST(p_amount, v_remaining_due));
    ELSE
        v_pay_amount := GREATEST(0.01, LEAST(v_policy_due, v_remaining_due));
    END IF;

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET payment_method = p_payment_method,
            payment_reference = v_clean_ref,
            payment_sender = NULLIF(left(trim(COALESCE(p_payment_sender, '')), 120), ''),
            payment_status = 'pending_verification',
            status = 'pending',
            hold_expires_at = now() + interval '24 hours',
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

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
        NULLIF(left(trim(COALESCE(p_payment_sender, '')), 120), '')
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

REVOKE ALL ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT, NUMERIC) TO authenticated, service_role;

-- 2. Add missing UPDATE policy on booking-evidence storage bucket so upsert replacements succeed
DO $$
BEGIN
    IF to_regclass('storage.objects') IS NOT NULL THEN
        DROP POLICY IF EXISTS "Participants update own booking evidence objects" ON storage.objects;
        CREATE POLICY "Participants update own booking evidence objects"
        ON storage.objects FOR UPDATE
        TO authenticated
        USING (
            bucket_id = 'booking-evidence'
            AND (
                public.is_platform_admin()
                OR EXISTS (
                    SELECT 1 FROM public.bookings bk
                    JOIN public.businesses b ON b.id = bk.business_id
                    WHERE bk.business_id::text = (storage.foldername(name))[1]
                      AND bk.id::text = (storage.foldername(name))[2]
                      AND (
                          bk.client_id = (SELECT auth.uid())
                          OR b.owner_id = (SELECT auth.uid())
                          OR EXISTS (
                              SELECT 1 FROM public.business_staff bs
                              WHERE bs.business_id = bk.business_id
                                AND bs.user_id = (SELECT auth.uid())
                                AND bs.is_active = true
                          )
                      )
                )
            )
        )
        WITH CHECK (
            bucket_id = 'booking-evidence'
            AND (
                public.is_platform_admin()
                OR EXISTS (
                    SELECT 1 FROM public.bookings bk
                    JOIN public.businesses b ON b.id = bk.business_id
                    WHERE bk.business_id::text = (storage.foldername(name))[1]
                      AND bk.id::text = (storage.foldername(name))[2]
                      AND (
                          bk.client_id = (SELECT auth.uid())
                          OR b.owner_id = (SELECT auth.uid())
                          OR EXISTS (
                              SELECT 1 FROM public.business_staff bs
                              WHERE bs.business_id = bk.business_id
                                AND bs.user_id = (SELECT auth.uid())
                                AND bs.is_active = true
                          )
                      )
                )
            )
        );
    END IF;
END $$;
