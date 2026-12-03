-- =====================================================================
-- Gene - December, 2, 2026: Production QA Security, Data Integrity,
-- Concurrency, Timezone Availability & Atomic RPC Hardening Migration
-- Addresses Audit Findings: #7, #8, #9, #16, #24, #25, #29, #31, #33
-- =====================================================================

-- Ensure btree_gist is available for overlap exclusion constraints
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- =====================================================================
-- 1. PRIVATE STORAGE TENANT ISOLATION (RA 10173 COMPLIANCE — #7)
-- Path convention:
--   kyc-documents:    <business_id>/<staff_id>/<filename>
--   booking-evidence: <business_id>/<booking_id>/<filename>
-- =====================================================================
DO $$
BEGIN
    IF to_regclass('storage.objects') IS NOT NULL THEN
        DROP POLICY IF EXISTS "Admins manage private KYC bucket objects" ON storage.objects;
        DROP POLICY IF EXISTS "Tenant owners manage own KYC bucket objects" ON storage.objects;
        CREATE POLICY "Tenant owners manage own KYC bucket objects"
        ON storage.objects FOR ALL
        TO authenticated
        USING (
            bucket_id = 'kyc-documents'
            AND (
                EXISTS (
                    SELECT 1 FROM public.profiles p
                    WHERE p.id = auth.uid() AND p.role = 'admin'
                )
                OR EXISTS (
                    SELECT 1 FROM public.businesses b
                    WHERE b.owner_id = auth.uid()
                      AND b.id::text = (storage.foldername(name))[1]
                )
            )
        )
        WITH CHECK (
            bucket_id = 'kyc-documents'
            AND (
                EXISTS (
                    SELECT 1 FROM public.profiles p
                    WHERE p.id = auth.uid() AND p.role = 'admin'
                )
                OR EXISTS (
                    SELECT 1 FROM public.businesses b
                    WHERE b.owner_id = auth.uid()
                      AND b.id::text = (storage.foldername(name))[1]
                )
            )
        );

        DROP POLICY IF EXISTS "Participants access private booking evidence bucket" ON storage.objects;
        DROP POLICY IF EXISTS "Participants view own booking evidence objects" ON storage.objects;
        DROP POLICY IF EXISTS "Participants upload own booking evidence objects" ON storage.objects;
        DROP POLICY IF EXISTS "Owners delete own booking evidence objects" ON storage.objects;

        CREATE POLICY "Participants view own booking evidence objects"
        ON storage.objects FOR SELECT
        TO authenticated
        USING (
            bucket_id = 'booking-evidence'
            AND (
                EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
                OR EXISTS (
                    SELECT 1 FROM public.bookings bk
                    JOIN public.businesses b ON b.id = bk.business_id
                    WHERE bk.business_id::text = (storage.foldername(name))[1]
                      AND bk.id::text = (storage.foldername(name))[2]
                      AND (
                          bk.client_id = auth.uid()
                          OR b.owner_id = auth.uid()
                          OR EXISTS (
                              SELECT 1 FROM public.business_staff bs
                              WHERE bs.business_id = bk.business_id
                                AND bs.user_id = auth.uid()
                                AND bs.is_active = true
                          )
                      )
                )
            )
        );

        CREATE POLICY "Participants upload own booking evidence objects"
        ON storage.objects FOR INSERT
        TO authenticated
        WITH CHECK (
            bucket_id = 'booking-evidence'
            AND (
                EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
                OR EXISTS (
                    SELECT 1 FROM public.bookings bk
                    JOIN public.businesses b ON b.id = bk.business_id
                    WHERE bk.business_id::text = (storage.foldername(name))[1]
                      AND bk.id::text = (storage.foldername(name))[2]
                      AND (
                          bk.client_id = auth.uid()
                          OR b.owner_id = auth.uid()
                          OR EXISTS (
                              SELECT 1 FROM public.business_staff bs
                              WHERE bs.business_id = bk.business_id
                                AND bs.user_id = auth.uid()
                                AND bs.is_active = true
                          )
                      )
                )
            )
        );

        CREATE POLICY "Owners delete own booking evidence objects"
        ON storage.objects FOR DELETE
        TO authenticated
        USING (
            bucket_id = 'booking-evidence'
            AND (
                EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
                OR EXISTS (
                    SELECT 1 FROM public.businesses b
                    WHERE b.owner_id = auth.uid()
                      AND b.id::text = (storage.foldername(name))[1]
                )
            )
        );
    END IF;
END $$;

-- =====================================================================
-- 2. SCOPED PROFILES RLS (ELIMINATE GLOBAL PII DUMP — #8)
-- =====================================================================
DROP POLICY IF EXISTS "Users view profiles" ON public.profiles;
DROP POLICY IF EXISTS "Users can view all profiles" ON public.profiles;
DROP POLICY IF EXISTS "Users view own or co-transacting profiles" ON public.profiles;

CREATE POLICY "Users view own or co-transacting profiles"
ON public.profiles FOR SELECT
TO authenticated
USING (
    id = auth.uid()
    OR EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    )
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.client_id = profiles.id
          AND (
              b.owner_id = auth.uid()
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = bk.business_id
                    AND bs.user_id = auth.uid()
                    AND bs.is_active = true
              )
          )
    )
    OR EXISTS (
        SELECT 1 FROM public.business_staff bs
        JOIN public.businesses b ON b.id = bs.business_id
        WHERE bs.user_id = profiles.id AND b.owner_id = auth.uid()
    )
);

-- =====================================================================
-- 3. PROTECT BUSINESSES COMMISSION, STRIPE & RATING AGGREGATES (#8)
-- =====================================================================
CREATE OR REPLACE FUNCTION public.protect_business_privileged_fields()
RETURNS TRIGGER AS $$
DECLARE
    v_is_platform_admin BOOLEAN := false;
BEGIN
    IF auth.role() NOT IN ('anon', 'authenticated') THEN
        RETURN NEW;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    ) INTO v_is_platform_admin;

    IF v_is_platform_admin THEN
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
        NEW.rating_avg := OLD.rating_avg;
        NEW.rating_count := OLD.rating_count;
        NEW.stripe_account_id := OLD.stripe_account_id;
        NEW.stripe_charges_enabled := OLD.stripe_charges_enabled;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_protect_business_privileged_fields ON public.businesses;
CREATE TRIGGER trg_protect_business_privileged_fields
    BEFORE INSERT OR UPDATE ON public.businesses
    FOR EACH ROW EXECUTE FUNCTION public.protect_business_privileged_fields();

-- =====================================================================
-- 4. PLATFORM-ADMIN-ONLY STAFF KYC VERIFICATION PROTECTION (#31)
-- =====================================================================
CREATE OR REPLACE FUNCTION public.protect_staff_kyc_fields()
RETURNS TRIGGER AS $$
DECLARE
    v_is_platform_admin BOOLEAN := false;
BEGIN
    IF auth.role() NOT IN ('anon', 'authenticated') THEN
        RETURN NEW;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    ) INTO v_is_platform_admin;

    IF v_is_platform_admin THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.verification_status = 'verified' THEN
            NEW.verification_status := 'pending_review';
        END IF;
        NEW.verified_badges := '[]'::jsonb;
    ELSIF TG_OP = 'UPDATE' THEN
        -- Owners may only submit for review or revert to unverified; only platform admin/service_role can grant 'verified'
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

-- =====================================================================
-- 5. BOOKINGS BEFORE INSERT INTEGRITY + STALE HOLD EXPIRATION (#8, #9)
-- =====================================================================
CREATE OR REPLACE FUNCTION public.expire_stale_payment_holds()
RETURNS INTEGER AS $$
DECLARE
    v_expired_count INTEGER := 0;
BEGIN
    UPDATE public.bookings
    SET status = 'cancelled',
        cancellation_reason = COALESCE(cancellation_reason, 'Payment hold expired automatically'),
        updated_at = now()
    WHERE status = 'awaiting_payment'
      AND hold_expires_at IS NOT NULL
      AND hold_expires_at <= now();

    GET DIAGNOSTICS v_expired_count = ROW_COUNT;
    RETURN v_expired_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.expire_stale_payment_holds() FROM anon;
GRANT EXECUTE ON FUNCTION public.expire_stale_payment_holds() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.enforce_booking_insert_integrity()
RETURNS TRIGGER AS $$
DECLARE
    v_business public.businesses;
    v_service public.services;
    v_is_owner_or_staff BOOLEAN := false;
    v_nights INTEGER := 1;
    v_expected_base NUMERIC(10, 2) := 0.00;
    v_travel_fee NUMERIC(10, 2) := 0.00;
    v_expected_total NUMERIC(10, 2) := 0.00;
    v_requires_approval BOOLEAN := false;
BEGIN
    -- Automatically clear expired payment holds for this business BEFORE GiST exclusion runs (#9)
    UPDATE public.bookings
    SET status = 'cancelled',
        cancellation_reason = COALESCE(cancellation_reason, 'Payment hold expired automatically'),
        updated_at = now()
    WHERE business_id = NEW.business_id
      AND status = 'awaiting_payment'
      AND hold_expires_at IS NOT NULL
      AND hold_expires_at <= now();

    -- Trusted service_role operations pass through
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

    -- Clients cannot forge prices, paid amounts, or confirmed statuses on direct REST INSERT (#8)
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

        v_travel_fee := GREATEST(0.00, COALESCE(NEW.travel_fee, 0.00));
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

DROP TRIGGER IF EXISTS trg_enforce_booking_insert_integrity ON public.bookings;
CREATE TRIGGER trg_enforce_booking_insert_integrity
    BEFORE INSERT ON public.bookings
    FOR EACH ROW EXECUTE FUNCTION public.enforce_booking_insert_integrity();

-- Harden GiST exclusion constraints (#9): exclude 'no_show' and add date_range overlap guard
ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS no_overlapping_staff_slots;
ALTER TABLE public.bookings
ADD CONSTRAINT no_overlapping_staff_slots
EXCLUDE USING gist (
    staff_id WITH =,
    tstzrange(start_time, end_time, '[)') WITH &&
)
WHERE (
    staff_id IS NOT NULL
    AND start_time IS NOT NULL
    AND end_time IS NOT NULL
    AND status NOT IN ('cancelled', 'rejected', 'no_show')
);

ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS no_overlapping_date_range_bookings;
ALTER TABLE public.bookings
ADD CONSTRAINT no_overlapping_date_range_bookings
EXCLUDE USING gist (
    business_id WITH =,
    service_id WITH =,
    daterange(date_from, date_to, '[)') WITH &&
)
WHERE (
    booking_model = 'date_range'
    AND service_id IS NOT NULL
    AND date_from IS NOT NULL
    AND date_to IS NOT NULL
    AND date_to > date_from
    AND status NOT IN ('cancelled', 'rejected', 'no_show')
);

-- =====================================================================
-- 6. HARDEN STAFF UPDATE POLICY, CRM ACCESS & SAFETY INCIDENTS RLS (#25, #18)
-- =====================================================================
DROP POLICY IF EXISTS "Staff update assigned business bookings" ON public.bookings;
CREATE POLICY "Staff update assigned business bookings"
ON public.bookings FOR UPDATE
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = bookings.business_id
          AND bs.user_id = auth.uid()
          AND bs.is_active = true
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = bookings.business_id
          AND bs.user_id = auth.uid()
          AND bs.is_active = true
    )
);

-- Ensure client_crm_dossiers allows active staff of the business as well as owners
DO $$
BEGIN
    IF to_regclass('public.client_crm_dossiers') IS NOT NULL THEN
        DROP POLICY IF EXISTS "Staff manage business CRM dossiers" ON public.client_crm_dossiers;
        CREATE POLICY "Staff manage business CRM dossiers"
        ON public.client_crm_dossiers FOR ALL
        TO authenticated
        USING (
            EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = client_crm_dossiers.business_id
                  AND bs.user_id = auth.uid()
                  AND bs.is_active = true
            )
        )
        WITH CHECK (
            EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = client_crm_dossiers.business_id
                  AND bs.user_id = auth.uid()
                  AND bs.is_active = true
            )
        );
    END IF;
END $$;

-- Fix safety_incidents INSERT policy to verify bk.business_id = safety_incidents.business_id (#25)
DO $$
BEGIN
    IF to_regclass('public.safety_incidents') IS NOT NULL THEN
        DROP POLICY IF EXISTS "Participants create safety incidents" ON public.safety_incidents;
        CREATE POLICY "Participants create safety incidents"
        ON public.safety_incidents FOR INSERT
        TO authenticated
        WITH CHECK (
            reporter_id = auth.uid()
            AND EXISTS (
                SELECT 1 FROM public.bookings bk
                JOIN public.businesses b ON b.id = bk.business_id
                WHERE bk.id = safety_incidents.booking_id
                  AND bk.business_id = safety_incidents.business_id
                  AND (
                      bk.client_id = auth.uid()
                      OR b.owner_id = auth.uid()
                      OR EXISTS (
                          SELECT 1 FROM public.business_staff bs
                          WHERE bs.business_id = bk.business_id
                            AND bs.user_id = auth.uid()
                            AND bs.is_active = true
                      )
                  )
            )
        );
    END IF;
END $$;

-- =====================================================================
-- 7. TIMEZONE-SAFE & CAPACITY-AWARE AVAILABILITY RPCs (#16)
-- =====================================================================
-- Gene - Dec, 3, 2026: drop prior get_busy_slots_for_date return signature and 4-arg get_available_slots overload before replacing them
DROP FUNCTION IF EXISTS public.get_busy_slots_for_date(UUID, DATE, UUID);
DROP FUNCTION IF EXISTS public.get_available_slots(UUID, DATE, INT, UUID);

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
    v_tz TEXT;
BEGIN
    SELECT COALESCE(NULLIF(trim(settings->>'timezone'), ''), 'Asia/Manila')
    INTO v_tz
    FROM public.businesses
    WHERE id = p_business_id;

    v_tz := COALESCE(v_tz, 'Asia/Manila');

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
    v_weekday TEXT;
    v_day_cfg JSONB;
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

    IF p_staff_id IS NOT NULL THEN
        SELECT * INTO v_staff FROM public.business_staff
        WHERE id = p_staff_id AND business_id = p_business_id AND is_active = true;

        IF FOUND AND v_staff.schedule_override ? v_weekday THEN
            IF COALESCE((v_staff.schedule_override->v_weekday->>'is_working')::boolean, true) = false THEN
                RETURN;
            END IF;
            v_open_str := COALESCE(v_staff.schedule_override->v_weekday->>'start', v_open_str);
            v_close_str := COALESCE(v_staff.schedule_override->v_weekday->>'end', v_close_str);
            IF COALESCE((v_staff.schedule_override->v_weekday->>'has_break')::boolean, false) = true THEN
                v_break_start := ((p_date::text || ' ' || COALESCE(v_staff.schedule_override->v_weekday->>'break_start', '12:00'))::timestamp AT TIME ZONE v_tz);
                v_break_end := ((p_date::text || ' ' || COALESCE(v_staff.schedule_override->v_weekday->>'break_end', '13:00'))::timestamp AT TIME ZONE v_tz);
            END IF;
        END IF;
    ELSE
        -- Count active staff working on this weekday so "Any Specialist" uses real capacity (#16)
        SELECT GREATEST(1, COUNT(*)::int)
        INTO v_active_staff_count
        FROM public.business_staff bs
        WHERE bs.business_id = p_business_id
          AND bs.is_active = true
          AND COALESCE((bs.schedule_override->v_weekday->>'is_working')::boolean, true) = true;
    END IF;

    v_cursor := ((p_date::text || ' ' || v_open_str)::timestamp AT TIME ZONE v_tz);
    v_day_end := ((p_date::text || ' ' || v_close_str)::timestamp AT TIME ZONE v_tz);

    WHILE (v_cursor + make_interval(mins => v_duration_mins)) <= v_day_end LOOP
        v_slot_end := v_cursor + make_interval(mins => v_duration_mins);
        v_is_avail := true;

        IF v_cursor <= now() THEN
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
                  AND b.staff_id = p_staff_id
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

-- =====================================================================
-- 8. HARDENED PAYMENT, RESCHEDULE, SOS, POS & ATOMIC BUSINESS RPCs (#24, #25, #29, #33)
-- =====================================================================
-- Gene - Dec, 3, 2026: align payments schema columns for manual/POS RPCs and drop 4-arg submit_manual_payment overload
ALTER TABLE public.payments ALTER COLUMN client_id DROP NOT NULL;
ALTER TABLE public.payments
    ADD COLUMN IF NOT EXISTS stripe_checkout_session_id TEXT,
    ADD COLUMN IF NOT EXISTS platform_fee NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    ADD COLUMN IF NOT EXISTS payment_type TEXT NOT NULL DEFAULT 'full',
    ADD COLUMN IF NOT EXISTS payment_reference TEXT,
    ADD COLUMN IF NOT EXISTS payment_sender TEXT;

DROP FUNCTION IF EXISTS public.submit_manual_payment(UUID, TEXT, TEXT, TEXT);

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
    v_clean_ref TEXT;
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

    v_pay_amount := GREATEST(0.01, LEAST(COALESCE(p_amount, v_booking.amount_due, v_booking.total_price), COALESCE(v_booking.total_price, 0.01)));

    -- Always hold manual transfers in pending_verification until merchant approves (#24)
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

CREATE OR REPLACE FUNCTION public.verify_manual_payment(
    p_booking_id UUID,
    p_approve BOOLEAN,
    p_note TEXT DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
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

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (
            v_business.owner_id IS DISTINCT FROM auth.uid()
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = v_booking.business_id AND bs.user_id = auth.uid() AND bs.is_active = true
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin'
            )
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

        UPDATE public.payments
        SET payment_status = 'succeeded'
        WHERE booking_id = p_booking_id AND payment_status = 'pending';
    ELSE
        -- Set fresh 15-min hold_expires_at on rejection so GiST slot never deadlocks permanently (#9, #24)
        UPDATE public.bookings
        SET status = 'awaiting_payment',
            payment_status = 'unpaid',
            hold_expires_at = now() + interval '15 minutes',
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

-- Hardened reschedule_client_booking: blocks past times, preserves duration/nights, checks conflicts (#25)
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
    v_weekday TEXT;
    v_day_cfg JSONB;
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (v_booking.client_id IS DISTINCT FROM auth.uid() AND v_business.owner_id IS DISTINCT FROM auth.uid()) THEN
            RAISE EXCEPTION 'Forbidden: You cannot reschedule this booking.';
        END IF;
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected', 'completed', 'no_show', 'in_service', 'checked_in') THEN
        RAISE EXCEPTION 'Cannot reschedule a booking with status %.', v_booking.status;
    END IF;

    v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');

    IF v_booking.booking_model = 'slot_based' THEN
        IF p_new_start_time IS NULL OR p_new_end_time IS NULL OR p_new_end_time <= p_new_start_time THEN
            RAISE EXCEPTION 'Valid start_time and end_time are required.';
        END IF;
        IF p_new_start_time <= now() THEN
            RAISE EXCEPTION 'Cannot reschedule into the past.';
        END IF;

        IF v_booking.start_time IS NOT NULL AND v_booking.end_time IS NOT NULL THEN
            v_orig_duration := v_booking.end_time - v_booking.start_time;
            IF (p_new_end_time - p_new_start_time) <> v_orig_duration THEN
                RAISE EXCEPTION 'Rescheduled slot must keep the original service duration.';
            END IF;
        END IF;

        v_weekday := lower(trim(to_char((p_new_start_time AT TIME ZONE v_tz)::date, 'Day')));
        v_day_cfg := v_business.settings->'working_hours'->v_weekday;
        IF v_day_cfg IS NOT NULL AND COALESCE((v_day_cfg->>'is_open')::boolean, true) = false THEN
            RAISE EXCEPTION 'Business is closed on the selected day.';
        END IF;

        UPDATE public.bookings
        SET start_time = p_new_start_time,
            end_time = p_new_end_time,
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
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;
    ELSE
        -- daily model
        IF p_new_date_from IS NULL THEN
            RAISE EXCEPTION 'Valid date_from is required.';
        END IF;
        IF p_new_date_from < (now() AT TIME ZONE v_tz)::date THEN
            RAISE EXCEPTION 'Cannot reschedule into the past.';
        END IF;

        UPDATE public.bookings
        SET date_from = p_new_date_from,
            date_to = COALESCE(p_new_date_to, p_new_date_from),
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;
    END IF;

    RETURN v_booking;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- Hardened trigger_safety_sos: derive reporter_role server-side from auth.uid() (#25)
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
    v_actual_role TEXT := 'client';
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL THEN
            RAISE EXCEPTION 'Unauthorized.';
        ELSIF EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin') THEN
            v_actual_role := 'admin';
        ELSIF v_business.owner_id = auth.uid() THEN
            v_actual_role := 'owner';
        ELSIF EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.business_id = v_booking.business_id AND bs.user_id = auth.uid() AND bs.is_active = true
        ) THEN
            v_actual_role := 'staff';
        ELSIF v_booking.client_id = auth.uid() THEN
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
        p_booking_id, v_booking.business_id, auth.uid(), v_actual_role,
        p_latitude, p_longitude, NULLIF(trim(COALESCE(p_notes, '')), '')
    ) RETURNING id INTO v_incident_id;

    UPDATE public.bookings
    SET safety_status = 'sos_triggered', updated_at = now()
    WHERE id = p_booking_id;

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

-- POS Balance Collection RPC: atomically updates bookings AND inserts a payments ledger row (#29)
CREATE OR REPLACE FUNCTION public.record_pos_balance_collection(
    p_booking_id UUID,
    p_amount NUMERIC,
    p_method TEXT DEFAULT 'cash'
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_business public.businesses;
    v_collect NUMERIC(10, 2);
    v_new_paid NUMERIC(10, 2);
    v_new_due NUMERIC(10, 2);
    v_new_pay_status TEXT;
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = v_booking.business_id;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (
            v_business.owner_id IS DISTINCT FROM auth.uid()
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = v_booking.business_id AND bs.user_id = auth.uid() AND bs.is_active = true
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin'
            )
        ) THEN
            RAISE EXCEPTION 'Forbidden: Only authorized staff or owners can record POS payments.';
        END IF;
    END IF;

    v_collect := GREATEST(0.01, LEAST(COALESCE(p_amount, v_booking.amount_due), GREATEST(0.01, v_booking.amount_due)));
    v_new_paid := LEAST(v_booking.total_price, COALESCE(v_booking.amount_paid, 0.00) + v_collect);
    v_new_due := GREATEST(0.00, v_booking.total_price - v_new_paid);
    v_new_pay_status := CASE WHEN v_new_due <= 0.009 THEN 'paid_in_full' ELSE 'deposit_paid' END;

    UPDATE public.bookings
    SET payment_status = v_new_pay_status,
        amount_paid = v_new_paid,
        amount_due = v_new_due,
        hold_expires_at = NULL,
        updated_at = now()
    WHERE id = p_booking_id
    RETURNING * INTO v_booking;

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
        COALESCE(NULLIF(trim(p_method), ''), 'cash')
    );

    RETURN jsonb_build_object(
        'booking_id', v_booking.id,
        'payment_status', v_booking.payment_status,
        'amount_paid', v_booking.amount_paid,
        'amount_due', v_booking.amount_due
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.record_pos_balance_collection(UUID, NUMERIC, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.record_pos_balance_collection(UUID, NUMERIC, TEXT) TO authenticated, service_role;

-- Atomic Business + Starter Services + Staff Provisioning RPC (#33)
CREATE OR REPLACE FUNCTION public.create_business_with_starter_pack(
    p_business JSONB,
    p_services JSONB DEFAULT '[]'::jsonb,
    p_staff JSONB DEFAULT '[]'::jsonb
)
RETURNS public.businesses AS $$
DECLARE
    v_business public.businesses;
    v_srv JSONB;
    v_st JSONB;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: Authentication required.';
    END IF;

    INSERT INTO public.businesses (
        id, owner_id, template_id, name, slug, category, booking_model,
        description, address, city, latitude, longitude,
        contact_phone, contact_email, banner_url, logo_url,
        settings, ui_config, fulfillment_mode, service_area, is_active
    ) VALUES (
        COALESCE((p_business->>'id')::uuid, gen_random_uuid()),
        auth.uid(),
        NULLIF(p_business->>'template_id', '')::uuid,
        p_business->>'name',
        p_business->>'slug',
        COALESCE(p_business->>'category', 'General Services'),
        COALESCE(p_business->>'booking_model', 'slot_based'),
        p_business->>'description',
        p_business->>'address',
        p_business->>'city',
        (p_business->>'latitude')::double precision,
        (p_business->>'longitude')::double precision,
        p_business->>'contact_phone',
        p_business->>'contact_email',
        p_business->>'banner_url',
        p_business->>'logo_url',
        COALESCE(p_business->'settings', '{}'::jsonb),
        COALESCE(p_business->'ui_config', '{}'::jsonb),
        COALESCE(p_business->>'fulfillment_mode', 'in_venue'),
        COALESCE(p_business->'service_area', '{}'::jsonb),
        COALESCE((p_business->>'is_active')::boolean, true)
    )
    RETURNING * INTO v_business;

    IF jsonb_typeof(p_services) = 'array' THEN
        FOR v_srv IN SELECT * FROM jsonb_array_elements(p_services) LOOP
            INSERT INTO public.services (
                id, business_id, name, description, duration_minutes,
                price, currency, is_active, payment_policy, deposit_type, deposit_amount
            ) VALUES (
                COALESCE((v_srv->>'id')::uuid, gen_random_uuid()),
                v_business.id,
                v_srv->>'name',
                v_srv->>'description',
                GREATEST(5, COALESCE((v_srv->>'duration_minutes')::int, 30)),
                GREATEST(0, COALESCE((v_srv->>'price')::numeric, 0)),
                COALESCE(v_srv->>'currency', COALESCE(v_business.settings->>'currency', 'USD')),
                COALESCE((v_srv->>'is_active')::boolean, true),
                COALESCE(v_srv->>'payment_policy', 'pay_at_venue'),
                COALESCE(v_srv->>'deposit_type', 'fixed'),
                GREATEST(0, COALESCE((v_srv->>'deposit_amount')::numeric, 0))
            );
        END LOOP;
    END IF;

    IF jsonb_typeof(p_staff) = 'array' THEN
        FOR v_st IN SELECT * FROM jsonb_array_elements(p_staff) LOOP
            INSERT INTO public.business_staff (
                id, business_id, user_id, name, specialty, bio, avatar_url,
                schedule_override, is_active
            ) VALUES (
                COALESCE((v_st->>'id')::uuid, gen_random_uuid()),
                v_business.id,
                NULLIF(v_st->>'user_id', '')::uuid,
                v_st->>'name',
                v_st->>'specialty',
                v_st->>'bio',
                v_st->>'avatar_url',
                COALESCE(v_st->'schedule_override', '{}'::jsonb),
                COALESCE((v_st->>'is_active')::boolean, true)
            );
        END LOOP;
    END IF;

    RETURN v_business;
END;
$$ LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.create_business_with_starter_pack(JSONB, JSONB, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_business_with_starter_pack(JSONB, JSONB, JSONB) TO authenticated, service_role;

-- Enforce idempotent webhook payments on stripe_checkout_session_id (#4)
CREATE UNIQUE INDEX IF NOT EXISTS idx_payments_unique_stripe_session
    ON public.payments (stripe_checkout_session_id)
    WHERE stripe_checkout_session_id IS NOT NULL;
