-- Gene - Dec, 23, 2026: fix profiles RLS recursion, close stale permissive policies, restore slot notice/blocked-date guards, add CRM/payment/reschedule fixes, and add missing indexes

-- 1. Helper for platform admin checks without recursing into public.profiles RLS
CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS BOOLEAN AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.profiles
        WHERE id = (SELECT auth.uid())
          AND role = 'admin'
    );
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated, service_role;

-- 2. Replace stale public profiles dump policy and recursive self-query policy
DROP POLICY IF EXISTS "Public profiles are viewable by authenticated users" ON public.profiles;
DROP POLICY IF EXISTS "Users view profiles" ON public.profiles;
DROP POLICY IF EXISTS "Users can view all profiles" ON public.profiles;
DROP POLICY IF EXISTS "Users view own or co-transacting profiles" ON public.profiles;

CREATE POLICY "Users view own or co-transacting profiles"
ON public.profiles FOR SELECT
TO authenticated
USING (
    id = (SELECT auth.uid())
    OR public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.client_id = profiles.id
          AND (
              b.owner_id = (SELECT auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = bk.business_id
                    AND bs.user_id = (SELECT auth.uid())
                    AND bs.is_active = true
              )
          )
    )
    OR EXISTS (
        SELECT 1 FROM public.business_staff bs
        JOIN public.businesses b ON b.id = bs.business_id
        WHERE bs.user_id = profiles.id
          AND b.owner_id = (SELECT auth.uid())
    )
);

-- 3. Drop stale permissive policies and require WITH CHECK on every UPDATE and ALL policy
DROP POLICY IF EXISTS "Assigned staff can update operational booking status" ON public.bookings;
DROP POLICY IF EXISTS "Booking participants can insert safety incidents" ON public.safety_incidents;

DROP POLICY IF EXISTS "Users can update their own profile" ON public.profiles;
CREATE POLICY "Users can update their own profile"
ON public.profiles FOR UPDATE
TO authenticated
USING ((SELECT auth.uid()) = id)
WITH CHECK ((SELECT auth.uid()) = id);

DROP POLICY IF EXISTS "Business owners can update their own business" ON public.businesses;
CREATE POLICY "Business owners can update their own business"
ON public.businesses FOR UPDATE
TO authenticated
USING ((SELECT auth.uid()) = owner_id)
WITH CHECK ((SELECT auth.uid()) = owner_id);

DROP POLICY IF EXISTS "Business owners can manage staff" ON public.business_staff;
CREATE POLICY "Business owners can manage staff"
ON public.business_staff FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_staff.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_staff.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Business owners can manage services" ON public.services;
CREATE POLICY "Business owners can manage services"
ON public.services FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = services.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = services.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Business owners can update their bookings" ON public.bookings;
CREATE POLICY "Business owners can update their bookings"
ON public.bookings FOR UPDATE
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = bookings.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = bookings.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Users can update their own notifications" ON public.notifications;
CREATE POLICY "Users can update their own notifications"
ON public.notifications FOR UPDATE
TO authenticated
USING ((SELECT auth.uid()) = user_id)
WITH CHECK ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "Owners and admins resolve safety incidents" ON public.safety_incidents;
CREATE POLICY "Owners and admins resolve safety incidents"
ON public.safety_incidents FOR UPDATE
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = safety_incidents.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
)
WITH CHECK (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = safety_incidents.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Admins full access to categories" ON public.business_categories;
CREATE POLICY "Admins full access to categories"
ON public.business_categories FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

DROP POLICY IF EXISTS "Admins full access to templates" ON public.business_templates;
CREATE POLICY "Admins full access to templates"
ON public.business_templates FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

DROP POLICY IF EXISTS "Admins manage platform settings" ON public.platform_settings;
CREATE POLICY "Admins manage platform settings"
ON public.platform_settings FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

-- Keep storage policies off direct public.profiles queries too
DO $$
BEGIN
    IF to_regclass('storage.objects') IS NOT NULL THEN
        DROP POLICY IF EXISTS "Tenant owners manage own KYC bucket objects" ON storage.objects;
        CREATE POLICY "Tenant owners manage own KYC bucket objects"
        ON storage.objects FOR ALL
        TO authenticated
        USING (
            bucket_id = 'kyc-documents'
            AND (
                public.is_platform_admin()
                OR EXISTS (
                    SELECT 1 FROM public.businesses b
                    WHERE b.owner_id = (SELECT auth.uid())
                      AND b.id::text = (storage.foldername(name))[1]
                )
            )
        )
        WITH CHECK (
            bucket_id = 'kyc-documents'
            AND (
                public.is_platform_admin()
                OR EXISTS (
                    SELECT 1 FROM public.businesses b
                    WHERE b.owner_id = (SELECT auth.uid())
                      AND b.id::text = (storage.foldername(name))[1]
                )
            )
        );

        DROP POLICY IF EXISTS "Participants view own booking evidence objects" ON storage.objects;
        CREATE POLICY "Participants view own booking evidence objects"
        ON storage.objects FOR SELECT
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
        );

        DROP POLICY IF EXISTS "Participants upload own booking evidence objects" ON storage.objects;
        CREATE POLICY "Participants upload own booking evidence objects"
        ON storage.objects FOR INSERT
        TO authenticated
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

        DROP POLICY IF EXISTS "Owners delete own booking evidence objects" ON storage.objects;
        CREATE POLICY "Owners delete own booking evidence objects"
        ON storage.objects FOR DELETE
        TO authenticated
        USING (
            bucket_id = 'booking-evidence'
            AND (
                public.is_platform_admin()
                OR EXISTS (
                    SELECT 1 FROM public.businesses b
                    WHERE b.owner_id = (SELECT auth.uid())
                      AND b.id::text = (storage.foldername(name))[1]
                )
            )
        );
    END IF;
END $$;

-- 4. Update get_available_slots: restore min_notice_hours, enforce advance_booking_days & blocked_dates, handle legacy staff breaks and unassigned single-staff bookings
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

    v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');
    v_today_local := (now() AT TIME ZONE v_tz)::date;

    -- Skip dates beyond the configured advance booking window
    v_advance_days := GREATEST(1, COALESCE((v_business.settings->>'advance_booking_days')::int, 365));
    IF p_date > (v_today_local + v_advance_days) THEN
        RETURN;
    END IF;

    -- Skip holiday or blackout dates stored in settings.blocked_dates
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
            -- Honor explicit has_break=true as well as legacy rows that only set break_start/break_end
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

GRANT EXECUTE ON FUNCTION public.get_available_slots(UUID, DATE, UUID, INT, TEXT, UUID) TO anon, authenticated, service_role;

-- 5. Update reschedule_client_booking: allow staff/admin, check working hours & min notice for clients, reset reminders, send notification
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
    v_orig_duration INTERVAL;
    v_orig_nights INT;
    v_new_nights INT;
    v_tz TEXT;
    v_target_date DATE;
    v_weekday TEXT;
    v_day_cfg JSONB;
    v_open_str TEXT;
    v_close_str TEXT;
    v_open_ts TIMESTAMPTZ;
    v_close_ts TIMESTAMPTZ;
    v_min_notice_hours INT := 0;
    v_is_staff_or_owner BOOLEAN := false;
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    v_is_staff_or_owner := (
        v_business.owner_id = (SELECT auth.uid())
        OR public.is_platform_admin()
        OR EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = v_booking.business_id
              AND bs.user_id = (SELECT auth.uid())
              AND bs.is_active = true
        )
    );

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF (SELECT auth.uid()) IS NULL OR (
            v_booking.client_id IS DISTINCT FROM (SELECT auth.uid())
            AND NOT v_is_staff_or_owner
        ) THEN
            RAISE EXCEPTION 'Forbidden: You cannot reschedule this booking.';
        END IF;
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected', 'completed', 'no_show', 'in_service', 'checked_in') THEN
        RAISE EXCEPTION 'Cannot reschedule a booking with status %.', v_booking.status;
    END IF;

    v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');
    v_min_notice_hours := GREATEST(0, COALESCE((v_business.settings->>'min_notice_hours')::int, 0));

    IF v_booking.booking_model = 'slot_based' THEN
        IF p_new_start_time IS NULL OR p_new_end_time IS NULL OR p_new_end_time <= p_new_start_time THEN
            RAISE EXCEPTION 'Valid start_time and end_time are required.';
        END IF;
        IF p_new_start_time <= now() THEN
            RAISE EXCEPTION 'Cannot reschedule into the past.';
        END IF;
        IF NOT v_is_staff_or_owner AND auth.role() IN ('anon', 'authenticated') AND v_min_notice_hours > 0 THEN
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
        v_open_ts := ((v_target_date::text || ' ' || v_open_str)::timestamp AT TIME ZONE v_tz);
        v_close_ts := ((v_target_date::text || ' ' || v_close_str)::timestamp AT TIME ZONE v_tz);
        IF p_new_start_time < v_open_ts OR p_new_end_time > v_close_ts THEN
            RAISE EXCEPTION 'Selected time is outside business working hours.';
        END IF;

        UPDATE public.bookings
        SET start_time = p_new_start_time,
            end_time = p_new_end_time,
            reminder_24h_sent = NULL,
            reminder_2h_sent = NULL,
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;

    ELSIF v_booking.booking_model = 'date_range' THEN
        IF p_new_date_from IS NULL OR p_new_date_to IS NULL OR p_new_date_to <= p_new_date_from THEN
            RAISE EXCEPTION 'Valid date_from and date_to are required.';
        END IF;
        IF p_new_date_from < (now() AT TIME ZONE v_tz)::date THEN
            RAISE EXCEPTION 'Cannot reschedule stay into the past.';
        END IF;
        IF v_booking.date_from IS NOT NULL AND v_booking.date_to IS NOT NULL THEN
            v_orig_nights := GREATEST(1, v_booking.date_to - v_booking.date_from);
            v_new_nights := GREATEST(1, p_new_date_to - p_new_date_from);
            IF v_new_nights <> v_orig_nights THEN
                RAISE EXCEPTION 'Rescheduled stay must keep the original length of % night(s).', v_orig_nights;
            END IF;
        END IF;

        UPDATE public.bookings
        SET date_from = p_new_date_from,
            date_to = p_new_date_to,
            reminder_24h_sent = NULL,
            reminder_2h_sent = NULL,
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;
    ELSE
        IF p_new_date_from IS NULL THEN
            RAISE EXCEPTION 'Valid date_from is required.';
        END IF;
        IF p_new_date_from < (now() AT TIME ZONE v_tz)::date THEN
            RAISE EXCEPTION 'Cannot reschedule into the past.';
        END IF;

        UPDATE public.bookings
        SET date_from = p_new_date_from,
            date_to = COALESCE(p_new_date_to, p_new_date_from),
            reminder_24h_sent = NULL,
            reminder_2h_sent = NULL,
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;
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

-- 6. Prevent duplicate pending manual payment rows on retries
CREATE UNIQUE INDEX IF NOT EXISTS idx_payments_unique_pending_booking_ref
    ON public.payments (booking_id, payment_reference)
    WHERE payment_status = 'pending' AND payment_reference IS NOT NULL;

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
    v_existing_pending_id UUID;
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
        IF (SELECT auth.uid()) IS NULL OR (
            v_booking.client_id IS DISTINCT FROM (SELECT auth.uid())
            AND v_business.owner_id IS DISTINCT FROM (SELECT auth.uid())
            AND NOT public.is_platform_admin()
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

-- 7. Update get_business_crm_profiles: include no_show, allow active staff, exclude NULL walk-in client_id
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
BEGIN
    IF auth.role() IN ('anon', 'authenticated') THEN
        IF (SELECT auth.uid()) IS NULL OR (
            NOT EXISTS (
                SELECT 1 FROM public.businesses b
                WHERE b.id = p_business_id AND b.owner_id = (SELECT auth.uid())
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = p_business_id
                  AND bs.user_id = (SELECT auth.uid())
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

-- 8. Missing indexes for RLS lookups, FK joins, and hot queries
CREATE INDEX IF NOT EXISTS idx_business_staff_user_active
    ON public.business_staff (user_id, business_id)
    WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_bookings_staff_start
    ON public.bookings (staff_id, start_time)
    WHERE staff_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_bookings_awaiting_hold_expires
    ON public.bookings (hold_expires_at)
    WHERE status = 'awaiting_payment' AND hold_expires_at IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_payments_booking_status
    ON public.payments (booking_id, payment_status);

CREATE INDEX IF NOT EXISTS idx_payments_client_id
    ON public.payments (client_id);

CREATE INDEX IF NOT EXISTS idx_refunds_payment_id
    ON public.refunds (payment_id);

CREATE INDEX IF NOT EXISTS idx_safety_incidents_booking
    ON public.safety_incidents (booking_id);

CREATE INDEX IF NOT EXISTS idx_safety_incidents_business_status
    ON public.safety_incidents (business_id, status);

CREATE INDEX IF NOT EXISTS idx_staff_kyc_documents_staff
    ON public.staff_kyc_documents (staff_id);

CREATE INDEX IF NOT EXISTS idx_staff_kyc_documents_business
    ON public.staff_kyc_documents (business_id);

-- 9. Lock down SECURITY DEFINER and mutating RPC execute grants explicitly
REVOKE EXECUTE ON FUNCTION public.verify_manual_payment(UUID, BOOLEAN, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_manual_payment(UUID, BOOLEAN, TEXT) TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.trigger_safety_sos(UUID, TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.trigger_safety_sos(UUID, TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.reschedule_client_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, DATE, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reschedule_client_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, DATE, DATE) TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_manual_payment(UUID, TEXT, TEXT, TEXT, NUMERIC) TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.record_pos_balance_collection(UUID, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_pos_balance_collection(UUID, NUMERIC, TEXT) TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.expire_stale_payment_holds() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.expire_stale_payment_holds() TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.get_business_crm_profiles(UUID, INT, INT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_business_crm_profiles(UUID, INT, INT) TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.create_business_with_starter_pack(JSONB, JSONB, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_business_with_starter_pack(JSONB, JSONB, JSONB) TO authenticated, service_role;

-- 10. Point default standee public_base_url to bookit.genexis.dev
UPDATE public.platform_settings
SET value = jsonb_set(value, '{public_base_url}', '"https://bookit.genexis.dev"'::jsonb, true),
    updated_at = now()
WHERE key = 'standee_presets'
  AND (value->>'public_base_url' IS NULL OR value->>'public_base_url' = 'https://bookit.app');
