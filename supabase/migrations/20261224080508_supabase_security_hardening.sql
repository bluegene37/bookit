-- Gene - Dec, 24, 2026: lock down profiles insert, cross-tenant PII/staff/booking bypasses, trusted RPC updates, atomic refund RPCs, bucket limits, and RLS grants

-- 1. Check whether the caller is an end-user PostgREST request (works with legacy JWTs and sb_publishable_ keys)
CREATE OR REPLACE FUNCTION public.is_end_user_request()
RETURNS BOOLEAN AS $$
    SELECT COALESCE(
        NULLIF(NULLIF(current_setting('role', true), ''), 'none'),
        NULLIF((SELECT auth.jwt())->>'role', '')
    ) IN ('anon', 'authenticated');
$$ LANGUAGE sql STABLE SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.is_end_user_request() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_end_user_request() TO anon, authenticated, service_role;

-- 2. Block self-assigned admin/staff roles on profiles INSERT and lock role/id on UPDATE
DROP POLICY IF EXISTS "Users can insert their own profile" ON public.profiles;
CREATE POLICY "Users can insert their own profile"
ON public.profiles FOR INSERT
TO authenticated
WITH CHECK (
    (SELECT auth.uid()) = id
    AND role IN ('client', 'business_owner')
);

CREATE OR REPLACE FUNCTION public.protect_profile_role()
RETURNS TRIGGER AS $$
BEGIN
    IF NOT public.is_end_user_request() OR public.is_platform_admin() THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.role NOT IN ('client', 'business_owner') THEN
            RAISE EXCEPTION 'Access Denied: Invalid self-assigned role.';
        END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        NEW.id := OLD.id;
        IF OLD.role IS DISTINCT FROM NEW.role THEN
            RAISE EXCEPTION 'Access Denied: Users are not permitted to alter their account role.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_protect_profile_role ON public.profiles;
CREATE TRIGGER trg_protect_profile_role
    BEFORE INSERT OR UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.protect_profile_role();

-- 3. Stop cross-tenant PII harvesting via fake walk-in bookings and forged staff links
DROP POLICY IF EXISTS "Business owners and staff can create walk-in bookings" ON public.bookings;
CREATE POLICY "Business owners and staff can create walk-in bookings"
ON public.bookings FOR INSERT
TO authenticated
WITH CHECK (
    (client_id IS NULL OR client_id = (SELECT auth.uid()))
    AND (
        EXISTS (
            SELECT 1 FROM public.businesses b
            WHERE b.id = bookings.business_id
              AND b.owner_id = (SELECT auth.uid())
        )
        OR EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = bookings.business_id
              AND bs.user_id = (SELECT auth.uid())
              AND bs.is_active = true
        )
    )
);

CREATE OR REPLACE FUNCTION public.protect_staff_kyc_fields()
RETURNS TRIGGER AS $$
BEGIN
    IF NOT public.is_end_user_request() OR public.is_platform_admin() THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.user_id IS NOT NULL AND NEW.user_id IS DISTINCT FROM (SELECT auth.uid()) THEN
            RAISE EXCEPTION 'Forbidden: Only platform administrators can link another user account as staff.';
        END IF;
        IF NEW.verification_status = 'verified' THEN
            NEW.verification_status := 'pending_review';
        END IF;
        NEW.verified_badges := '[]'::jsonb;
    ELSIF TG_OP = 'UPDATE' THEN
        NEW.business_id := OLD.business_id;
        IF NEW.user_id IS DISTINCT FROM OLD.user_id
           AND NEW.user_id IS NOT NULL
           AND NEW.user_id IS DISTINCT FROM (SELECT auth.uid()) THEN
            RAISE EXCEPTION 'Forbidden: Only platform administrators can link another user account as staff.';
        END IF;
        IF NEW.verification_status = 'verified' AND OLD.verification_status IS DISTINCT FROM 'verified' THEN
            NEW.verification_status := 'pending_review';
        END IF;
        IF NEW.verified_badges IS DISTINCT FROM OLD.verified_badges THEN
            NEW.verified_badges := OLD.verified_badges;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_protect_staff_kyc_fields ON public.business_staff;
CREATE TRIGGER trg_protect_staff_kyc_fields
    BEFORE INSERT OR UPDATE ON public.business_staff
    FOR EACH ROW EXECUTE FUNCTION public.protect_staff_kyc_fields();

CREATE OR REPLACE FUNCTION public.protect_business_privileged_fields()
RETURNS TRIGGER AS $$
BEGIN
    IF NOT public.is_end_user_request()
       OR public.is_platform_admin() THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        NEW.platform_fee_percent := 2.50;
        NEW.platform_fee_fixed := 0.30;
        NEW.rating_avg := 0.00;
        NEW.rating_count := 0;
        NEW.stripe_account_id := NULL;
        NEW.stripe_charges_enabled := false;
    ELSIF TG_OP = 'UPDATE' THEN
        NEW.owner_id := OLD.owner_id;
        NEW.platform_fee_percent := OLD.platform_fee_percent;
        NEW.platform_fee_fixed := OLD.platform_fee_fixed;
        IF current_setting('app.trusted_rating_update', true) IS DISTINCT FROM 'on' THEN
            NEW.rating_avg := OLD.rating_avg;
            NEW.rating_count := OLD.rating_count;
        END IF;
        NEW.stripe_account_id := OLD.stripe_account_id;
        NEW.stripe_charges_enabled := OLD.stripe_charges_enabled;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

CREATE OR REPLACE FUNCTION public.update_business_rating()
RETURNS TRIGGER AS $$
DECLARE
    target_business_id UUID;
BEGIN
    IF (TG_OP = 'DELETE') THEN
        target_business_id := OLD.business_id;
    ELSE
        target_business_id := NEW.business_id;
    END IF;

    BEGIN
        PERFORM set_config('app.trusted_rating_update', 'on', true);
        UPDATE public.businesses
        SET rating_avg = COALESCE((SELECT ROUND(AVG(rating)::numeric, 2) FROM public.reviews WHERE business_id = target_business_id), 0.0),
            rating_count = (SELECT COUNT(*) FROM public.reviews WHERE business_id = target_business_id),
            updated_at = now()
        WHERE id = target_business_id;
        PERFORM set_config('app.trusted_rating_update', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_rating_update', 'off', true);
        RAISE;
    END;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_protect_business_privileged_fields ON public.businesses;
CREATE TRIGGER trg_protect_business_privileged_fields
    BEFORE INSERT OR UPDATE ON public.businesses
    FOR EACH ROW EXECUTE FUNCTION public.protect_business_privileged_fields();

-- 4. Lock down staff_kyc_documents, reviews, and safety_incidents integrity
DROP POLICY IF EXISTS "Owners and admins manage staff KYC documents" ON public.staff_kyc_documents;
CREATE POLICY "Owners and admins manage staff KYC documents"
ON public.staff_kyc_documents FOR ALL
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = staff_kyc_documents.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
)
WITH CHECK (
    (
        public.is_platform_admin()
        OR EXISTS (
            SELECT 1 FROM public.businesses b
            WHERE b.id = staff_kyc_documents.business_id
              AND b.owner_id = (SELECT auth.uid())
        )
    )
    AND EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.id = staff_kyc_documents.staff_id
          AND bs.business_id = staff_kyc_documents.business_id
    )
);

CREATE OR REPLACE FUNCTION public.protect_staff_kyc_documents()
RETURNS TRIGGER AS $$
BEGIN
    IF public.is_end_user_request() AND NOT public.is_platform_admin() THEN
        IF TG_OP = 'INSERT' THEN
            NEW.verified_at := NULL;
            NEW.verified_by := NULL;
        ELSIF TG_OP = 'UPDATE' THEN
            NEW.verified_at := OLD.verified_at;
            NEW.verified_by := OLD.verified_by;
            NEW.business_id := OLD.business_id;
            NEW.staff_id := OLD.staff_id;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_protect_staff_kyc_documents ON public.staff_kyc_documents;
CREATE TRIGGER trg_protect_staff_kyc_documents
    BEFORE INSERT OR UPDATE ON public.staff_kyc_documents
    FOR EACH ROW EXECUTE FUNCTION public.protect_staff_kyc_documents();

DROP POLICY IF EXISTS "Clients can insert review for their completed booking" ON public.reviews;
CREATE POLICY "Clients can insert review for their completed booking"
ON public.reviews FOR INSERT
TO authenticated
WITH CHECK (
    client_id = (SELECT auth.uid())
    AND booking_id IS NOT NULL
    AND EXISTS (
        SELECT 1 FROM public.bookings bk
        WHERE bk.id = reviews.booking_id
          AND bk.business_id = reviews.business_id
          AND bk.client_id = (SELECT auth.uid())
          AND bk.status = 'completed'
    )
);

DROP POLICY IF EXISTS "Booking participants can report and view safety incidents" ON public.safety_incidents;
CREATE POLICY "Booking participants can report and view safety incidents"
ON public.safety_incidents FOR SELECT
TO authenticated
USING (
    reporter_id = (SELECT auth.uid())
    OR public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        WHERE bk.id = safety_incidents.booking_id
          AND bk.client_id = (SELECT auth.uid())
    )
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = safety_incidents.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
    OR EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = safety_incidents.business_id
          AND bs.user_id = (SELECT auth.uid())
          AND bs.is_active = true
    )
);

DROP POLICY IF EXISTS "Participants create safety incidents" ON public.safety_incidents;
CREATE POLICY "Participants create safety incidents"
ON public.safety_incidents FOR INSERT
TO authenticated
WITH CHECK (
    reporter_id = (SELECT auth.uid())
    AND status = 'open'
    AND resolved_by IS NULL
    AND resolved_at IS NULL
    AND EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = safety_incidents.booking_id
          AND bk.business_id = safety_incidents.business_id
          AND (
              bk.client_id = (SELECT auth.uid())
              OR b.owner_id = (SELECT auth.uid())
              OR public.is_platform_admin()
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = bk.business_id
                    AND bs.user_id = (SELECT auth.uid())
                    AND bs.is_active = true
              )
          )
    )
);

CREATE OR REPLACE FUNCTION public.enforce_safety_incident_integrity()
RETURNS TRIGGER AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_caller UUID;
BEGIN
    IF NOT public.is_end_user_request() THEN
        RETURN NEW;
    END IF;

    v_caller := (SELECT auth.uid());
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'Unauthorized.';
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = NEW.booking_id;
    IF NOT FOUND OR v_booking.business_id IS DISTINCT FROM NEW.business_id THEN
        RAISE EXCEPTION 'Invalid booking for safety incident.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    NEW.reporter_id := v_caller;
    IF public.is_platform_admin() THEN
        NEW.reporter_role := 'admin';
    ELSIF v_business.owner_id = v_caller THEN
        NEW.reporter_role := 'owner';
    ELSIF EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = v_booking.business_id
          AND bs.user_id = v_caller
          AND bs.is_active = true
    ) THEN
        NEW.reporter_role := 'staff';
    ELSIF v_booking.client_id = v_caller THEN
        NEW.reporter_role := 'client';
    ELSE
        RAISE EXCEPTION 'Forbidden: You are not a participant of this booking.';
    END IF;

    NEW.status := 'open';
    NEW.resolved_by := NULL;
    NEW.resolved_at := NULL;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_enforce_safety_incident_integrity ON public.safety_incidents;
CREATE TRIGGER trg_enforce_safety_incident_integrity
    BEFORE INSERT ON public.safety_incidents
    FOR EACH ROW EXECUTE FUNCTION public.enforce_safety_incident_integrity();

-- 5. Close booking INSERT bypasses (cross-tenant staff DoS, fake hold_expires_at, null service, travel fee, schedule checks)
CREATE OR REPLACE FUNCTION public.enforce_booking_insert_integrity()
RETURNS TRIGGER AS $$
DECLARE
    v_business public.businesses;
    v_service public.services;
    v_staff public.business_staff;
    v_caller UUID;
    v_is_owner_or_staff BOOLEAN := false;
    v_tz TEXT;
    v_today_local DATE;
    v_target_date DATE;
    v_advance_days INT;
    v_min_notice_hours INT;
    v_min_days INT;
    v_max_days INT;
    v_weekday TEXT;
    v_day_cfg JSONB;
    v_open_str TEXT;
    v_close_str TEXT;
    v_open_ts TIMESTAMPTZ;
    v_close_ts TIMESTAMPTZ;
    v_nights INT := 1;
    v_duration_mins INT := 30;
    v_expected_base NUMERIC(10, 2) := 0.00;
    v_area JSONB;
    v_free_radius DOUBLE PRECISION := 3.0;
    v_max_radius DOUBLE PRECISION := NULL;
    v_base_travel_fee NUMERIC(10, 2) := 0.00;
    v_per_km_fee NUMERIC(10, 2) := 25.00;
    v_max_travel_fee NUMERIC(10, 2) := 350.00;
    v_default_travel_fee NUMERIC(10, 2) := 100.00;
    v_addr_lat_txt TEXT;
    v_addr_lng_txt TEXT;
    v_addr_lat DOUBLE PRECISION;
    v_addr_lng DOUBLE PRECISION;
    v_dlat DOUBLE PRECISION;
    v_dlng DOUBLE PRECISION;
    v_hav_a DOUBLE PRECISION;
    v_dist_km DOUBLE PRECISION;
    v_travel_fee NUMERIC(10, 2) := 0.00;
    v_expected_total NUMERIC(10, 2) := 0.00;
    v_requires_approval BOOLEAN := false;
    v_fulfillment TEXT;
BEGIN
    -- Clear expired payment holds for this business before GiST exclusion runs
    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET status = 'cancelled',
            cancellation_reason = COALESCE(cancellation_reason, 'Payment hold expired automatically'),
            updated_at = now()
        WHERE business_id = NEW.business_id
          AND status = 'awaiting_payment'
          AND hold_expires_at IS NOT NULL
          AND hold_expires_at <= now();
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    IF NOT public.is_end_user_request() THEN
        RETURN NEW;
    END IF;

    v_caller := (SELECT auth.uid());

    SELECT * INTO v_business FROM public.businesses WHERE id = NEW.business_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Business not found.';
    END IF;

    SELECT (
        v_business.owner_id = v_caller
        OR EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = NEW.business_id
              AND bs.user_id = v_caller
              AND bs.is_active = true
        )
        OR public.is_platform_admin()
    ) INTO v_is_owner_or_staff;

    -- Verify service_id and staff_id belong to this business for all end-user inserts
    IF NEW.service_id IS NOT NULL THEN
        SELECT * INTO v_service
        FROM public.services
        WHERE id = NEW.service_id AND business_id = NEW.business_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Invalid service for this business.';
        END IF;
        IF NOT v_is_owner_or_staff AND v_service.is_active = false THEN
            RAISE EXCEPTION 'Selected service is not currently available.';
        END IF;
    END IF;

    IF NEW.staff_id IS NOT NULL THEN
        SELECT * INTO v_staff
        FROM public.business_staff
        WHERE id = NEW.staff_id AND business_id = NEW.business_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Invalid staff member for this business.';
        END IF;
        IF NOT v_is_owner_or_staff AND v_staff.is_active = false THEN
            RAISE EXCEPTION 'Selected staff member is not currently available.';
        END IF;
    END IF;

    IF NOT v_is_owner_or_staff THEN
        IF v_business.is_active = false THEN
            RAISE EXCEPTION 'Business is not accepting bookings.';
        END IF;

        IF NEW.client_id IS DISTINCT FROM v_caller THEN
            RAISE EXCEPTION 'Forbidden: client_id must match authenticated user.';
        END IF;

        IF NEW.service_id IS NULL THEN
            RAISE EXCEPTION 'A valid service is required.';
        END IF;

        NEW.booking_model := v_business.booking_model;

        IF v_business.fulfillment_mode = 'home_service' THEN
            v_fulfillment := 'home_service';
        ELSIF v_business.fulfillment_mode = 'hybrid' THEN
            v_fulfillment := COALESCE(NULLIF(trim(NEW.fulfillment_type), ''), 'in_venue');
            IF v_fulfillment NOT IN ('in_venue', 'home_service') THEN
                RAISE EXCEPTION 'Invalid fulfillment type.';
            END IF;
        ELSE
            v_fulfillment := 'in_venue';
        END IF;
        NEW.fulfillment_type := v_fulfillment;

        v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');
        v_today_local := (now() AT TIME ZONE v_tz)::date;
        v_advance_days := GREATEST(1, COALESCE((v_business.settings->>'advance_booking_days')::int, 365));
        v_min_notice_hours := GREATEST(0, COALESCE((v_business.settings->>'min_notice_hours')::int, 0));

        IF NEW.booking_model = 'slot_based' THEN
            IF NEW.start_time IS NULL THEN
                RAISE EXCEPTION 'A valid start time is required.';
            END IF;
            IF NEW.start_time <= now() THEN
                RAISE EXCEPTION 'Cannot book a slot in the past.';
            END IF;
            IF v_min_notice_hours > 0 AND NEW.start_time < (now() + make_interval(hours => v_min_notice_hours)) THEN
                RAISE EXCEPTION 'Please book at least % hour(s) in advance.', v_min_notice_hours;
            END IF;

            v_target_date := (NEW.start_time AT TIME ZONE v_tz)::date;
            IF v_target_date > (v_today_local + v_advance_days) THEN
                RAISE EXCEPTION 'Selected date is outside the advance booking window.';
            END IF;

            IF jsonb_typeof(v_business.settings->'blocked_dates') = 'array'
               AND EXISTS (
                   SELECT 1
                   FROM jsonb_array_elements_text(v_business.settings->'blocked_dates') AS bd(d)
                   WHERE bd.d = v_target_date::text
               ) THEN
                RAISE EXCEPTION 'Business is unavailable on the selected date.';
            END IF;

            v_duration_mins := GREATEST(5, COALESCE(v_service.duration_minutes, 30));
            NEW.end_time := NEW.start_time + make_interval(mins => v_duration_mins);

            v_weekday := lower(trim(to_char(v_target_date, 'Day')));
            v_day_cfg := v_business.settings->'working_hours'->v_weekday;
            IF v_day_cfg IS NOT NULL AND COALESCE((v_day_cfg->>'is_open')::boolean, true) = false THEN
                RAISE EXCEPTION 'Business is closed on the selected day.';
            END IF;

            v_open_str := COALESCE(v_day_cfg->>'open', '09:00');
            v_close_str := COALESCE(v_day_cfg->>'close', '17:00');
            v_open_ts := ((v_target_date::text || ' ' || v_open_str)::timestamp AT TIME ZONE v_tz);
            v_close_ts := ((v_target_date::text || ' ' || v_close_str)::timestamp AT TIME ZONE v_tz);
            IF NEW.start_time < v_open_ts OR NEW.end_time > v_close_ts THEN
                RAISE EXCEPTION 'Selected time is outside business working hours.';
            END IF;

            v_expected_base := GREATEST(0.00, COALESCE(v_service.price, 0.00));
        ELSIF NEW.booking_model = 'date_range' THEN
            IF NEW.date_from IS NULL OR NEW.date_to IS NULL OR NEW.date_to <= NEW.date_from THEN
                RAISE EXCEPTION 'Valid date_from and date_to are required.';
            END IF;
            IF NEW.date_from < v_today_local THEN
                RAISE EXCEPTION 'Cannot book dates in the past.';
            END IF;
            IF NEW.date_from > (v_today_local + v_advance_days) THEN
                RAISE EXCEPTION 'Selected date is outside the advance booking window.';
            END IF;

            v_nights := GREATEST(1, (NEW.date_to - NEW.date_from));
            v_min_days := GREATEST(1, COALESCE((v_business.settings->>'min_days')::int, 1));
            IF v_nights < v_min_days THEN
                RAISE EXCEPTION 'Minimum stay is % night(s).', v_min_days;
            END IF;
            IF NULLIF(trim(COALESCE(v_business.settings->>'max_days', '')), '') IS NOT NULL THEN
                v_max_days := GREATEST(v_min_days, (v_business.settings->>'max_days')::int);
                IF v_nights > v_max_days THEN
                    RAISE EXCEPTION 'Maximum stay is % night(s).', v_max_days;
                END IF;
            END IF;

            v_expected_base := ROUND((GREATEST(0.00, COALESCE(v_service.price, 0.00)) * v_nights)::numeric, 2);
        ELSE
            IF NEW.date_from IS NULL THEN
                RAISE EXCEPTION 'A valid booking date is required.';
            END IF;
            IF NEW.date_from < v_today_local THEN
                RAISE EXCEPTION 'Cannot book dates in the past.';
            END IF;
            IF NEW.date_from > (v_today_local + v_advance_days) THEN
                RAISE EXCEPTION 'Selected date is outside the advance booking window.';
            END IF;
            NEW.date_to := COALESCE(NEW.date_to, NEW.date_from);
            v_expected_base := GREATEST(0.00, COALESCE(v_service.price, 0.00));
        END IF;

        -- Compute travel fee server-side to match HomeServiceGeoHelper.calculateTravelFee
        IF v_fulfillment = 'home_service' THEN
            v_area := CASE
                WHEN v_business.service_area IS NOT NULL AND v_business.service_area <> '{}'::jsonb
                    THEN v_business.service_area
                ELSE COALESCE(v_business.settings->'service_area', '{}'::jsonb)
            END;
            v_free_radius := GREATEST(0.0::double precision, COALESCE((v_area->>'free_radius_km')::double precision, 3.0));
            v_base_travel_fee := GREATEST(0.00, COALESCE((v_area->>'base_travel_fee')::numeric, 0.00));
            v_per_km_fee := GREATEST(0.00, COALESCE((v_area->>'per_km_fee')::numeric, 25.00));
            v_max_travel_fee := GREATEST(0.00, COALESCE((v_area->>'max_travel_fee')::numeric, 350.00));
            v_default_travel_fee := GREATEST(0.00, COALESCE((v_area->>'default_travel_fee')::numeric, 100.00));
            IF NULLIF(trim(COALESCE(v_area->>'max_radius_km', '')), '') IS NOT NULL THEN
                v_max_radius := (v_area->>'max_radius_km')::double precision;
            END IF;

            v_addr_lat_txt := NULLIF(trim(COALESCE(NEW.service_address->>'latitude', '')), '');
            v_addr_lng_txt := NULLIF(trim(COALESCE(NEW.service_address->>'longitude', '')), '');

            IF v_business.latitude IS NOT NULL
               AND v_business.longitude IS NOT NULL
               AND v_addr_lat_txt IS NOT NULL
               AND v_addr_lng_txt IS NOT NULL
               AND v_addr_lat_txt ~ '^-?[0-9]+(\.[0-9]+)?$'
               AND v_addr_lng_txt ~ '^-?[0-9]+(\.[0-9]+)?$'
               AND v_addr_lat_txt::double precision BETWEEN -90 AND 90
               AND v_addr_lng_txt::double precision BETWEEN -180 AND 180 THEN
                v_addr_lat := v_addr_lat_txt::double precision;
                v_addr_lng := v_addr_lng_txt::double precision;
                v_dlat := radians(v_addr_lat - v_business.latitude);
                v_dlng := radians(v_addr_lng - v_business.longitude);
                v_hav_a := sin(v_dlat / 2.0) * sin(v_dlat / 2.0)
                    + cos(radians(v_business.latitude)) * cos(radians(v_addr_lat))
                    * sin(v_dlng / 2.0) * sin(v_dlng / 2.0);
                v_hav_a := LEAST(1.0::double precision, GREATEST(0.0::double precision, v_hav_a));
                v_dist_km := 6371.0 * 2.0 * atan2(sqrt(v_hav_a), sqrt(GREATEST(0.0::double precision, 1.0 - v_hav_a)));

                IF v_max_radius IS NOT NULL AND v_max_radius > 0 AND v_dist_km > v_max_radius THEN
                    RAISE EXCEPTION 'Service address is outside coverage radius.';
                END IF;

                IF v_dist_km <= v_free_radius THEN
                    v_travel_fee := LEAST(v_max_travel_fee, v_base_travel_fee);
                ELSE
                    v_travel_fee := LEAST(
                        v_max_travel_fee,
                        v_base_travel_fee + (ceil(v_dist_km - v_free_radius)::numeric * v_per_km_fee)
                    );
                END IF;
            ELSE
                v_travel_fee := LEAST(v_max_travel_fee, v_default_travel_fee);
            END IF;
        ELSE
            v_travel_fee := 0.00;
        END IF;

        v_expected_total := ROUND((v_expected_base + v_travel_fee)::numeric, 2);
        v_requires_approval := COALESCE((v_business.settings->>'requires_approval')::boolean, false);

        NEW.total_price := v_expected_total;
        NEW.travel_fee := ROUND(v_travel_fee::numeric, 2);
        NEW.amount_paid := 0.00;
        NEW.amount_due := v_expected_total;
        NEW.payment_status := 'unpaid';
        NEW.currency := COALESCE(NULLIF(trim(COALESCE(v_business.settings->>'currency', '')), ''), 'USD');

        -- Reset privileged or server-managed fields on direct client inserts
        NEW.admin_notes := NULL;
        NEW.payment_reference := NULL;
        NEW.payment_sender := NULL;
        NEW.checked_in_at := NULL;
        NEW.in_service_at := NULL;
        NEW.en_route_at := NULL;
        NEW.arrived_at := NULL;
        NEW.checked_out_at := NULL;
        NEW.reminder_24h_sent := NULL;
        NEW.reminder_2h_sent := NULL;
        NEW.walkin_client_name := NULL;
        NEW.safety_status := 'none';
        NEW.inspection_photos := '{}'::jsonb;

        IF v_service.payment_policy IN ('full_upfront', 'deposit', 'deposit_required') AND v_expected_total > 0 THEN
            NEW.status := 'awaiting_payment';
            NEW.hold_expires_at := now() + interval '15 minutes';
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

-- 6. Harden booking UPDATE policy and trigger (with app.trusted_booking_rpc bypass for SECURITY DEFINER RPCs)
DROP POLICY IF EXISTS "Clients can only cancel their own bookings" ON public.bookings;
CREATE POLICY "Clients can only cancel their own bookings"
ON public.bookings FOR UPDATE
TO authenticated
USING (
    client_id = (SELECT auth.uid())
    AND status NOT IN ('completed', 'in_service', 'cancelled', 'rejected', 'no_show')
)
WITH CHECK (
    client_id = (SELECT auth.uid())
    AND status = 'cancelled'
);

CREATE OR REPLACE FUNCTION public.protect_booking_financial_fields()
RETURNS TRIGGER AS $$
DECLARE
    v_caller UUID;
    v_is_owner BOOLEAN := false;
    v_is_staff BOOLEAN := false;
BEGIN
    IF NOT public.is_end_user_request()
       OR current_setting('app.trusted_booking_rpc', true) = 'on'
       OR public.is_platform_admin() THEN
        RETURN NEW;
    END IF;

    v_caller := (SELECT auth.uid());

    IF NEW.business_id IS DISTINCT FROM OLD.business_id OR NEW.client_id IS DISTINCT FROM OLD.client_id THEN
        RAISE EXCEPTION 'Changing booking ownership or business is forbidden.';
    END IF;

    IF NEW.staff_id IS DISTINCT FROM OLD.staff_id AND NEW.staff_id IS NOT NULL THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.id = NEW.staff_id AND bs.business_id = OLD.business_id
        ) THEN
            RAISE EXCEPTION 'Invalid staff member for this business.';
        END IF;
    END IF;

    IF NEW.service_id IS DISTINCT FROM OLD.service_id AND NEW.service_id IS NOT NULL THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.services s
            WHERE s.id = NEW.service_id AND s.business_id = OLD.business_id
        ) THEN
            RAISE EXCEPTION 'Invalid service for this business.';
        END IF;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = OLD.business_id AND b.owner_id = v_caller
    ) INTO v_is_owner;

    SELECT EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = OLD.business_id
          AND bs.user_id = v_caller
          AND bs.is_active = true
    ) INTO v_is_staff;

    IF NOT v_is_owner AND NOT v_is_staff THEN
        IF OLD.status IN ('completed', 'in_service', 'no_show', 'rejected', 'cancelled') THEN
            RAISE EXCEPTION 'Cannot cancel a booking with status %.', OLD.status;
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status <> 'cancelled' THEN
            RAISE EXCEPTION 'Clients are only permitted to cancel bookings.';
        END IF;
        IF NEW.service_id IS DISTINCT FROM OLD.service_id
           OR NEW.staff_id IS DISTINCT FROM OLD.staff_id
           OR NEW.booking_model IS DISTINCT FROM OLD.booking_model
           OR NEW.fulfillment_type IS DISTINCT FROM OLD.fulfillment_type
           OR NEW.start_time IS DISTINCT FROM OLD.start_time
           OR NEW.end_time IS DISTINCT FROM OLD.end_time
           OR NEW.date_from IS DISTINCT FROM OLD.date_from
           OR NEW.date_to IS DISTINCT FROM OLD.date_to
           OR NEW.total_price IS DISTINCT FROM OLD.total_price
           OR NEW.travel_fee IS DISTINCT FROM OLD.travel_fee
           OR NEW.currency IS DISTINCT FROM OLD.currency
           OR NEW.payment_status IS DISTINCT FROM OLD.payment_status
           OR NEW.amount_paid IS DISTINCT FROM OLD.amount_paid
           OR NEW.amount_due IS DISTINCT FROM OLD.amount_due
           OR NEW.hold_expires_at IS DISTINCT FROM OLD.hold_expires_at
           OR NEW.payment_method IS DISTINCT FROM OLD.payment_method
           OR NEW.payment_reference IS DISTINCT FROM OLD.payment_reference
           OR NEW.payment_sender IS DISTINCT FROM OLD.payment_sender
           OR NEW.admin_notes IS DISTINCT FROM OLD.admin_notes
           OR NEW.client_notes IS DISTINCT FROM OLD.client_notes
           OR NEW.intake_responses IS DISTINCT FROM OLD.intake_responses
           OR NEW.service_address IS DISTINCT FROM OLD.service_address
           OR NEW.arrival_pin IS DISTINCT FROM OLD.arrival_pin
           OR NEW.qr_token IS DISTINCT FROM OLD.qr_token
           OR NEW.safety_status IS DISTINCT FROM OLD.safety_status
           OR NEW.inspection_photos IS DISTINCT FROM OLD.inspection_photos
           OR NEW.checked_in_at IS DISTINCT FROM OLD.checked_in_at
           OR NEW.in_service_at IS DISTINCT FROM OLD.in_service_at
           OR NEW.en_route_at IS DISTINCT FROM OLD.en_route_at
           OR NEW.arrived_at IS DISTINCT FROM OLD.arrived_at
           OR NEW.checked_out_at IS DISTINCT FROM OLD.checked_out_at
           OR NEW.walkin_client_name IS DISTINCT FROM OLD.walkin_client_name
           OR NEW.reminder_24h_sent IS DISTINCT FROM OLD.reminder_24h_sent
           OR NEW.reminder_2h_sent IS DISTINCT FROM OLD.reminder_2h_sent THEN
            RAISE EXCEPTION 'Direct client manipulation of booking or financial columns is forbidden.';
        END IF;
    ELSIF v_is_staff AND NOT v_is_owner THEN
        IF NEW.total_price IS DISTINCT FROM OLD.total_price
           OR NEW.travel_fee IS DISTINCT FROM OLD.travel_fee
           OR NEW.currency IS DISTINCT FROM OLD.currency
           OR NEW.amount_paid IS DISTINCT FROM OLD.amount_paid
           OR NEW.amount_due IS DISTINCT FROM OLD.amount_due
           OR NEW.payment_status IS DISTINCT FROM OLD.payment_status
           OR NEW.payment_method IS DISTINCT FROM OLD.payment_method
           OR NEW.payment_reference IS DISTINCT FROM OLD.payment_reference
           OR NEW.payment_sender IS DISTINCT FROM OLD.payment_sender
           OR NEW.hold_expires_at IS DISTINCT FROM OLD.hold_expires_at
           OR NEW.service_id IS DISTINCT FROM OLD.service_id
           OR NEW.booking_model IS DISTINCT FROM OLD.booking_model
           OR NEW.fulfillment_type IS DISTINCT FROM OLD.fulfillment_type
           OR NEW.start_time IS DISTINCT FROM OLD.start_time
           OR NEW.end_time IS DISTINCT FROM OLD.end_time
           OR NEW.date_from IS DISTINCT FROM OLD.date_from
           OR NEW.date_to IS DISTINCT FROM OLD.date_to
           OR NEW.arrival_pin IS DISTINCT FROM OLD.arrival_pin
           OR NEW.qr_token IS DISTINCT FROM OLD.qr_token
           OR NEW.reminder_24h_sent IS DISTINCT FROM OLD.reminder_24h_sent
           OR NEW.reminder_2h_sent IS DISTINCT FROM OLD.reminder_2h_sent THEN
            RAISE EXCEPTION 'Forbidden: Staff cannot directly modify financial or schedule columns.';
        END IF;
    ELSIF v_is_owner THEN
        IF NEW.amount_paid IS DISTINCT FROM OLD.amount_paid
           OR NEW.amount_due IS DISTINCT FROM OLD.amount_due
           OR NEW.payment_status IS DISTINCT FROM OLD.payment_status THEN
            RAISE EXCEPTION 'Direct updates to payment ledger fields are forbidden; use payment RPCs.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- 7. Harden RPCs with trusted GUC toggle, role/amount/hold/conflict guards, and tighter grants
CREATE OR REPLACE FUNCTION public.expire_stale_payment_holds()
RETURNS INTEGER AS $$
DECLARE
    v_expired_count INTEGER := 0;
BEGIN
    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET status = 'cancelled',
            cancellation_reason = COALESCE(cancellation_reason, 'Payment hold expired automatically'),
            updated_at = now()
        WHERE status = 'awaiting_payment'
          AND hold_expires_at IS NOT NULL
          AND hold_expires_at <= now();
        GET DIAGNOSTICS v_expired_count = ROW_COUNT;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    RETURN v_expired_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.expire_stale_payment_holds() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_stale_payment_holds() TO service_role;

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

CREATE OR REPLACE FUNCTION public.verify_manual_payment(
    p_booking_id UUID,
    p_approve BOOLEAN,
    p_note TEXT DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_caller UUID;
    v_pending_amount NUMERIC(10, 2);
    v_total NUMERIC(10, 2);
    v_new_paid NUMERIC(10, 2);
    v_new_due NUMERIC(10, 2);
    v_new_pay_status TEXT;
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF v_booking.payment_status IS DISTINCT FROM 'pending_verification' THEN
        RAISE EXCEPTION 'Booking is not awaiting manual payment verification (current: %).', v_booking.payment_status;
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;
    v_caller := (SELECT auth.uid());

    IF public.is_end_user_request() THEN
        IF v_caller IS NULL OR (
            v_business.owner_id IS DISTINCT FROM v_caller
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = v_booking.business_id
                  AND bs.user_id = v_caller
                  AND bs.is_active = true
            )
            AND NOT public.is_platform_admin()
        ) THEN
            RAISE EXCEPTION 'Forbidden: Only authorized staff or business owners can verify payments.';
        END IF;
    END IF;

    v_total := COALESCE(v_booking.total_price, 0.00);

    IF p_approve THEN
        SELECT COALESCE(SUM(gross_amount), 0.00) INTO v_pending_amount
        FROM public.payments
        WHERE booking_id = p_booking_id AND payment_status = 'pending';

        IF v_pending_amount <= 0 THEN
            v_pending_amount := GREATEST(0.00, v_total - COALESCE(v_booking.amount_paid, 0.00));
        END IF;

        v_new_paid := LEAST(v_total, COALESCE(v_booking.amount_paid, 0.00) + v_pending_amount);
        v_new_due := GREATEST(0.00, v_total - v_new_paid);
        v_new_pay_status := CASE WHEN v_new_due <= 0.009 THEN 'paid_in_full' ELSE 'deposit_paid' END;

        BEGIN
            PERFORM set_config('app.trusted_booking_rpc', 'on', true);
            UPDATE public.bookings
            SET status = 'confirmed',
                payment_status = v_new_pay_status,
                amount_paid = v_new_paid,
                amount_due = v_new_due,
                hold_expires_at = NULL,
                admin_notes = COALESCE(NULLIF(trim(COALESCE(p_note, '')), ''), admin_notes),
                updated_at = now()
            WHERE id = p_booking_id
            RETURNING * INTO v_booking;
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        EXCEPTION WHEN OTHERS THEN
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
            RAISE;
        END;

        UPDATE public.payments
        SET payment_status = 'succeeded'
        WHERE booking_id = p_booking_id AND payment_status = 'pending';
    ELSE
        BEGIN
            PERFORM set_config('app.trusted_booking_rpc', 'on', true);
            UPDATE public.bookings
            SET status = 'awaiting_payment',
                payment_status = 'unpaid',
                hold_expires_at = now() + interval '15 minutes',
                admin_notes = COALESCE(NULLIF(trim(COALESCE(p_note, '')), ''), admin_notes),
                updated_at = now()
            WHERE id = p_booking_id
            RETURNING * INTO v_booking;
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        EXCEPTION WHEN OTHERS THEN
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
            RAISE;
        END;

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
                ELSE 'Your payment reference could not be verified. Please contact ' || COALESCE(v_business.name, 'the provider') || ' or resubmit within 15 minutes.'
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

CREATE OR REPLACE FUNCTION public.reschedule_client_booking(
    p_booking_id UUID,
    p_new_start_time TIMESTAMPTZ DEFAULT NULL,
    p_new_end_time TIMESTAMPTZ DEFAULT NULL,
    p_new_date_from DATE DEFAULT NULL,
    p_new_date_to DATE DEFAULT NULL
)
RETURNS public.bookings AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_staff public.business_staff;
    v_caller UUID;
    v_orig_duration INTERVAL;
    v_orig_nights INT;
    v_new_nights INT;
    v_tz TEXT;
    v_today_local DATE;
    v_target_date DATE;
    v_advance_days INT;
    v_weekday TEXT;
    v_day_cfg JSONB;
    v_staff_day JSONB;
    v_open_str TEXT;
    v_close_str TEXT;
    v_open_ts TIMESTAMPTZ;
    v_close_ts TIMESTAMPTZ;
    v_break_start TIMESTAMPTZ := NULL;
    v_break_end TIMESTAMPTZ := NULL;
    v_buffer_mins INT := 0;
    v_travel_mins INT := 0;
    v_active_staff_count INT := 1;
    v_overlap_count INT := 0;
    v_min_notice_hours INT := 0;
    v_is_staff_or_owner BOOLEAN := false;
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;
    v_caller := (SELECT auth.uid());

    v_is_staff_or_owner := (
        v_business.owner_id = v_caller
        OR public.is_platform_admin()
        OR EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = v_booking.business_id
              AND bs.user_id = v_caller
              AND bs.is_active = true
        )
    );

    IF public.is_end_user_request() THEN
        IF v_caller IS NULL OR (
            v_booking.client_id IS DISTINCT FROM v_caller
            AND NOT v_is_staff_or_owner
        ) THEN
            RAISE EXCEPTION 'Forbidden: You cannot reschedule this booking.';
        END IF;
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected', 'completed', 'no_show', 'in_service', 'checked_in') THEN
        RAISE EXCEPTION 'Cannot reschedule a booking with status %.', v_booking.status;
    END IF;

    v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');
    v_today_local := (now() AT TIME ZONE v_tz)::date;
    v_advance_days := GREATEST(1, COALESCE((v_business.settings->>'advance_booking_days')::int, 365));
    v_min_notice_hours := GREATEST(0, COALESCE((v_business.settings->>'min_notice_hours')::int, 0));

    IF v_booking.booking_model = 'slot_based' THEN
        IF p_new_start_time IS NULL OR p_new_end_time IS NULL OR p_new_end_time <= p_new_start_time THEN
            RAISE EXCEPTION 'Valid start_time and end_time are required.';
        END IF;
        IF p_new_start_time <= now() THEN
            RAISE EXCEPTION 'Cannot reschedule into the past.';
        END IF;
        IF NOT v_is_staff_or_owner AND public.is_end_user_request() AND v_min_notice_hours > 0 THEN
            IF p_new_start_time < (now() + make_interval(hours => v_min_notice_hours)) THEN
                RAISE EXCEPTION 'Please reschedule at least % hour(s) in advance.', v_min_notice_hours;
            END IF;
        END IF;

        IF v_booking.start_time IS NOT NULL AND v_booking.end_time IS NOT NULL THEN
            v_orig_duration := v_booking.end_time - v_booking.start_time;
            IF (p_new_end_time - p_new_start_time) <> v_orig_duration THEN
                RAISE EXCEPTION 'Rescheduled slot must keep the original service duration.';
            END IF;
        END IF;

        v_target_date := (p_new_start_time AT TIME ZONE v_tz)::date;
        IF NOT v_is_staff_or_owner AND public.is_end_user_request() AND v_target_date > (v_today_local + v_advance_days) THEN
            RAISE EXCEPTION 'Selected date is outside the advance booking window.';
        END IF;

        IF jsonb_typeof(v_business.settings->'blocked_dates') = 'array'
           AND EXISTS (
               SELECT 1
               FROM jsonb_array_elements_text(v_business.settings->'blocked_dates') AS bd(d)
               WHERE bd.d = v_target_date::text
           ) THEN
            RAISE EXCEPTION 'Business is unavailable on the selected date.';
        END IF;

        v_weekday := lower(trim(to_char(v_target_date, 'Day')));
        v_day_cfg := v_business.settings->'working_hours'->v_weekday;
        IF v_day_cfg IS NOT NULL AND COALESCE((v_day_cfg->>'is_open')::boolean, true) = false THEN
            RAISE EXCEPTION 'Business is closed on the selected day.';
        END IF;

        v_open_str := COALESCE(v_day_cfg->>'open', '09:00');
        v_close_str := COALESCE(v_day_cfg->>'close', '17:00');
        v_buffer_mins := GREATEST(0, COALESCE((v_business.settings->>'buffer_minutes')::int, 0));
        IF COALESCE(v_booking.fulfillment_type, 'in_venue') = 'home_service' THEN
            v_travel_mins := GREATEST(
                0,
                COALESCE(
                    (v_business.service_area->>'travel_buffer_minutes')::int,
                    (v_business.settings->>'travel_buffer_minutes')::int,
                    30
                )
            );
        END IF;

        SELECT GREATEST(1, COUNT(*)::int)
        INTO v_active_staff_count
        FROM public.business_staff bs
        WHERE bs.business_id = v_booking.business_id
          AND bs.is_active = true
          AND COALESCE((bs.schedule_override->v_weekday->>'is_working')::boolean, true) = true;

        IF v_booking.staff_id IS NOT NULL THEN
            SELECT * INTO v_staff FROM public.business_staff
            WHERE id = v_booking.staff_id
              AND business_id = v_booking.business_id
              AND is_active = true;

            IF FOUND AND v_staff.schedule_override ? v_weekday THEN
                v_staff_day := v_staff.schedule_override->v_weekday;
                IF COALESCE((v_staff_day->>'is_working')::boolean, true) = false THEN
                    RAISE EXCEPTION 'Assigned staff member is not working on the selected day.';
                END IF;
                v_open_str := COALESCE(v_staff_day->>'start', v_open_str);
                v_close_str := COALESCE(v_staff_day->>'end', v_close_str);
                IF COALESCE((v_staff_day->>'has_break')::boolean, true) = true
                   AND NULLIF(trim(COALESCE(v_staff_day->>'break_start', '')), '') IS NOT NULL
                   AND NULLIF(trim(COALESCE(v_staff_day->>'break_end', '')), '') IS NOT NULL THEN
                    v_break_start := ((v_target_date::text || ' ' || trim(v_staff_day->>'break_start'))::timestamp AT TIME ZONE v_tz);
                    v_break_end := ((v_target_date::text || ' ' || trim(v_staff_day->>'break_end'))::timestamp AT TIME ZONE v_tz);
                    IF p_new_start_time < v_break_end AND p_new_end_time > v_break_start THEN
                        RAISE EXCEPTION 'Selected time overlaps with a scheduled staff break.';
                    END IF;
                END IF;
            END IF;
        END IF;

        v_open_ts := ((v_target_date::text || ' ' || v_open_str)::timestamp AT TIME ZONE v_tz);
        v_close_ts := ((v_target_date::text || ' ' || v_close_str)::timestamp AT TIME ZONE v_tz);
        IF p_new_start_time < v_open_ts OR p_new_end_time > v_close_ts THEN
            RAISE EXCEPTION 'Selected time is outside business working hours.';
        END IF;

        IF v_booking.staff_id IS NOT NULL THEN
            SELECT COUNT(*)::int INTO v_overlap_count
            FROM public.bookings b
            WHERE b.business_id = v_booking.business_id
              AND b.id <> p_booking_id
              AND (
                  b.staff_id = v_booking.staff_id
                  OR (v_active_staff_count <= 1 AND b.staff_id IS NULL)
              )
              AND b.status NOT IN ('cancelled', 'rejected', 'no_show')
              AND NOT (
                  b.status = 'awaiting_payment'
                  AND b.hold_expires_at IS NOT NULL
                  AND b.hold_expires_at <= now()
              )
              AND b.start_time IS NOT NULL
              AND b.end_time IS NOT NULL
              AND b.start_time < (p_new_end_time + make_interval(mins => v_buffer_mins + v_travel_mins))
              AND (b.end_time + make_interval(mins => v_buffer_mins + CASE WHEN COALESCE(b.fulfillment_type, 'in_venue') = 'home_service' THEN v_travel_mins ELSE 0 END)) > p_new_start_time;

            IF v_overlap_count > 0 THEN
                RAISE EXCEPTION 'Selected time slot is no longer available.';
            END IF;
        ELSE
            SELECT COUNT(*)::int INTO v_overlap_count
            FROM public.bookings b
            WHERE b.business_id = v_booking.business_id
              AND b.id <> p_booking_id
              AND b.status NOT IN ('cancelled', 'rejected', 'no_show')
              AND NOT (
                  b.status = 'awaiting_payment'
                  AND b.hold_expires_at IS NOT NULL
                  AND b.hold_expires_at <= now()
              )
              AND b.start_time IS NOT NULL
              AND b.end_time IS NOT NULL
              AND b.start_time < (p_new_end_time + make_interval(mins => v_buffer_mins + v_travel_mins))
              AND (b.end_time + make_interval(mins => v_buffer_mins + CASE WHEN COALESCE(b.fulfillment_type, 'in_venue') = 'home_service' THEN v_travel_mins ELSE 0 END)) > p_new_start_time;

            IF v_overlap_count >= v_active_staff_count THEN
                RAISE EXCEPTION 'Selected time slot is no longer available.';
            END IF;
        END IF;

        BEGIN
            PERFORM set_config('app.trusted_booking_rpc', 'on', true);
            UPDATE public.bookings
            SET start_time = p_new_start_time,
                end_time = p_new_end_time,
                reminder_24h_sent = NULL,
                reminder_2h_sent = NULL,
                updated_at = now()
            WHERE id = p_booking_id
            RETURNING * INTO v_booking;
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        EXCEPTION WHEN OTHERS THEN
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
            RAISE;
        END;

    ELSIF v_booking.booking_model = 'date_range' THEN
        IF p_new_date_from IS NULL OR p_new_date_to IS NULL OR p_new_date_to <= p_new_date_from THEN
            RAISE EXCEPTION 'Valid date_from and date_to are required.';
        END IF;
        IF p_new_date_from < v_today_local THEN
            RAISE EXCEPTION 'Cannot reschedule stay into the past.';
        END IF;
        IF NOT v_is_staff_or_owner AND public.is_end_user_request() AND p_new_date_from > (v_today_local + v_advance_days) THEN
            RAISE EXCEPTION 'Selected date is outside the advance booking window.';
        END IF;
        IF v_booking.date_from IS NOT NULL AND v_booking.date_to IS NOT NULL THEN
            v_orig_nights := GREATEST(1, v_booking.date_to - v_booking.date_from);
            v_new_nights := GREATEST(1, p_new_date_to - p_new_date_from);
            IF v_new_nights <> v_orig_nights THEN
                RAISE EXCEPTION 'Rescheduled stay must keep the original length of % night(s).', v_orig_nights;
            END IF;
        END IF;

        BEGIN
            PERFORM set_config('app.trusted_booking_rpc', 'on', true);
            UPDATE public.bookings
            SET date_from = p_new_date_from,
                date_to = p_new_date_to,
                reminder_24h_sent = NULL,
                reminder_2h_sent = NULL,
                updated_at = now()
            WHERE id = p_booking_id
            RETURNING * INTO v_booking;
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        EXCEPTION WHEN OTHERS THEN
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
            RAISE;
        END;
    ELSE
        IF p_new_date_from IS NULL THEN
            RAISE EXCEPTION 'Valid date_from is required.';
        END IF;
        IF p_new_date_from < v_today_local THEN
            RAISE EXCEPTION 'Cannot reschedule into the past.';
        END IF;
        IF NOT v_is_staff_or_owner AND public.is_end_user_request() AND p_new_date_from > (v_today_local + v_advance_days) THEN
            RAISE EXCEPTION 'Selected date is outside the advance booking window.';
        END IF;

        BEGIN
            PERFORM set_config('app.trusted_booking_rpc', 'on', true);
            UPDATE public.bookings
            SET date_from = p_new_date_from,
                date_to = COALESCE(p_new_date_to, p_new_date_from),
                reminder_24h_sent = NULL,
                reminder_2h_sent = NULL,
                updated_at = now()
            WHERE id = p_booking_id
            RETURNING * INTO v_booking;
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        EXCEPTION WHEN OTHERS THEN
            PERFORM set_config('app.trusted_booking_rpc', 'off', true);
            RAISE;
        END;
    END IF;

    IF v_booking.client_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_booking.client_id,
            v_booking.business_id,
            v_booking.id,
            'Booking Rescheduled',
            'Your booking at ' || COALESCE(v_business.name, 'BookIt Business') || ' has been rescheduled.',
            'booking_rescheduled'
        );
    END IF;

    RETURN v_booking;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

CREATE OR REPLACE FUNCTION public.record_pos_balance_collection(
    p_booking_id UUID,
    p_amount NUMERIC,
    p_method TEXT DEFAULT 'cash'
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_caller UUID;
    v_method TEXT;
    v_collect NUMERIC(10, 2);
    v_new_paid NUMERIC(10, 2);
    v_new_due NUMERIC(10, 2);
    v_new_pay_status TEXT;
BEGIN
    v_method := COALESCE(NULLIF(trim(p_method), ''), 'cash');
    IF v_method NOT IN ('cash', 'card_terminal', 'gcash', 'maya', 'bank_transfer', 'other') THEN
        RAISE EXCEPTION 'Invalid POS payment method: %', v_method;
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected', 'no_show') THEN
        RAISE EXCEPTION 'Cannot collect payment for a % booking.', v_booking.status;
    END IF;

    IF COALESCE(v_booking.amount_due, 0.00) <= 0 THEN
        RAISE EXCEPTION 'No balance is due for this booking.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;
    v_caller := (SELECT auth.uid());

    IF public.is_end_user_request() THEN
        IF v_caller IS NULL OR (
            v_business.owner_id IS DISTINCT FROM v_caller
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = v_booking.business_id
                  AND bs.user_id = v_caller
                  AND bs.is_active = true
            )
            AND NOT public.is_platform_admin()
        ) THEN
            RAISE EXCEPTION 'Forbidden: Only authorized staff or owners can record POS payments.';
        END IF;
    END IF;

    v_collect := GREATEST(0.01, LEAST(COALESCE(p_amount, v_booking.amount_due), v_booking.amount_due));
    v_new_paid := LEAST(v_booking.total_price, COALESCE(v_booking.amount_paid, 0.00) + v_collect);
    v_new_due := GREATEST(0.00, v_booking.total_price - v_new_paid);
    v_new_pay_status := CASE WHEN v_new_due <= 0.009 THEN 'paid_in_full' ELSE 'deposit_paid' END;

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET payment_status = v_new_pay_status,
            amount_paid = v_new_paid,
            amount_due = v_new_due,
            hold_expires_at = NULL,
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
        currency, payment_type, payment_status, payment_method
    ) VALUES (
        v_booking.id,
        v_booking.business_id,
        v_booking.client_id,
        v_collect,
        0.00,
        v_collect,
        COALESCE(v_booking.currency, 'USD'),
        CASE WHEN v_new_due <= 0.009 THEN 'balance' ELSE 'deposit' END,
        'succeeded',
        v_method
    );

    RETURN jsonb_build_object(
        'booking_id', v_booking.id,
        'payment_status', v_booking.payment_status,
        'amount_paid', v_booking.amount_paid,
        'amount_due', v_booking.amount_due
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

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
    v_caller UUID;
    v_incident_id UUID;
    v_actual_role TEXT := 'client';
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;
    v_caller := (SELECT auth.uid());

    IF public.is_end_user_request() THEN
        IF v_caller IS NULL THEN
            RAISE EXCEPTION 'Unauthorized.';
        ELSIF public.is_platform_admin() THEN
            v_actual_role := 'admin';
        ELSIF v_business.owner_id = v_caller THEN
            v_actual_role := 'owner';
        ELSIF EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = v_booking.business_id
              AND bs.user_id = v_caller
              AND bs.is_active = true
        ) THEN
            v_actual_role := 'staff';
        ELSIF v_booking.client_id = v_caller THEN
            v_actual_role := 'client';
        ELSE
            RAISE EXCEPTION 'Forbidden: You are not a participant of this booking.';
        END IF;
    ELSE
        v_actual_role := CASE WHEN p_reporter_role IN ('client', 'staff', 'owner', 'admin') THEN p_reporter_role ELSE 'admin' END;
    END IF;

    INSERT INTO public.safety_incidents (
        booking_id, business_id, reporter_id, reporter_role, latitude, longitude, notes
    ) VALUES (
        p_booking_id, v_booking.business_id, v_caller, v_actual_role,
        p_latitude, p_longitude, NULLIF(trim(COALESCE(p_notes, '')), '')
    ) RETURNING id INTO v_incident_id;

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET safety_status = 'sos_triggered', updated_at = now()
        WHERE id = p_booking_id;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    IF v_business.owner_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_business.owner_id,
            v_booking.business_id,
            v_booking.id,
            'URGENT: Safety SOS Triggered',
            'A safety SOS alert was triggered by ' || v_actual_role || ' on booking #' || upper(left(v_booking.id::text, 8)) || '.',
            'safety_sos'
        );
    END IF;

    RETURN jsonb_build_object(
        'incident_id', v_incident_id,
        'booking_id', v_booking.id,
        'reporter_role', v_actual_role,
        'safety_status', 'sos_triggered'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

CREATE OR REPLACE FUNCTION public.get_business_crm_profiles(
    p_business_id UUID,
    p_limit INT DEFAULT 50,
    p_offset INT DEFAULT 0
)
RETURNS TABLE (
    client_id UUID,
    full_name TEXT,
    email TEXT,
    phone TEXT,
    avatar_url TEXT,
    total_spend NUMERIC,
    total_visits BIGINT,
    no_show_count BIGINT,
    first_visit TIMESTAMPTZ,
    last_visit TIMESTAMPTZ,
    status_tag TEXT,
    medical_flags JSONB,
    internal_staff_notes JSONB
) AS $$
DECLARE
    v_caller UUID;
BEGIN
    v_caller := (SELECT auth.uid());
    IF public.is_end_user_request() THEN
        IF v_caller IS NULL OR (
            NOT EXISTS (
                SELECT 1 FROM public.businesses b
                WHERE b.id = p_business_id AND b.owner_id = v_caller
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = p_business_id
                  AND bs.user_id = v_caller
                  AND bs.is_active = true
            )
            AND NOT public.is_platform_admin()
        ) THEN
            RAISE EXCEPTION 'Forbidden: Only authorized staff, the business owner, or platform administrator may access client CRM dossiers.';
        END IF;
    END IF;

    RETURN QUERY
    WITH agg AS (
        SELECT
            b.client_id,
            SUM(CASE WHEN b.status IN ('completed', 'confirmed', 'checked_in', 'in_service', 'en_route', 'arrived') THEN b.total_price ELSE 0 END) AS spend,
            COUNT(*) FILTER (WHERE b.status IN ('completed', 'confirmed', 'checked_in', 'in_service', 'en_route', 'arrived')) AS visits,
            COUNT(*) FILTER (WHERE b.status IN ('no_show', 'rejected')) AS no_shows,
            MIN(COALESCE(b.start_time, b.date_from::timestamptz)) AS first_v,
            MAX(COALESCE(b.start_time, b.date_from::timestamptz)) AS last_v
        FROM public.bookings b
        WHERE b.business_id = p_business_id
          AND b.client_id IS NOT NULL
        GROUP BY b.client_id
    )
    SELECT
        agg.client_id,
        COALESCE(p.full_name, 'Client') AS full_name,
        COALESCE(p.email, '') AS email,
        COALESCE(p.phone, '') AS phone,
        p.avatar_url,
        COALESCE(agg.spend, 0.00) AS total_spend,
        COALESCE(agg.visits, 0) AS total_visits,
        COALESCE(agg.no_shows, 0) AS no_show_count,
        agg.first_v AS first_visit,
        agg.last_v AS last_visit,
        COALESCE(
            d.status_tag_override,
            CASE
                WHEN COALESCE(agg.spend, 0) >= 350 OR COALESCE(agg.visits, 0) >= 3 THEN 'VIP'
                WHEN COALESCE(agg.visits, 0) >= 2 THEN 'Regular'
                WHEN agg.last_v IS NOT NULL AND (now() - agg.last_v) > INTERVAL '90 days' THEN 'Lapsed'
                ELSE 'New'
            END
        ) AS status_tag,
        COALESCE(d.medical_flags, '[]'::jsonb) AS medical_flags,
        COALESCE(d.internal_staff_notes, '[]'::jsonb) AS internal_staff_notes
    FROM agg
    LEFT JOIN public.profiles p ON p.id = agg.client_id
    LEFT JOIN public.client_crm_dossiers d
        ON d.business_id = p_business_id AND d.client_id = agg.client_id
    ORDER BY total_spend DESC
    LIMIT LEAST(GREATEST(p_limit, 1), 200)
    OFFSET GREATEST(p_offset, 0);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

CREATE OR REPLACE FUNCTION public.get_available_slots(
    p_business_id UUID,
    p_date DATE,
    p_staff_id UUID DEFAULT NULL,
    p_duration_minutes INT DEFAULT NULL,
    p_fulfillment_type TEXT DEFAULT 'in_venue',
    p_exclude_booking_id UUID DEFAULT NULL
)
RETURNS TABLE (
    slot_start TIMESTAMPTZ,
    slot_end TIMESTAMPTZ,
    is_available BOOLEAN
) AS $$
DECLARE
    v_business public.businesses;
    v_staff public.business_staff;
    v_caller UUID;
    v_tz TEXT;
    v_today_local DATE;
    v_advance_days INT;
    v_min_notice_hours INT;
    v_min_notice_cutoff TIMESTAMPTZ;
    v_weekday TEXT;
    v_day_cfg JSONB;
    v_staff_day JSONB;
    v_open_str TEXT;
    v_close_str TEXT;
    v_interval_mins INT;
    v_duration_mins INT;
    v_buffer_mins INT;
    v_travel_mins INT := 0;
    v_cursor TIMESTAMPTZ;
    v_day_end TIMESTAMPTZ;
    v_slot_end TIMESTAMPTZ;
    v_break_start TIMESTAMPTZ := NULL;
    v_break_end TIMESTAMPTZ := NULL;
    v_active_staff_count INT := 1;
    v_overlap_count INT := 0;
    v_is_avail BOOLEAN;
BEGIN
    SELECT * INTO v_business FROM public.businesses WHERE id = p_business_id;
    IF NOT FOUND THEN
        RETURN;
    END IF;

    v_caller := (SELECT auth.uid());
    IF v_business.is_active = false AND public.is_end_user_request() THEN
        IF v_caller IS NULL OR (
            v_business.owner_id IS DISTINCT FROM v_caller
            AND NOT public.is_platform_admin()
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = p_business_id
                  AND bs.user_id = v_caller
                  AND bs.is_active = true
            )
        ) THEN
            RETURN;
        END IF;
    END IF;

    v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');
    v_today_local := (now() AT TIME ZONE v_tz)::date;

    v_advance_days := GREATEST(1, COALESCE((v_business.settings->>'advance_booking_days')::int, 365));
    IF p_date > (v_today_local + v_advance_days) THEN
        RETURN;
    END IF;

    IF jsonb_typeof(v_business.settings->'blocked_dates') = 'array'
       AND EXISTS (
           SELECT 1
           FROM jsonb_array_elements_text(v_business.settings->'blocked_dates') AS bd(d)
           WHERE bd.d = p_date::text
       ) THEN
        RETURN;
    END IF;

    v_min_notice_hours := GREATEST(0, COALESCE((v_business.settings->>'min_notice_hours')::int, 0));
    v_min_notice_cutoff := now() + make_interval(hours => v_min_notice_hours);

    v_weekday := lower(trim(to_char(p_date, 'Day')));
    v_day_cfg := v_business.settings->'working_hours'->v_weekday;

    IF v_day_cfg IS NOT NULL AND COALESCE((v_day_cfg->>'is_open')::boolean, true) = false THEN
        RETURN;
    END IF;

    v_open_str := COALESCE(v_day_cfg->>'open', '09:00');
    v_close_str := COALESCE(v_day_cfg->>'close', '17:00');
    v_interval_mins := GREATEST(5, COALESCE((v_business.settings->>'slot_interval_minutes')::int, 30));
    v_duration_mins := GREATEST(5, COALESCE(p_duration_minutes, v_interval_mins));
    v_buffer_mins := GREATEST(0, COALESCE((v_business.settings->>'buffer_minutes')::int, 0));

    IF COALESCE(p_fulfillment_type, 'in_venue') = 'home_service' THEN
        v_travel_mins := GREATEST(
            0,
            COALESCE(
                (v_business.service_area->>'travel_buffer_minutes')::int,
                (v_business.settings->>'travel_buffer_minutes')::int,
                30
            )
        );
    END IF;

    SELECT GREATEST(1, COUNT(*)::int)
    INTO v_active_staff_count
    FROM public.business_staff bs
    WHERE bs.business_id = p_business_id
      AND bs.is_active = true
      AND COALESCE((bs.schedule_override->v_weekday->>'is_working')::boolean, true) = true;

    IF p_staff_id IS NOT NULL THEN
        SELECT * INTO v_staff FROM public.business_staff
        WHERE id = p_staff_id AND business_id = p_business_id AND is_active = true;

        IF FOUND AND v_staff.schedule_override ? v_weekday THEN
            v_staff_day := v_staff.schedule_override->v_weekday;
            IF COALESCE((v_staff_day->>'is_working')::boolean, true) = false THEN
                RETURN;
            END IF;
            v_open_str := COALESCE(v_staff_day->>'start', v_open_str);
            v_close_str := COALESCE(v_staff_day->>'end', v_close_str);
            IF COALESCE((v_staff_day->>'has_break')::boolean, true) = true
               AND NULLIF(trim(COALESCE(v_staff_day->>'break_start', '')), '') IS NOT NULL
               AND NULLIF(trim(COALESCE(v_staff_day->>'break_end', '')), '') IS NOT NULL THEN
                v_break_start := ((p_date::text || ' ' || trim(v_staff_day->>'break_start'))::timestamp AT TIME ZONE v_tz);
                v_break_end := ((p_date::text || ' ' || trim(v_staff_day->>'break_end'))::timestamp AT TIME ZONE v_tz);
            END IF;
        END IF;
    END IF;

    v_cursor := ((p_date::text || ' ' || v_open_str)::timestamp AT TIME ZONE v_tz);
    v_day_end := ((p_date::text || ' ' || v_close_str)::timestamp AT TIME ZONE v_tz);

    WHILE (v_cursor + make_interval(mins => v_duration_mins)) <= v_day_end LOOP
        v_slot_end := v_cursor + make_interval(mins => v_duration_mins);
        v_is_avail := true;

        IF v_cursor < v_min_notice_cutoff THEN
            v_is_avail := false;
        END IF;

        IF v_is_avail AND v_break_start IS NOT NULL AND v_break_end IS NOT NULL THEN
            IF v_cursor < v_break_end AND v_slot_end > v_break_start THEN
                v_is_avail := false;
            END IF;
        END IF;

        IF v_is_avail THEN
            IF p_staff_id IS NOT NULL THEN
                SELECT COUNT(*)::int INTO v_overlap_count
                FROM public.bookings b
                WHERE b.business_id = p_business_id
                  AND (p_exclude_booking_id IS NULL OR b.id <> p_exclude_booking_id)
                  AND (
                      b.staff_id = p_staff_id
                      OR (v_active_staff_count <= 1 AND b.staff_id IS NULL)
                  )
                  AND b.status NOT IN ('cancelled', 'rejected', 'no_show')
                  AND NOT (
                      b.status = 'awaiting_payment'
                      AND b.hold_expires_at IS NOT NULL
                      AND b.hold_expires_at <= now()
                  )
                  AND b.start_time IS NOT NULL
                  AND b.end_time IS NOT NULL
                  AND b.start_time < (v_slot_end + make_interval(mins => v_buffer_mins + v_travel_mins))
                  AND (b.end_time + make_interval(mins => v_buffer_mins + CASE WHEN COALESCE(b.fulfillment_type, 'in_venue') = 'home_service' THEN v_travel_mins ELSE 0 END)) > v_cursor;

                IF v_overlap_count > 0 THEN
                    v_is_avail := false;
                END IF;
            ELSE
                SELECT COUNT(*)::int INTO v_overlap_count
                FROM public.bookings b
                WHERE b.business_id = p_business_id
                  AND (p_exclude_booking_id IS NULL OR b.id <> p_exclude_booking_id)
                  AND b.status NOT IN ('cancelled', 'rejected', 'no_show')
                  AND NOT (
                      b.status = 'awaiting_payment'
                      AND b.hold_expires_at IS NOT NULL
                      AND b.hold_expires_at <= now()
                  )
                  AND b.start_time IS NOT NULL
                  AND b.end_time IS NOT NULL
                  AND b.start_time < (v_slot_end + make_interval(mins => v_buffer_mins + v_travel_mins))
                  AND (b.end_time + make_interval(mins => v_buffer_mins + CASE WHEN COALESCE(b.fulfillment_type, 'in_venue') = 'home_service' THEN v_travel_mins ELSE 0 END)) > v_cursor;

                IF v_overlap_count >= v_active_staff_count THEN
                    v_is_avail := false;
                END IF;
            END IF;
        END IF;

        slot_start := v_cursor;
        slot_end := v_slot_end;
        is_available := v_is_avail;
        RETURN NEXT;

        v_cursor := v_cursor + make_interval(mins => v_interval_mins);
    END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

CREATE OR REPLACE FUNCTION public.get_busy_slots_for_date(
    p_business_id UUID,
    p_date DATE,
    p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (
    start_time TIMESTAMPTZ,
    end_time TIMESTAMPTZ,
    staff_id UUID
) AS $$
DECLARE
    v_business public.businesses;
    v_caller UUID;
    v_tz TEXT;
BEGIN
    SELECT * INTO v_business FROM public.businesses WHERE id = p_business_id;
    IF NOT FOUND THEN
        RETURN;
    END IF;

    v_caller := (SELECT auth.uid());
    IF v_business.is_active = false AND public.is_end_user_request() THEN
        IF v_caller IS NULL OR (
            v_business.owner_id IS DISTINCT FROM v_caller
            AND NOT public.is_platform_admin()
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = p_business_id
                  AND bs.user_id = v_caller
                  AND bs.is_active = true
            )
        ) THEN
            RETURN;
        END IF;
    END IF;

    v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');

    RETURN QUERY
    SELECT b.start_time, b.end_time, b.staff_id
    FROM public.bookings b
    WHERE b.business_id = p_business_id
      AND b.start_time IS NOT NULL
      AND b.end_time IS NOT NULL
      AND b.status NOT IN ('cancelled', 'rejected', 'no_show')
      AND NOT (
          b.status = 'awaiting_payment'
          AND b.hold_expires_at IS NOT NULL
          AND b.hold_expires_at <= now()
      )
      AND (b.start_time AT TIME ZONE v_tz)::date = p_date
      AND (p_staff_id IS NULL OR b.staff_id = p_staff_id);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.get_busy_slots_for_date(UUID, DATE, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_busy_slots_for_date(UUID, DATE, UUID) TO authenticated, service_role;

-- 8. Atomic service_role-only refund RPCs to prevent concurrent double-refund races
CREATE OR REPLACE FUNCTION public.record_manual_refund_atomic(
    p_payment_id UUID,
    p_booking_id UUID,
    p_amount NUMERIC,
    p_reason TEXT,
    p_created_by UUID
)
RETURNS JSONB AS $$
DECLARE
    v_payment public.payments;
    v_booking public.bookings;
    v_already_refunded NUMERIC(10, 2);
    v_remaining NUMERIC(10, 2);
    v_refund_amount NUMERIC(10, 2);
    v_total_refunded_after NUMERIC(10, 2);
    v_is_full BOOLEAN;
    v_new_status TEXT;
    v_next_paid NUMERIC(10, 2);
    v_next_due NUMERIC(10, 2);
    v_refund_id UUID;
BEGIN
    SELECT * INTO v_payment FROM public.payments WHERE id = p_payment_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Payment not found.' USING ERRCODE = 'P0002';
    END IF;
    IF v_payment.booking_id IS DISTINCT FROM p_booking_id THEN
        RAISE EXCEPTION 'Payment does not belong to the specified booking.' USING ERRCODE = '42501';
    END IF;
    IF v_payment.stripe_payment_intent_id IS NOT NULL THEN
        RAISE EXCEPTION 'Stripe payments must use reserve_stripe_refund.' USING ERRCODE = '22023';
    END IF;
    IF v_payment.payment_status NOT IN ('succeeded', 'partially_refunded') THEN
        RAISE EXCEPTION 'Cannot refund a payment with status %.', v_payment.payment_status USING ERRCODE = 'P0001';
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.business_id IS DISTINCT FROM v_payment.business_id THEN
        RAISE EXCEPTION 'Booking mismatch for payment.' USING ERRCODE = '42501';
    END IF;

    SELECT COALESCE(SUM(amount), 0.00) INTO v_already_refunded
    FROM public.refunds
    WHERE payment_id = v_payment.id AND status IN ('succeeded', 'pending');

    v_remaining := ROUND(GREATEST(0.00, COALESCE(v_payment.gross_amount, 0.00) - v_already_refunded)::numeric, 2);
    IF v_remaining <= 0 THEN
        RAISE EXCEPTION 'This payment has already been fully refunded.' USING ERRCODE = 'P0001';
    END IF;

    v_refund_amount := ROUND(COALESCE(p_amount, v_remaining)::numeric, 2);
    IF v_refund_amount <= 0 OR v_refund_amount > v_remaining + 0.001 THEN
        RAISE EXCEPTION 'Refund amount must be between 0.01 and %.', v_remaining::text USING ERRCODE = '22023';
    END IF;
    v_refund_amount := LEAST(v_remaining, v_refund_amount);

    v_total_refunded_after := ROUND((v_already_refunded + v_refund_amount)::numeric, 2);
    v_is_full := v_total_refunded_after >= (COALESCE(v_payment.gross_amount, 0.00) - 0.009);
    v_new_status := CASE WHEN v_is_full THEN 'refunded' ELSE 'partially_refunded' END;

    INSERT INTO public.refunds (
        payment_id, booking_id, stripe_refund_id, amount, reason, status, created_by
    ) VALUES (
        v_payment.id,
        v_booking.id,
        NULL,
        v_refund_amount,
        left(COALESCE(NULLIF(trim(p_reason), ''), 'requested_by_customer'), 500),
        'succeeded',
        p_created_by
    ) RETURNING id INTO v_refund_id;

    UPDATE public.payments
    SET payment_status = v_new_status
    WHERE id = v_payment.id;

    v_next_paid := ROUND(GREATEST(0.00, COALESCE(v_booking.amount_paid, 0.00) - v_refund_amount)::numeric, 2);
    v_next_due := CASE
        WHEN v_booking.status IN ('cancelled', 'rejected') THEN 0.00
        ELSE ROUND(GREATEST(0.00, COALESCE(v_booking.total_price, 0.00) - v_next_paid)::numeric, 2)
    END;

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET payment_status = v_new_status,
            amount_paid = v_next_paid,
            amount_due = v_next_due,
            updated_at = now()
        WHERE id = v_booking.id;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    RETURN jsonb_build_object(
        'refund_id', v_refund_id,
        'amount_refunded', v_refund_amount,
        'status', v_new_status,
        'is_full_refund', v_is_full
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.record_manual_refund_atomic(UUID, UUID, NUMERIC, TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_manual_refund_atomic(UUID, UUID, NUMERIC, TEXT, UUID) TO service_role;

CREATE OR REPLACE FUNCTION public.reserve_stripe_refund(
    p_payment_id UUID,
    p_booking_id UUID,
    p_amount NUMERIC,
    p_reason TEXT,
    p_created_by UUID
)
RETURNS JSONB AS $$
DECLARE
    v_payment public.payments;
    v_booking public.bookings;
    v_already_refunded NUMERIC(10, 2);
    v_remaining NUMERIC(10, 2);
    v_refund_amount NUMERIC(10, 2);
    v_total_refunded_after NUMERIC(10, 2);
    v_is_full BOOLEAN;
    v_reservation_id UUID;
BEGIN
    SELECT * INTO v_payment FROM public.payments WHERE id = p_payment_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Payment not found.' USING ERRCODE = 'P0002';
    END IF;
    IF v_payment.booking_id IS DISTINCT FROM p_booking_id THEN
        RAISE EXCEPTION 'Payment does not belong to the specified booking.' USING ERRCODE = '42501';
    END IF;
    IF v_payment.stripe_payment_intent_id IS NULL THEN
        RAISE EXCEPTION 'Payment does not have a Stripe payment intent.' USING ERRCODE = '22023';
    END IF;
    IF v_payment.payment_status NOT IN ('succeeded', 'partially_refunded') THEN
        RAISE EXCEPTION 'Cannot refund a payment with status %.', v_payment.payment_status USING ERRCODE = 'P0001';
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.business_id IS DISTINCT FROM v_payment.business_id THEN
        RAISE EXCEPTION 'Booking mismatch for payment.' USING ERRCODE = '42501';
    END IF;

    SELECT COALESCE(SUM(amount), 0.00) INTO v_already_refunded
    FROM public.refunds
    WHERE payment_id = v_payment.id AND status IN ('succeeded', 'pending');

    v_remaining := ROUND(GREATEST(0.00, COALESCE(v_payment.gross_amount, 0.00) - v_already_refunded)::numeric, 2);
    IF v_remaining <= 0 THEN
        RAISE EXCEPTION 'This payment has already been fully refunded or has a refund in progress.' USING ERRCODE = 'P0001';
    END IF;

    v_refund_amount := ROUND(COALESCE(p_amount, v_remaining)::numeric, 2);
    IF v_refund_amount <= 0 OR v_refund_amount > v_remaining + 0.001 THEN
        RAISE EXCEPTION 'Refund amount must be between 0.01 and %.', v_remaining::text USING ERRCODE = '22023';
    END IF;
    v_refund_amount := LEAST(v_remaining, v_refund_amount);

    v_total_refunded_after := ROUND((v_already_refunded + v_refund_amount)::numeric, 2);
    v_is_full := v_total_refunded_after >= (COALESCE(v_payment.gross_amount, 0.00) - 0.009);

    INSERT INTO public.refunds (
        payment_id, booking_id, stripe_refund_id, amount, reason, status, created_by
    ) VALUES (
        v_payment.id,
        v_booking.id,
        NULL,
        v_refund_amount,
        left(COALESCE(NULLIF(trim(p_reason), ''), 'requested_by_customer'), 500),
        'pending',
        p_created_by
    ) RETURNING id INTO v_reservation_id;

    RETURN jsonb_build_object(
        'reservation_id', v_reservation_id,
        'refund_amount', v_refund_amount,
        'is_full_refund', v_is_full,
        'currency', upper(COALESCE(v_payment.currency, 'USD'))
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.reserve_stripe_refund(UUID, UUID, NUMERIC, TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reserve_stripe_refund(UUID, UUID, NUMERIC, TEXT, UUID) TO service_role;

CREATE OR REPLACE FUNCTION public.finalize_stripe_refund(
    p_reservation_id UUID,
    p_stripe_refund_id TEXT,
    p_success BOOLEAN
)
RETURNS JSONB AS $$
DECLARE
    v_res public.refunds;
    v_existing public.refunds;
    v_payment public.payments;
    v_booking public.bookings;
    v_succeeded_total NUMERIC(10, 2);
    v_is_full BOOLEAN;
    v_new_status TEXT;
    v_next_paid NUMERIC(10, 2);
    v_next_due NUMERIC(10, 2);
BEGIN
    SELECT * INTO v_res FROM public.refunds WHERE id = p_reservation_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Refund reservation not found.' USING ERRCODE = 'P0002';
    END IF;

    IF v_res.status <> 'pending' THEN
        SELECT * INTO v_payment FROM public.payments WHERE id = v_res.payment_id;
        RETURN jsonb_build_object(
            'finalized', true,
            'already_reconciled', true,
            'refund_id', v_res.id,
            'amount_refunded', v_res.amount,
            'status', COALESCE(v_payment.payment_status, v_res.status),
            'is_full_refund', (COALESCE(v_payment.payment_status, '') = 'refunded')
        );
    END IF;

    IF NOT p_success THEN
        UPDATE public.refunds SET status = 'failed' WHERE id = p_reservation_id;
        RETURN jsonb_build_object('finalized', false, 'refund_id', p_reservation_id);
    END IF;

    SELECT * INTO v_payment FROM public.payments WHERE id = v_res.payment_id FOR UPDATE;
    SELECT * INTO v_booking FROM public.bookings WHERE id = v_res.booking_id FOR UPDATE;

    -- If charge.refunded webhook already inserted this stripe_refund_id, drop the duplicate pending row
    IF p_stripe_refund_id IS NOT NULL AND trim(p_stripe_refund_id) <> '' THEN
        SELECT * INTO v_existing
        FROM public.refunds
        WHERE stripe_refund_id = p_stripe_refund_id
          AND id <> p_reservation_id
        LIMIT 1;

        IF FOUND THEN
            DELETE FROM public.refunds WHERE id = p_reservation_id;
            RETURN jsonb_build_object(
                'finalized', true,
                'already_reconciled', true,
                'refund_id', v_existing.id,
                'amount_refunded', v_existing.amount,
                'status', v_payment.payment_status,
                'is_full_refund', (v_payment.payment_status = 'refunded')
            );
        END IF;
    END IF;

    UPDATE public.refunds
    SET status = 'succeeded',
        stripe_refund_id = NULLIF(trim(COALESCE(p_stripe_refund_id, '')), '')
    WHERE id = p_reservation_id;

    SELECT COALESCE(SUM(amount), 0.00) INTO v_succeeded_total
    FROM public.refunds
    WHERE payment_id = v_payment.id AND status = 'succeeded';

    v_is_full := v_succeeded_total >= (COALESCE(v_payment.gross_amount, 0.00) - 0.009);
    v_new_status := CASE WHEN v_is_full THEN 'refunded' ELSE 'partially_refunded' END;

    UPDATE public.payments
    SET payment_status = v_new_status
    WHERE id = v_payment.id;

    v_next_paid := ROUND(GREATEST(0.00, COALESCE(v_booking.amount_paid, 0.00) - v_res.amount)::numeric, 2);
    v_next_due := CASE
        WHEN v_booking.status IN ('cancelled', 'rejected') THEN 0.00
        ELSE ROUND(GREATEST(0.00, COALESCE(v_booking.total_price, 0.00) - v_next_paid)::numeric, 2)
    END;

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET payment_status = v_new_status,
            amount_paid = v_next_paid,
            amount_due = v_next_due,
            updated_at = now()
        WHERE id = v_booking.id;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    RETURN jsonb_build_object(
        'finalized', true,
        'already_reconciled', false,
        'refund_id', v_res.id,
        'amount_refunded', v_res.amount,
        'status', v_new_status,
        'is_full_refund', v_is_full
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.finalize_stripe_refund(UUID, TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.finalize_stripe_refund(UUID, TEXT, BOOLEAN) TO service_role;

-- 9. Enforce file size and MIME allowlists on private storage buckets
DO $$
BEGIN
    IF to_regclass('storage.buckets') IS NOT NULL THEN
        INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
        VALUES (
            'kyc-documents',
            'kyc-documents',
            false,
            10485760,
            ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
        )
        ON CONFLICT (id) DO UPDATE SET
            public = false,
            file_size_limit = 10485760,
            allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf'];

        INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
        VALUES (
            'booking-evidence',
            'booking-evidence',
            false,
            10485760,
            ARRAY['image/jpeg', 'image/png', 'image/webp']
        )
        ON CONFLICT (id) DO UPDATE SET
            public = false,
            file_size_limit = 10485760,
            allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp'];
    END IF;
END $$;

-- 10. Wrap auth.uid() in SELECT across remaining RLS policies, drop redundant CRM policy, and add admin read on payments/refunds
DROP POLICY IF EXISTS "Public read active businesses" ON public.businesses;
CREATE POLICY "Public read active businesses"
ON public.businesses FOR SELECT
USING (
    is_active = true
    OR owner_id = (SELECT auth.uid())
    OR public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = businesses.id
          AND bs.user_id = (SELECT auth.uid())
          AND bs.is_active = true
    )
);

DROP POLICY IF EXISTS "Business owners can create businesses" ON public.businesses;
CREATE POLICY "Business owners can create businesses"
ON public.businesses FOR INSERT
TO authenticated
WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Active staff are publicly viewable" ON public.business_staff;
CREATE POLICY "Active staff are publicly viewable"
ON public.business_staff FOR SELECT
USING (
    is_active = true
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_staff.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Active services are publicly viewable" ON public.services;
CREATE POLICY "Active services are publicly viewable"
ON public.services FOR SELECT
USING (
    is_active = true
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = services.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Clients can view their own bookings" ON public.bookings;
CREATE POLICY "Clients can view their own bookings"
ON public.bookings FOR SELECT
TO authenticated
USING (
    client_id = (SELECT auth.uid())
    OR public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = bookings.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Assigned staff can view business bookings" ON public.bookings;
CREATE POLICY "Assigned staff can view business bookings"
ON public.bookings FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = bookings.business_id
          AND bs.user_id = (SELECT auth.uid())
          AND bs.is_active = true
    )
);

DROP POLICY IF EXISTS "Clients can create bookings" ON public.bookings;
CREATE POLICY "Clients can create bookings"
ON public.bookings FOR INSERT
TO authenticated
WITH CHECK (client_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Staff update assigned business bookings" ON public.bookings;
CREATE POLICY "Staff update assigned business bookings"
ON public.bookings FOR UPDATE
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = bookings.business_id
          AND bs.user_id = (SELECT auth.uid())
          AND bs.is_active = true
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = bookings.business_id
          AND bs.user_id = (SELECT auth.uid())
          AND bs.is_active = true
    )
);

DROP POLICY IF EXISTS "Users can view their own notifications" ON public.notifications;
CREATE POLICY "Users can view their own notifications"
ON public.notifications FOR SELECT
TO authenticated
USING (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Users can view their own payments" ON public.payments;
CREATE POLICY "Users can view their own payments"
ON public.payments FOR SELECT
TO authenticated
USING (
    client_id = (SELECT auth.uid())
    OR public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = payments.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Users can view their own refunds" ON public.refunds;
CREATE POLICY "Users can view their own refunds"
ON public.refunds FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        WHERE bk.id = refunds.booking_id
          AND (
              bk.client_id = (SELECT auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.businesses b
                  WHERE b.id = bk.business_id
                    AND b.owner_id = (SELECT auth.uid())
              )
          )
    )
);

DROP POLICY IF EXISTS "Business owners can view their client CRM dossiers" ON public.client_crm_dossiers;
DROP POLICY IF EXISTS "Business owners can manage their client CRM dossiers" ON public.client_crm_dossiers;
CREATE POLICY "Business owners can manage their client CRM dossiers"
ON public.client_crm_dossiers FOR ALL
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = client_crm_dossiers.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
)
WITH CHECK (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = client_crm_dossiers.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Staff manage business CRM dossiers" ON public.client_crm_dossiers;
CREATE POLICY "Staff manage business CRM dossiers"
ON public.client_crm_dossiers FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = client_crm_dossiers.business_id
          AND bs.user_id = (SELECT auth.uid())
          AND bs.is_active = true
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = client_crm_dossiers.business_id
          AND bs.user_id = (SELECT auth.uid())
          AND bs.is_active = true
    )
);
