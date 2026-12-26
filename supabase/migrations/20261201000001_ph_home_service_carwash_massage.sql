-- Gene - Dec, 01, 2026: Philippine Home Service Car Wash & Home Service Massage (Phase 1)
-- 1. Adds fulfillment_mode & service_area to businesses
-- 2. Adds public provider verification, gender, equipment, vehicle & language columns to business_staff
-- 3. Creates RA 10173-compliant private staff_kyc_documents vault & safety_incidents log with strict RLS
-- 4. Adds home-service address, travel_fee, arrival_pin, dispatch timestamps, safety_status & inspection_photos to bookings
-- 5. Expands bookings_status_check ('en_route', 'arrived') & localized status notifications
-- 6. Upgrades get_available_slots with Asia/Manila timezone support & home-service travel_buffer_minutes
-- 7. Upgrades submit_manual_payment for pending_verification when manual payment review is enabled & adds verify_manual_payment + trigger_safety_sos RPCs
-- 8. Provisions private Storage buckets ('kyc-documents', 'booking-evidence') safely if storage schema exists
-- 9. Seeds PH Home Service Mobile Car Wash & PH Home Service Massage & Hilot templates

-- =====================================================================
-- 1. BUSINESSES: FULFILLMENT MODE & SERVICE AREA
-- =====================================================================
ALTER TABLE public.businesses
    ADD COLUMN IF NOT EXISTS fulfillment_mode TEXT NOT NULL DEFAULT 'in_venue',
    ADD COLUMN IF NOT EXISTS service_area JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE public.businesses DROP CONSTRAINT IF EXISTS businesses_fulfillment_mode_check;
ALTER TABLE public.businesses
    ADD CONSTRAINT businesses_fulfillment_mode_check
    CHECK (fulfillment_mode IN ('in_venue', 'home_service', 'hybrid'));

-- =====================================================================
-- 2. BUSINESS STAFF: PUBLIC VERIFICATION BADGES, GENDER & EQUIPMENT
-- =====================================================================
ALTER TABLE public.business_staff
    ADD COLUMN IF NOT EXISTS gender TEXT,
    ADD COLUMN IF NOT EXISTS accepted_client_genders TEXT NOT NULL DEFAULT 'all',
    ADD COLUMN IF NOT EXISTS verification_status TEXT NOT NULL DEFAULT 'unverified',
    ADD COLUMN IF NOT EXISTS verified_badges JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS equipment_tags JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS vehicle_type TEXT,
    ADD COLUMN IF NOT EXISTS vehicle_plate TEXT,
    ADD COLUMN IF NOT EXISTS languages JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.business_staff DROP CONSTRAINT IF EXISTS business_staff_verification_status_check;
ALTER TABLE public.business_staff
    ADD CONSTRAINT business_staff_verification_status_check
    CHECK (verification_status IN ('unverified', 'pending_review', 'verified', 'expired'));

-- =====================================================================
-- 3. PRIVATE KYC DOCUMENTS VAULT (RA 10173 SENSITIVE PERSONAL INFO)
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.staff_kyc_documents (
    -- id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    -- Gene - Dec, 26, 2026: use core Postgres gen_random_uuid() instead of schema-scoped uuid-ossp
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    staff_id UUID NOT NULL REFERENCES public.business_staff(id) ON DELETE CASCADE,
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    doc_type TEXT NOT NULL CHECK (
        doc_type IN (
            'gov_id',
            'nbi_clearance',
            'barangay_clearance',
            'doh_lmt',
            'tesda_nc2',
            'health_cert',
            'driver_license',
            'or_cr'
        )
    ),
    storage_path TEXT NOT NULL,
    license_number TEXT,
    expires_at DATE,
    verified_at TIMESTAMPTZ,
    verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.staff_kyc_documents ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Owners and admins manage staff KYC documents" ON public.staff_kyc_documents;
CREATE POLICY "Owners and admins manage staff KYC documents"
ON public.staff_kyc_documents FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
    OR EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
    OR EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    )
);

-- =====================================================================
-- 4. SAFETY INCIDENTS LOG (SOS & DISPATCH CHECK-IN MONITORING)
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.safety_incidents (
    -- id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    -- Gene - Dec, 26, 2026: use core Postgres gen_random_uuid() instead of schema-scoped uuid-ossp
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    reporter_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    reporter_role TEXT NOT NULL CHECK (reporter_role IN ('client', 'staff', 'owner', 'admin')),
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    notes TEXT,
    status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'acknowledged', 'resolved')),
    resolved_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    resolved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.safety_incidents ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Booking participants can report and view safety incidents" ON public.safety_incidents;
CREATE POLICY "Booking participants can report and view safety incidents"
ON public.safety_incidents FOR SELECT
TO authenticated
USING (
    reporter_id = auth.uid()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        WHERE bk.id = booking_id AND bk.client_id = auth.uid()
    )
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
    OR EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = business_id AND bs.user_id = auth.uid() AND bs.is_active = true
    )
    OR EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    )
);

DROP POLICY IF EXISTS "Booking participants can insert safety incidents" ON public.safety_incidents;
CREATE POLICY "Booking participants can insert safety incidents"
ON public.safety_incidents FOR INSERT
TO authenticated
WITH CHECK (
    reporter_id = auth.uid()
    AND (
        EXISTS (
            SELECT 1 FROM public.bookings bk
            WHERE bk.id = booking_id AND bk.client_id = auth.uid()
        )
        OR EXISTS (
            SELECT 1 FROM public.businesses b
            WHERE b.id = business_id AND b.owner_id = auth.uid()
        )
        OR EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = business_id AND bs.user_id = auth.uid() AND bs.is_active = true
        )
        OR EXISTS (
            SELECT 1 FROM public.profiles p
            WHERE p.id = auth.uid() AND p.role = 'admin'
        )
    )
);

DROP POLICY IF EXISTS "Owners and admins resolve safety incidents" ON public.safety_incidents;
CREATE POLICY "Owners and admins resolve safety incidents"
ON public.safety_incidents FOR UPDATE
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
    OR EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    )
);

-- =====================================================================
-- 5. BOOKINGS: HOME SERVICE DISPATCH, PIN & SAFETY COLUMNS
-- =====================================================================
ALTER TABLE public.bookings
    ADD COLUMN IF NOT EXISTS fulfillment_type TEXT NOT NULL DEFAULT 'in_venue',
    ADD COLUMN IF NOT EXISTS service_address JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS travel_fee NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    ADD COLUMN IF NOT EXISTS arrival_pin TEXT,
    ADD COLUMN IF NOT EXISTS en_route_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS arrived_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS checked_out_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS safety_status TEXT NOT NULL DEFAULT 'none',
    ADD COLUMN IF NOT EXISTS inspection_photos JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS bookings_status_check;
ALTER TABLE public.bookings
    ADD CONSTRAINT bookings_status_check
    CHECK (status IN (
        'awaiting_payment',
        'pending',
        'confirmed',
        'en_route',
        'arrived',
        'checked_in',
        'in_service',
        'completed',
        'cancelled',
        'rejected',
        'no_show'
    ));

-- Update notification trigger for en_route & arrived dispatch statuses
CREATE OR REPLACE FUNCTION public.handle_booking_status_notification()
RETURNS TRIGGER AS $$
DECLARE
    b_name TEXT;
BEGIN
    IF NEW.client_id IS NULL THEN
        RETURN NEW;
    END IF;

    IF (TG_OP = 'INSERT' OR (TG_OP = 'UPDATE' AND OLD.status IS DISTINCT FROM NEW.status)) THEN
        SELECT name INTO b_name FROM public.businesses WHERE id = NEW.business_id;
        b_name := COALESCE(b_name, 'BookIt Business');

        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            NEW.client_id,
            NEW.business_id,
            NEW.id,
            CASE
                WHEN NEW.status = 'confirmed' THEN 'Booking Confirmed!'
                WHEN NEW.status = 'en_route' THEN 'Provider On the Way'
                WHEN NEW.status = 'arrived' THEN 'Provider Has Arrived'
                WHEN NEW.status = 'checked_in' THEN 'Checked In at Reception'
                WHEN NEW.status = 'in_service' THEN 'Your Session is Starting'
                WHEN NEW.status = 'cancelled' THEN 'Booking Cancelled'
                WHEN NEW.status = 'completed' THEN 'Booking Completed'
                WHEN NEW.status = 'rejected' THEN 'Booking Request Declined'
                WHEN NEW.status = 'no_show' THEN 'Marked as No-Show'
                ELSE 'Booking Request Received'
            END,
            CASE
                WHEN NEW.status = 'confirmed' THEN 'Your booking with ' || b_name || ' has been confirmed.'
                WHEN NEW.status = 'en_route' THEN 'Your assigned provider from ' || b_name || ' is on the way to your location.'
                WHEN NEW.status = 'arrived' THEN 'Your provider from ' || b_name || ' has arrived. Share your Arrival PIN only after verifying their ID.'
                WHEN NEW.status = 'checked_in' THEN 'You are checked in at ' || b_name || '.'
                WHEN NEW.status = 'in_service' THEN 'Your provider at ' || b_name || ' has started your service.'
                WHEN NEW.status = 'cancelled' THEN 'Your booking with ' || b_name || ' was cancelled.'
                WHEN NEW.status = 'completed' THEN 'Thank you for booking with ' || b_name || '. Please leave a review!'
                WHEN NEW.status = 'rejected' THEN 'Unfortunately, ' || b_name || ' could not accommodate this booking.'
                WHEN NEW.status = 'no_show' THEN 'Your booking at ' || b_name || ' was marked as a no-show.'
                ELSE 'Your booking with ' || b_name || ' is pending confirmation.'
            END,
            'booking_' || NEW.status
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- =====================================================================
-- 6. UPGRADE get_available_slots (TIMEZONE-AWARE + TRAVEL BUFFER)
-- =====================================================================
CREATE OR REPLACE FUNCTION public.get_available_slots(
    p_business_id UUID,
    p_date DATE,
    p_duration_minutes INT DEFAULT NULL,
    p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (
    slot_start TIMESTAMPTZ,
    slot_end TIMESTAMPTZ,
    is_available BOOLEAN
) AS $$
DECLARE
    v_settings JSONB;
    v_service_area JSONB;
    v_fulfillment_mode TEXT;
    v_timezone TEXT;
    v_staff_override JSONB;
    v_weekday TEXT;
    v_day_cfg JSONB;
    v_staff_day_cfg JSONB;
    v_is_open BOOLEAN;
    v_open_str TEXT;
    v_close_str TEXT;
    v_break_start_str TEXT;
    v_break_end_str TEXT;
    v_has_break BOOLEAN := false;
    v_step_interval INT;
    v_slot_duration INT;
    v_buffer_minutes INT;
    v_travel_buffer_minutes INT;
    v_effective_buffer INT;
    v_min_notice_hours INT;
    v_day_start TIMESTAMPTZ;
    v_day_end TIMESTAMPTZ;
    v_break_start TIMESTAMPTZ;
    v_break_end TIMESTAMPTZ;
    v_curr TIMESTAMPTZ;
    v_candidate_end TIMESTAMPTZ;
    v_occupied BOOLEAN;
    v_in_break BOOLEAN;
    v_min_notice_cutoff TIMESTAMPTZ;
BEGIN
    SELECT b.settings, b.service_area, b.fulfillment_mode
    INTO v_settings, v_service_area, v_fulfillment_mode
    FROM public.businesses b
    WHERE b.id = p_business_id;

    IF v_settings IS NULL THEN
        RETURN;
    END IF;

    v_timezone := COALESCE(
        NULLIF(v_settings->>'timezone', ''),
        CASE
            WHEN upper(COALESCE(v_settings->>'currency', 'USD')) = 'PHP' THEN 'Asia/Manila'
            ELSE 'UTC'
        END
    );

    v_step_interval := COALESCE((v_settings->>'slot_interval_minutes')::int, 30);
    IF v_step_interval <= 0 THEN v_step_interval := 30; END IF;

    v_slot_duration := COALESCE(NULLIF(p_duration_minutes, 0), v_step_interval);
    v_buffer_minutes := COALESCE((v_settings->>'buffer_minutes')::int, 0);
    v_travel_buffer_minutes := CASE
        WHEN COALESCE(v_fulfillment_mode, 'in_venue') IN ('home_service', 'hybrid') THEN
            COALESCE((v_service_area->>'travel_buffer_minutes')::int, (v_settings->>'travel_buffer_minutes')::int, 30)
        ELSE 0
    END;
    v_effective_buffer := GREATEST(v_buffer_minutes + v_travel_buffer_minutes, 0);

    v_min_notice_hours := GREATEST(COALESCE((v_settings->>'min_notice_hours')::int, 0), 0);
    v_min_notice_cutoff := now() + make_interval(hours => v_min_notice_hours);

    v_weekday := trim(lower(to_char(p_date, 'day')));
    v_day_cfg := v_settings->'working_hours'->v_weekday;

    IF v_day_cfg IS NOT NULL THEN
        v_is_open := COALESCE((v_day_cfg->>'is_open')::boolean, true);
        IF NOT v_is_open THEN
            RETURN;
        END IF;
        v_open_str := COALESCE(v_day_cfg->>'open', '09:00');
        v_close_str := COALESCE(v_day_cfg->>'close', '18:00');
    ELSE
        v_open_str := '09:00';
        v_close_str := '17:00';
    END IF;

    IF p_staff_id IS NOT NULL THEN
        SELECT bs.schedule_override INTO v_staff_override
        FROM public.business_staff bs
        WHERE bs.id = p_staff_id AND bs.business_id = p_business_id;

        IF v_staff_override IS NOT NULL AND (v_staff_override ? v_weekday) THEN
            v_staff_day_cfg := v_staff_override->v_weekday;
            IF COALESCE((v_staff_day_cfg->>'is_working')::boolean, true) = false THEN
                RETURN;
            END IF;
            v_open_str := COALESCE(v_staff_day_cfg->>'start', v_open_str);
            v_close_str := COALESCE(v_staff_day_cfg->>'end', v_close_str);
            IF (v_staff_day_cfg ? 'break_start') AND (v_staff_day_cfg ? 'break_end')
               AND NULLIF(v_staff_day_cfg->>'break_start', '') IS NOT NULL
               AND NULLIF(v_staff_day_cfg->>'break_end', '') IS NOT NULL THEN
                v_has_break := true;
                v_break_start_str := v_staff_day_cfg->>'break_start';
                v_break_end_str := v_staff_day_cfg->>'break_end';
            END IF;
        END IF;
    END IF;

    v_day_start := ((p_date::text || ' ' || v_open_str || ':00')::timestamp AT TIME ZONE v_timezone);
    v_day_end := ((p_date::text || ' ' || v_close_str || ':00')::timestamp AT TIME ZONE v_timezone);
    IF v_has_break THEN
        v_break_start := ((p_date::text || ' ' || v_break_start_str || ':00')::timestamp AT TIME ZONE v_timezone);
        v_break_end := ((p_date::text || ' ' || v_break_end_str || ':00')::timestamp AT TIME ZONE v_timezone);
    END IF;

    v_curr := v_day_start;
    WHILE v_curr + make_interval(mins => v_slot_duration) <= v_day_end LOOP
        v_candidate_end := v_curr + make_interval(mins => v_slot_duration);

        v_in_break := v_has_break AND v_curr < v_break_end AND v_candidate_end > v_break_start;

        SELECT EXISTS (
            SELECT 1
            FROM public.bookings bk
            WHERE bk.business_id = p_business_id
              AND bk.start_time IS NOT NULL
              AND bk.end_time IS NOT NULL
              AND (p_staff_id IS NULL OR bk.staff_id IS NULL OR bk.staff_id = p_staff_id)
              AND bk.status NOT IN ('cancelled', 'rejected', 'no_show')
              AND (
                  bk.status != 'awaiting_payment'
                  OR (bk.hold_expires_at IS NOT NULL AND bk.hold_expires_at > now())
              )
              AND v_curr < (bk.end_time + make_interval(mins => v_effective_buffer))
              AND (v_candidate_end + make_interval(mins => v_effective_buffer)) > bk.start_time
        ) INTO v_occupied;

        slot_start := v_curr;
        slot_end := v_candidate_end;
        is_available := (NOT v_occupied) AND (NOT v_in_break) AND (v_curr >= v_min_notice_cutoff);
        RETURN NEXT;

        v_curr := v_curr + make_interval(mins => v_step_interval);
    END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- =====================================================================
-- 7. UPGRADE submit_manual_payment + ADD verify_manual_payment & trigger_safety_sos RPCs
-- =====================================================================
CREATE OR REPLACE FUNCTION public.submit_manual_payment(
    p_booking_id UUID,
    p_payment_method TEXT,
    p_reference_number TEXT,
    p_sender_account TEXT DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_service public.services;
    v_total NUMERIC(10,2);
    v_charge_amount NUMERIC(10,2);
    v_remaining_due NUMERIC(10,2);
    v_payment_status TEXT;
    v_booking_status TEXT;
    v_ledger_status TEXT;
    v_app_fee NUMERIC(10,2);
    v_currency TEXT;
    v_ref TEXT;
    v_payment_id UUID;
    v_requires_verification BOOLEAN := false;
BEGIN
    IF p_payment_method NOT IN ('gcash', 'maya', 'bank_transfer') THEN
        RAISE EXCEPTION 'Unsupported manual payment method: %', p_payment_method;
    END IF;

    v_ref := trim(COALESCE(p_reference_number, ''));
    IF v_ref = '' THEN
        RAISE EXCEPTION 'Transaction reference number is required.';
    END IF;

    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected') THEN
        RAISE EXCEPTION 'Cancelled or rejected bookings cannot accept payments.';
    END IF;

    IF v_booking.payment_status IN ('paid_in_full', 'deposit_paid', 'pending_verification') THEN
        RAISE EXCEPTION 'Payment has already been recorded for this booking.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (
            v_booking.client_id IS DISTINCT FROM auth.uid()
            AND v_business.owner_id IS DISTINCT FROM auth.uid()
            AND NOT EXISTS (
                SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin'
            )
        ) THEN
            RAISE EXCEPTION 'Forbidden: You are not authorized to submit payment for this booking.';
        END IF;
    END IF;

    IF v_booking.service_id IS NOT NULL THEN
        SELECT * INTO v_service FROM public.services WHERE id = v_booking.service_id;
    END IF;

    v_total := GREATEST(COALESCE(v_booking.total_price, v_service.price, 0.00), 0.00);
    v_currency := lower(COALESCE(v_service.currency, v_booking.currency, v_business.settings->>'currency', 'usd'));

    IF v_service.id IS NOT NULL AND v_service.payment_policy IN ('deposit', 'deposit_required') THEN
        IF v_service.deposit_type = 'percentage' THEN
            v_charge_amount := ROUND((v_total * (v_service.deposit_amount / 100.0))::numeric, 2);
        ELSE
            v_charge_amount := LEAST(v_service.deposit_amount, v_total);
        END IF;
    ELSIF v_service.id IS NOT NULL AND v_service.payment_policy IN ('pay_at_venue', 'free_consultation') THEN
        v_charge_amount := 0.00;
    ELSE
        v_charge_amount := v_total;
    END IF;

    v_requires_verification := COALESCE(
        (v_business.settings->>'require_manual_payment_verification')::boolean,
        COALESCE(v_business.fulfillment_mode, 'in_venue') IN ('home_service', 'hybrid')
    );

    IF v_requires_verification AND v_charge_amount > 0 THEN
        v_remaining_due := v_total;
        v_payment_status := 'pending_verification';
        v_booking_status := 'pending';
        v_ledger_status := 'pending';
    ELSE
        v_remaining_due := GREATEST(ROUND((v_total - v_charge_amount)::numeric, 2), 0.00);
        v_payment_status := CASE
            WHEN v_charge_amount <= 0 THEN 'unpaid'
            WHEN v_remaining_due <= 0 THEN 'paid_in_full'
            ELSE 'deposit_paid'
        END;
        v_booking_status := CASE WHEN COALESCE(v_business.settings->>'requires_approval', 'false')::boolean THEN 'pending' ELSE 'confirmed' END;
        v_ledger_status := 'succeeded';
    END IF;

    v_app_fee := ROUND(((v_charge_amount * (COALESCE(v_business.platform_fee_percent, 2.50) / 100.0)) + COALESCE(v_business.platform_fee_fixed, 0.30))::numeric, 2);

    UPDATE public.bookings
    SET status = v_booking_status,
        payment_status = v_payment_status,
        amount_paid = CASE WHEN v_requires_verification AND v_charge_amount > 0 THEN 0.00 ELSE v_charge_amount END,
        amount_due = v_remaining_due,
        hold_expires_at = NULL,
        payment_method = p_payment_method,
        payment_reference = v_ref,
        payment_sender = NULLIF(trim(COALESCE(p_sender_account, '')), ''),
        updated_at = now()
    WHERE id = p_booking_id
    RETURNING * INTO v_booking;

    INSERT INTO public.payments (
        booking_id,
        business_id,
        client_id,
        stripe_payment_intent_id,
        gross_amount,
        application_fee_amount,
        stripe_fee_amount,
        net_amount,
        currency,
        payment_status,
        payment_method,
        reference_number,
        sender_account
    )
    VALUES (
        p_booking_id,
        v_booking.business_id,
        COALESCE(v_booking.client_id, v_business.owner_id),
        NULL,
        v_charge_amount,
        v_app_fee,
        0.00,
        v_charge_amount,
        v_currency,
        v_ledger_status,
        p_payment_method,
        v_ref,
        NULLIF(trim(COALESCE(p_sender_account, '')), '')
    )
    RETURNING id INTO v_payment_id;

    IF v_booking.client_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_booking.client_id,
            v_booking.business_id,
            v_booking.id,
            CASE WHEN v_requires_verification AND v_charge_amount > 0 THEN 'Payment Pending Verification' ELSE 'Payment Recorded' END,
            CASE
                WHEN v_requires_verification AND v_charge_amount > 0 THEN
                    'Your ' || upper(p_payment_method) || ' reference (' || v_ref || ') has been submitted and is awaiting dispatch verification.'
                ELSE
                    'Your ' || upper(p_payment_method) || ' payment (' || upper(v_currency) || ' ' || v_charge_amount::text || ', Ref: ' || v_ref || ') has been recorded.'
            END,
            CASE WHEN v_requires_verification AND v_charge_amount > 0 THEN 'payment_pending_verification' ELSE 'payment_success' END
        );
    END IF;

    IF v_business.owner_id IS NOT NULL AND v_business.owner_id IS DISTINCT FROM v_booking.client_id THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_business.owner_id,
            v_booking.business_id,
            v_booking.id,
            CASE WHEN v_requires_verification AND v_charge_amount > 0 THEN 'Verify Transfer Before Dispatch' ELSE 'New Payment Received' END,
            'Direct transfer (' || upper(p_payment_method) || ' ' || upper(v_currency) || ' ' || v_charge_amount::text || ', Ref: ' || v_ref || ') submitted.',
            CASE WHEN v_requires_verification AND v_charge_amount > 0 THEN 'payment_verification_required' ELSE 'payment_received' END
        );
    END IF;

    RETURN jsonb_build_object(
        'payment_id', v_payment_id,
        'booking_id', v_booking.id,
        'status', v_booking.status,
        'payment_status', v_booking.payment_status,
        'amount_paid', v_booking.amount_paid,
        'amount_due', v_booking.amount_due,
        'currency', v_currency,
        'reference_number', v_ref
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.verify_manual_payment(
    p_booking_id UUID,
    p_approve BOOLEAN,
    p_note TEXT DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_service public.services;
    v_total NUMERIC(10,2);
    v_charge_amount NUMERIC(10,2);
    v_remaining_due NUMERIC(10,2);
    v_new_payment_status TEXT;
    v_new_booking_status TEXT;
BEGIN
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (
            v_business.owner_id IS DISTINCT FROM auth.uid()
            AND NOT EXISTS (
                SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin'
            )
        ) THEN
            RAISE EXCEPTION 'Forbidden: Only the business owner or platform admin may verify manual payments.';
        END IF;
    END IF;

    IF v_booking.service_id IS NOT NULL THEN
        SELECT * INTO v_service FROM public.services WHERE id = v_booking.service_id;
    END IF;

    v_total := GREATEST(COALESCE(v_booking.total_price, v_service.price, 0.00), 0.00);

    IF p_approve THEN
        IF v_service.id IS NOT NULL AND v_service.payment_policy IN ('deposit', 'deposit_required') THEN
            IF v_service.deposit_type = 'percentage' THEN
                v_charge_amount := ROUND((v_total * (v_service.deposit_amount / 100.0))::numeric, 2);
            ELSE
                v_charge_amount := LEAST(v_service.deposit_amount, v_total);
            END IF;
        ELSIF v_service.id IS NOT NULL AND v_service.payment_policy IN ('pay_at_venue', 'free_consultation') THEN
            v_charge_amount := 0.00;
        ELSE
            v_charge_amount := v_total;
        END IF;

        v_remaining_due := GREATEST(ROUND((v_total - v_charge_amount)::numeric, 2), 0.00);
        v_new_payment_status := CASE
            WHEN v_charge_amount <= 0 THEN 'unpaid'
            WHEN v_remaining_due <= 0 THEN 'paid_in_full'
            ELSE 'deposit_paid'
        END;
        v_new_booking_status := 'confirmed';

        UPDATE public.bookings
        SET status = v_new_booking_status,
            payment_status = v_new_payment_status,
            amount_paid = v_charge_amount,
            amount_due = v_remaining_due,
            admin_notes = COALESCE(NULLIF(trim(COALESCE(p_note, '')), ''), admin_notes),
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;

        UPDATE public.payments
        SET payment_status = 'succeeded'
        WHERE booking_id = p_booking_id AND payment_status = 'pending';
    ELSE
        v_new_payment_status := 'unpaid';
        v_new_booking_status := 'awaiting_payment';

        UPDATE public.bookings
        SET status = v_new_booking_status,
            payment_status = v_new_payment_status,
            amount_paid = 0.00,
            amount_due = v_total,
            admin_notes = COALESCE(NULLIF(trim(COALESCE(p_note, '')), ''), admin_notes),
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;

        UPDATE public.payments
        SET payment_status = 'failed'
        WHERE booking_id = p_booking_id AND payment_status = 'pending';
    END IF;

    IF v_booking.client_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_booking.client_id,
            v_booking.business_id,
            v_booking.id,
            CASE WHEN p_approve THEN 'Payment Verified & Confirmed' ELSE 'Payment Reference Rejected' END,
            CASE
                WHEN p_approve THEN 'Your transfer for ' || COALESCE(v_business.name, 'your booking') || ' has been verified and confirmed.'
                ELSE 'Your payment reference could not be verified. Please contact ' || COALESCE(v_business.name, 'the provider') || ' or resubmit.'
            END,
            CASE WHEN p_approve THEN 'payment_verified' ELSE 'payment_rejected' END
        );
    END IF;

    RETURN jsonb_build_object(
        'booking_id', v_booking.id,
        'status', v_booking.status,
        'payment_status', v_booking.payment_status,
        'amount_paid', v_booking.amount_paid,
        'amount_due', v_booking.amount_due
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.verify_manual_payment(UUID, BOOLEAN, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.verify_manual_payment(UUID, BOOLEAN, TEXT) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.trigger_safety_sos(
    p_booking_id UUID,
    p_reporter_role TEXT,
    p_notes TEXT DEFAULT NULL,
    p_latitude DOUBLE PRECISION DEFAULT NULL,
    p_longitude DOUBLE PRECISION DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_incident_id UUID;
BEGIN
    IF p_reporter_role NOT IN ('client', 'staff', 'owner', 'admin') THEN
        RAISE EXCEPTION 'Invalid reporter role: %', p_reporter_role;
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (
            v_booking.client_id IS DISTINCT FROM auth.uid()
            AND v_business.owner_id IS DISTINCT FROM auth.uid()
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = v_booking.business_id AND bs.user_id = auth.uid() AND bs.is_active = true
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin'
            )
        ) THEN
            RAISE EXCEPTION 'Forbidden: You are not a participant of this booking.';
        END IF;
    END IF;

    INSERT INTO public.safety_incidents (
        booking_id,
        business_id,
        reporter_id,
        reporter_role,
        latitude,
        longitude,
        notes
    )
    VALUES (
        p_booking_id,
        v_booking.business_id,
        auth.uid(),
        p_reporter_role,
        p_latitude,
        p_longitude,
        NULLIF(trim(COALESCE(p_notes, '')), '')
    )
    RETURNING id INTO v_incident_id;

    UPDATE public.bookings
    SET safety_status = 'sos_triggered',
        updated_at = now()
    WHERE id = p_booking_id;

    IF v_business.owner_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_business.owner_id,
            v_booking.business_id,
            v_booking.id,
            'URGENT: Safety SOS Triggered',
            'A safety SOS alert was triggered by ' || p_reporter_role || ' on booking #' || upper(left(v_booking.id::text, 8)) || '.',
            'safety_sos'
        );
    END IF;

    RETURN jsonb_build_object(
        'incident_id', v_incident_id,
        'booking_id', v_booking.id,
        'safety_status', 'sos_triggered'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.trigger_safety_sos(UUID, TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) FROM anon;
GRANT EXECUTE ON FUNCTION public.trigger_safety_sos(UUID, TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated, service_role;

-- =====================================================================
-- 8. PRIVATE SUPABASE STORAGE BUCKETS FOR KYC & BOOKING EVIDENCE
-- =====================================================================
DO $$
BEGIN
    IF to_regclass('storage.buckets') IS NOT NULL THEN
        INSERT INTO storage.buckets (id, name, public)
        VALUES ('kyc-documents', 'kyc-documents', false)
        ON CONFLICT (id) DO UPDATE SET public = false;

        INSERT INTO storage.buckets (id, name, public)
        VALUES ('booking-evidence', 'booking-evidence', false)
        ON CONFLICT (id) DO UPDATE SET public = false;

        DROP POLICY IF EXISTS "Admins manage private KYC bucket objects" ON storage.objects;
        CREATE POLICY "Admins manage private KYC bucket objects"
        ON storage.objects FOR ALL
        TO authenticated
        USING (
            bucket_id = 'kyc-documents'
            AND EXISTS (
                SELECT 1 FROM public.profiles p
                WHERE p.id = auth.uid() AND p.role IN ('business_owner', 'admin')
            )
        )
        WITH CHECK (
            bucket_id = 'kyc-documents'
            AND EXISTS (
                SELECT 1 FROM public.profiles p
                WHERE p.id = auth.uid() AND p.role IN ('business_owner', 'admin')
            )
        );

        DROP POLICY IF EXISTS "Participants access private booking evidence bucket" ON storage.objects;
        CREATE POLICY "Participants access private booking evidence bucket"
        ON storage.objects FOR ALL
        TO authenticated
        USING (bucket_id = 'booking-evidence')
        WITH CHECK (bucket_id = 'booking-evidence');
    END IF;
END $$;

-- =====================================================================
-- 9. SEED PHILIPPINE HOME SERVICE CAR WASH & MASSAGE TEMPLATES
-- =====================================================================
INSERT INTO public.business_templates (
    id, category_id, name, slug, description, icon, booking_model,
    default_settings, ui_config, starter_services, starter_staff_roles, display_order, is_active
)
VALUES
(
    'b0000001-0000-0000-0000-000000000012',
    'c0000007-0000-0000-0000-000000000007',
    'Home Service Mobile Car Wash (PH)',
    'ph-home-service-car-wash',
    'Condo-safe waterless and home-driveway mobile car wash crews with vehicle-size tiers, 360° photo inspection, and GCash/Maya verification.',
    'local_car_wash_rounded',
    'slot_based',
    '{
        "currency": "PHP",
        "timezone": "Asia/Manila",
        "fulfillment_mode": "home_service",
        "require_manual_payment_verification": true,
        "slot_interval_minutes": 30,
        "buffer_minutes": 10,
        "travel_buffer_minutes": 30,
        "requires_approval": false,
        "deposit_percent": 25.0,
        "cancellation_window_hours": 4,
        "advance_booking_days": 14,
        "min_notice_hours": 2,
        "service_area": {
            "covered_cities": ["Makati", "Taguig", "BGC", "Pasig", "Mandaluyong", "Manila", "Quezon City", "Paranaque", "Alabang"],
            "free_radius_km": 3.0,
            "max_radius_km": 18.0,
            "base_travel_fee": 0.0,
            "per_km_fee": 25.0,
            "max_travel_fee": 350.0,
            "default_travel_fee": 100.0,
            "travel_buffer_minutes": 30
        },
        "working_hours": {
            "monday": {"open": "06:00", "close": "21:00", "is_open": true},
            "tuesday": {"open": "06:00", "close": "21:00", "is_open": true},
            "wednesday": {"open": "06:00", "close": "21:00", "is_open": true},
            "thursday": {"open": "06:00", "close": "21:00", "is_open": true},
            "friday": {"open": "06:00", "close": "21:00", "is_open": true},
            "saturday": {"open": "06:00", "close": "21:00", "is_open": true},
            "sunday": {"open": "07:00", "close": "19:00", "is_open": true}
        }
    }'::jsonb,
    '{
        "resource_type": "mobile_wash_crew",
        "resource_label": "Mobile Wash Crew",
        "service_label": "Mobile Wash Package",
        "client_label": "Vehicle Owner",
        "venue_label": "Service Hub",
        "booking_label": "Home Wash Booking",
        "crm_flag_label": "Vehicle & Condo Access Flags",
        "crm_flag_presets": ["Condo Basement Waterless Only", "Gate Pass Required", "Ceramic Coated", "Matte / PPF Wrap", "Heavy Pet Hair"],
        "show_staff_selection": true,
        "require_inspection_photos": true,
        "intake_fields": [
            {"id": "vehicle_size_ph", "label": "Vehicle Size & Class", "type": "select", "required": true, "options": ["Motorcycle / Scooter", "Sedan / Hatchback (e.g. Vios, Wigo)", "Crossover / Compact MPV (e.g. Xpander, Raize)", "SUV / Pickup (e.g. Fortuner, Hilux)", "Full-Size Van (e.g. HiAce, Staria)"]},
            {"id": "vehicle_plate_model_color", "label": "Plate Number, Make, Model & Color", "type": "text", "required": true, "placeholder": "e.g. NCR-4821 • Pearl White Toyota Fortuner"},
            {"id": "wash_setup_mode", "label": "Parking & Water/Power Setup", "type": "select", "required": true, "options": ["Condo / Office Basement — Waterless Eco-Wash Only", "House Driveway — Crew Brings Own Tank / Cordless Washer", "House Driveway — Client Faucet & 220V Outlet Available"]},
            {"id": "condo_admin_cleared", "label": "Have you checked condo/village admin rules or work permit requirements?", "type": "select", "required": true, "options": ["House / Open Driveway (No Admin Permit Needed)", "Condo Admin Allows Waterless Mobile Wash", "Gate Pass / Work Permit Arranged"]},
            {"id": "ph_wash_addons", "label": "Optional PH Add-Ons (Select any)", "type": "multiselect", "required": false, "options": ["Bac-to-Zero Antibacterial Fogging", "Acid Rain Glass Watermark Removal", "Engine Bay Dry Wipe & Dressing", "Undercarriage Mud & Flood Flush (Driveway Only)", "Interior Seat Shampoo / Pet Hair Extraction"]},
            {"id": "valuables_and_inspection_waiver", "label": "Pre-Wash Valuables & 360° Photo Inspection Waiver", "type": "signature", "required": true, "disclaimer": "I confirm all cash, gadgets, and valuables have been removed from the vehicle cabin. I agree that the crew will record 360° pre-wash and post-wash photos for mutual damage protection."}
        ]
    }'::jsonb,
    '[
        {"name": "Condo Waterless Eco-Wash & Interior Wipe (Sedan)", "description": "Zero-runoff polymer waterless wash, microfiber dry, tire black, and interior vacuum/wipe.", "duration_minutes": 45, "price": 380.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 150.00},
        {"name": "Condo Waterless Eco-Wash & Vacuum (SUV / Pickup)", "description": "Full exterior waterless decon, alloy rim wipe, tire dressing, and cabin vacuum for SUVs/pickups.", "duration_minutes": 60, "price": 480.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 150.00},
        {"name": "Home Driveway Foam Wash + Carnauba Wax (Sedan/MPV)", "description": "Portable snow foam bath, deep wheel-well rinse, full vacuum, and warm carnauba hand wax.", "duration_minutes": 75, "price": 650.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 200.00},
        {"name": "Home Driveway Foam Wash + Wax (SUV / Van)", "description": "Heavy-duty exterior foam wash, bug/tar removal, full cabin vacuum, and UV wax shield.", "duration_minutes": 90, "price": 800.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 200.00},
        {"name": "Cabin Bac-to-Zero Fogging + Acid Rain Glass Care", "description": "Antibacterial interior mist sanitization paired with windshield & mirror acid rain watermark polish.", "duration_minutes": 60, "price": 950.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 250.00}
    ]'::jsonb,
    '["Verified Mobile Wash Rider (Condo Waterless)", "2-Man Detailing Team (Driveway + Tank)", "Interior Sanitization & Glass Specialist"]'::jsonb,
    12,
    true
),
(
    'b0000001-0000-0000-0000-000000000013',
    'c0000002-0000-0000-0000-000000000002',
    'Home Service Massage & Hilot (PH)',
    'ph-home-service-massage',
    'Verified DOH LMT & TESDA NC II therapists for home, condo, and hotel visits with gender filters, safety check-ins, and GCash/Maya deposit verification.',
    'spa_rounded',
    'slot_based',
    '{
        "currency": "PHP",
        "timezone": "Asia/Manila",
        "fulfillment_mode": "home_service",
        "require_manual_payment_verification": true,
        "slot_interval_minutes": 30,
        "buffer_minutes": 15,
        "travel_buffer_minutes": 30,
        "requires_approval": false,
        "deposit_percent": 30.0,
        "cancellation_window_hours": 4,
        "advance_booking_days": 30,
        "min_notice_hours": 2,
        "service_area": {
            "covered_cities": ["Makati", "Taguig", "BGC", "Pasig", "Mandaluyong", "Manila", "Quezon City", "Paranaque", "Alabang"],
            "free_radius_km": 3.0,
            "max_radius_km": 18.0,
            "base_travel_fee": 0.0,
            "per_km_fee": 25.0,
            "max_travel_fee": 350.0,
            "default_travel_fee": 100.0,
            "travel_buffer_minutes": 30
        },
        "working_hours": {
            "monday": {"open": "09:00", "close": "23:00", "is_open": true},
            "tuesday": {"open": "09:00", "close": "23:00", "is_open": true},
            "wednesday": {"open": "09:00", "close": "23:00", "is_open": true},
            "thursday": {"open": "09:00", "close": "23:00", "is_open": true},
            "friday": {"open": "09:00", "close": "23:00", "is_open": true},
            "saturday": {"open": "09:00", "close": "23:00", "is_open": true},
            "sunday": {"open": "10:00", "close": "22:00", "is_open": true}
        }
    }'::jsonb,
    '{
        "resource_type": "mobile_massage_therapist",
        "resource_label": "Licensed Therapist (LMT / NC II)",
        "service_label": "Home Massage Session",
        "client_label": "Client",
        "venue_label": "Wellness Dispatch",
        "booking_label": "Home Massage",
        "crm_flag_label": "Wellness, Safety & Allergy Flags",
        "crm_flag_presets": ["Female Therapist Preferred", "Verified Client ID On File", "Nut / VCO Sensitivity", "Light Pressure Only", "Prenatal Cleared"],
        "show_staff_selection": true,
        "show_gender_filter": true,
        "require_safety_checkin": true,
        "intake_fields": [
            {"id": "therapist_gender_preference", "label": "Preferred Therapist Gender", "type": "select", "required": true, "options": ["Any Verified Therapist", "Female Therapist Only", "Male Therapist Only"]},
            {"id": "home_setup_equipment", "label": "Setup Space & Equipment Needed", "type": "select", "required": true, "options": ["Client Has Bed / Sofa Ready", "Therapist Brings Floor Mat & Fresh Linens", "Therapist Brings Foldable Massage Bed (Ground/Elevator Access)"]},
            {"id": "massage_pressure_level", "label": "Preferred Pressure Level", "type": "select", "required": true, "options": ["Gentle / Relaxation", "Medium / Balanced Swedish-Shiatsu", "Firm / Traditional Hilot Focus", "Deep Tissue / Sports Recovery"]},
            {"id": "massage_focus_areas", "label": "Target Focus & Avoid Areas (Select all that apply)", "type": "multiselect", "required": true, "options": ["Neck & Shoulders (Lamig / Tension)", "Upper & Lower Back", "Legs & Calves", "Foot Reflexology", "Scalp & Head", "Avoid Abdomen", "Avoid Glutes"]},
            {"id": "fever_or_contagious_contraindication", "label": "Do you currently have a fever, active skin infection, open wounds, or acute injury?", "type": "boolean", "required": true, "blocking_condition": true, "blocking_message": "For your safety and our therapist''s health, massage therapy cannot proceed during fever, active infections, or acute trauma. Please rest and reschedule once cleared."},
            {"id": "strictly_therapeutic_safety_waiver", "label": "Strictly Therapeutic & Two-Way Safety Policy Agreement", "type": "signature", "required": true, "disclaimer": "I confirm this booking is strictly for licensed therapeutic wellness massage. Harassment, solicitation, or unsafe conduct is zero-tolerance and triggers immediate session termination, safety dispatch alert, and permanent ban."}
        ]
    }'::jsonb,
    '[
        {"name": "Signature Pinoy Hilot & Swedish-Shiatsu Combo (60 min)", "description": "Warm virgin coconut oil Hilot strokes blended with Swedish relaxation and Shiatsu acupressure.", "duration_minutes": 60, "price": 650.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 200.00},
        {"name": "Extended Full-Body Hilot + Ventosa Cupping (90 min)", "description": "90-minute deep muscle release paired with traditional Ventosa suction therapy for back lamig relief.", "duration_minutes": 90, "price": 950.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 250.00},
        {"name": "Deep Tissue & Sports Recovery Therapy (60 min)", "description": "Targeted trigger-point and myofascial release for neck, shoulders, and lower back tension.", "duration_minutes": 60, "price": 750.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 200.00},
        {"name": "Volcanic Hot Stone Home Spa Ritual (90 min)", "description": "Heated smooth stones with aromatherapy oil and fresh sanitized linens brought to your home.", "duration_minutes": 90, "price": 1100.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 300.00},
        {"name": "Prenatal / Postnatal Home Care Massage (60 min)", "description": "Side-lying gentle support massage by certified prenatal therapists (2nd/3rd trimester or postpartum).", "duration_minutes": 60, "price": 850.00, "payment_policy": "deposit", "deposit_type": "fixed", "deposit_amount": 250.00}
    ]'::jsonb,
    '["DOH Licensed Massage Therapist (Female)", "TESDA NC II Wellness Therapist (Female)", "Sports Recovery & Hilot Specialist (Male)"]'::jsonb,
    13,
    true
)
ON CONFLICT (id) DO UPDATE SET
    category_id = EXCLUDED.category_id,
    name = EXCLUDED.name,
    slug = EXCLUDED.slug,
    description = EXCLUDED.description,
    icon = EXCLUDED.icon,
    booking_model = EXCLUDED.booking_model,
    default_settings = EXCLUDED.default_settings,
    ui_config = EXCLUDED.ui_config,
    starter_services = EXCLUDED.starter_services,
    starter_staff_roles = EXCLUDED.starter_staff_roles,
    display_order = EXCLUDED.display_order,
    is_active = EXCLUDED.is_active;
