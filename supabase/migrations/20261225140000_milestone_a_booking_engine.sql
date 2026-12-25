-- Gene - Dec, 25, 2026: Milestone A booking engine tables, RLS, triggers, and atomic RPCs (multi-service cart, staff blockouts, waitlist cascade, promo codes, recurring series)

-- 1. Recurring booking series
CREATE TABLE IF NOT EXISTS public.recurring_series (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    frequency TEXT NOT NULL CHECK (frequency IN ('weekly', 'biweekly', 'monthly')),
    occurrence_count INT NOT NULL CHECK (occurrence_count >= 2 AND occurrence_count <= 12),
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'cancelled', 'completed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. Promo and voucher codes
CREATE TABLE IF NOT EXISTS public.promo_codes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    code TEXT NOT NULL,
    description TEXT,
    discount_type TEXT NOT NULL CHECK (discount_type IN ('percentage', 'fixed')),
    discount_value NUMERIC(10, 2) NOT NULL CHECK (discount_value > 0),
    min_spend NUMERIC(10, 2) NOT NULL DEFAULT 0.00 CHECK (min_spend >= 0),
    max_discount NUMERIC(10, 2) CHECK (max_discount IS NULL OR max_discount > 0),
    max_uses INT CHECK (max_uses IS NULL OR max_uses > 0),
    max_uses_per_client INT NOT NULL DEFAULT 1 CHECK (max_uses_per_client > 0),
    current_uses INT NOT NULL DEFAULT 0 CHECK (current_uses >= 0),
    applicable_service_ids UUID[],
    starts_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_promo_percentage_cap CHECK (
        discount_type <> 'percentage' OR discount_value <= 100
    )
);

-- 3. Additive booking columns for multi-service totals, promos, and recurring series
ALTER TABLE public.bookings
    ADD COLUMN IF NOT EXISTS subtotal_amount NUMERIC(10, 2) NOT NULL DEFAULT 0.00 CHECK (subtotal_amount >= 0),
    ADD COLUMN IF NOT EXISTS discount_amount NUMERIC(10, 2) NOT NULL DEFAULT 0.00 CHECK (discount_amount >= 0),
    ADD COLUMN IF NOT EXISTS promo_code_id UUID REFERENCES public.promo_codes(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS promo_code_snapshot TEXT,
    ADD COLUMN IF NOT EXISTS series_id UUID REFERENCES public.recurring_series(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS series_index INT CHECK (series_index IS NULL OR series_index >= 1);

-- 4. Multi-service cart items attached to a booking
CREATE TABLE IF NOT EXISTS public.booking_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    service_id UUID NOT NULL REFERENCES public.services(id) ON DELETE RESTRICT,
    service_name_snapshot TEXT NOT NULL,
    duration_minutes INT NOT NULL CHECK (duration_minutes > 0),
    unit_price NUMERIC(10, 2) NOT NULL CHECK (unit_price >= 0),
    sort_order INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 5. Staff PTO, partial-day breaks, maintenance, and clinic-wide holiday blockouts
CREATE TABLE IF NOT EXISTS public.staff_blockouts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    staff_id UUID REFERENCES public.business_staff(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    blockout_type TEXT NOT NULL DEFAULT 'pto' CHECK (blockout_type IN ('pto', 'break', 'maintenance', 'holiday')),
    start_time TIMESTAMPTZ NOT NULL,
    end_time TIMESTAMPTZ NOT NULL,
    is_all_day BOOLEAN NOT NULL DEFAULT false,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_staff_blockout_range CHECK (end_time > start_time)
);

-- 6. Smart waitlist entries with 30-minute priority offer tracking
CREATE TABLE IF NOT EXISTS public.waitlist_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    service_id UUID NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
    staff_id UUID REFERENCES public.business_staff(id) ON DELETE SET NULL,
    preferred_date DATE NOT NULL,
    preferred_window TEXT NOT NULL DEFAULT 'any' CHECK (preferred_window IN ('any', 'morning', 'afternoon', 'evening')),
    status TEXT NOT NULL DEFAULT 'waiting' CHECK (status IN ('waiting', 'offered', 'claimed', 'expired', 'cancelled')),
    offered_slot_start TIMESTAMPTZ,
    offered_slot_end TIMESTAMPTZ,
    offer_expires_at TIMESTAMPTZ,
    claimed_booking_id UUID REFERENCES public.bookings(id) ON DELETE SET NULL,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 7. Promo redemptions audit ledger
CREATE TABLE IF NOT EXISTS public.promo_redemptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    promo_code_id UUID NOT NULL REFERENCES public.promo_codes(id) ON DELETE CASCADE,
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    discount_amount NUMERIC(10, 2) NOT NULL CHECK (discount_amount >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_promo_redemption_booking UNIQUE (promo_code_id, booking_id)
);

-- 8. Indexes for FK lookups, RLS predicates, and active waitlist scans
CREATE INDEX IF NOT EXISTS idx_booking_items_booking_id ON public.booking_items(booking_id);
CREATE INDEX IF NOT EXISTS idx_booking_items_service_id ON public.booking_items(service_id);
CREATE INDEX IF NOT EXISTS idx_bookings_series_id ON public.bookings(series_id) WHERE series_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bookings_promo_code_id ON public.bookings(promo_code_id) WHERE promo_code_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_staff_blockouts_business_range ON public.staff_blockouts(business_id, start_time, end_time);
CREATE INDEX IF NOT EXISTS idx_staff_blockouts_staff_id ON public.staff_blockouts(staff_id) WHERE staff_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_promo_codes_business_code ON public.promo_codes(business_id, lower(trim(code)));
CREATE INDEX IF NOT EXISTS idx_promo_redemptions_promo_client ON public.promo_redemptions(promo_code_id, client_id);
CREATE INDEX IF NOT EXISTS idx_promo_redemptions_booking_id ON public.promo_redemptions(booking_id);
CREATE INDEX IF NOT EXISTS idx_recurring_series_business_client ON public.recurring_series(business_id, client_id);
CREATE INDEX IF NOT EXISTS idx_waitlist_waiting_lookup ON public.waitlist_entries(business_id, preferred_date, created_at) WHERE status = 'waiting';
CREATE INDEX IF NOT EXISTS idx_waitlist_offered_expiry ON public.waitlist_entries(offer_expires_at) WHERE status = 'offered';
CREATE INDEX IF NOT EXISTS idx_waitlist_client_id ON public.waitlist_entries(client_id);

-- 9. Enable Row-Level Security on all new tables
ALTER TABLE public.booking_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_blockouts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.waitlist_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.promo_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.promo_redemptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recurring_series ENABLE ROW LEVEL SECURITY;

-- 9a. booking_items policies
DROP POLICY IF EXISTS "Participants view booking items" ON public.booking_items;
CREATE POLICY "Participants view booking items"
ON public.booking_items FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = booking_items.booking_id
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
);

DROP POLICY IF EXISTS "Participants insert booking items" ON public.booking_items;
CREATE POLICY "Participants insert booking items"
ON public.booking_items FOR INSERT
TO authenticated
WITH CHECK (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = booking_items.booking_id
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
);

-- 9b. staff_blockouts policies
DROP POLICY IF EXISTS "Business managers and staff read blockouts" ON public.staff_blockouts;
CREATE POLICY "Business managers and staff read blockouts"
ON public.staff_blockouts FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = staff_blockouts.business_id
          AND (
              b.owner_id = (SELECT auth.uid())
              OR b.is_active = true
          )
    )
);

DROP POLICY IF EXISTS "Owners and self staff manage blockouts" ON public.staff_blockouts;
CREATE POLICY "Owners and self staff manage blockouts"
ON public.staff_blockouts FOR ALL
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = staff_blockouts.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
    OR (
        staff_blockouts.staff_id IS NOT NULL
        AND EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.id = staff_blockouts.staff_id
              AND bs.business_id = staff_blockouts.business_id
              AND bs.user_id = (SELECT auth.uid())
              AND bs.is_active = true
        )
    )
)
WITH CHECK (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = staff_blockouts.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
    OR (
        staff_blockouts.staff_id IS NOT NULL
        AND EXISTS (
            SELECT 1 FROM public.business_staff bs
            WHERE bs.id = staff_blockouts.staff_id
              AND bs.business_id = staff_blockouts.business_id
              AND bs.user_id = (SELECT auth.uid())
              AND bs.is_active = true
        )
    )
);

-- 9c. waitlist_entries policies
DROP POLICY IF EXISTS "Clients and business view waitlist entries" ON public.waitlist_entries;
CREATE POLICY "Clients and business view waitlist entries"
ON public.waitlist_entries FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR client_id = (SELECT auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = waitlist_entries.business_id
          AND (
              b.owner_id = (SELECT auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = b.id
                    AND bs.user_id = (SELECT auth.uid())
                    AND bs.is_active = true
              )
          )
    )
);

DROP POLICY IF EXISTS "Clients insert own waitlist entries" ON public.waitlist_entries;
CREATE POLICY "Clients insert own waitlist entries"
ON public.waitlist_entries FOR INSERT
TO authenticated
WITH CHECK (
    client_id = (SELECT auth.uid())
    AND status = 'waiting'
);

DROP POLICY IF EXISTS "Clients cancel own and business manages waitlist" ON public.waitlist_entries;
CREATE POLICY "Clients cancel own and business manages waitlist"
ON public.waitlist_entries FOR UPDATE
TO authenticated
USING (
    public.is_platform_admin()
    OR client_id = (SELECT auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = waitlist_entries.business_id
          AND (
              b.owner_id = (SELECT auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = b.id
                    AND bs.user_id = (SELECT auth.uid())
                    AND bs.is_active = true
              )
          )
    )
)
WITH CHECK (
    public.is_platform_admin()
    OR (client_id = (SELECT auth.uid()) AND status IN ('waiting', 'cancelled'))
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = waitlist_entries.business_id
          AND (
              b.owner_id = (SELECT auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = b.id
                    AND bs.user_id = (SELECT auth.uid())
                    AND bs.is_active = true
              )
          )
    )
);

-- 9d. promo_codes policies (owners/admins only; clients validate via RPC so private codes cannot be scraped)
DROP POLICY IF EXISTS "Owners manage promo codes" ON public.promo_codes;
CREATE POLICY "Owners manage promo codes"
ON public.promo_codes FOR ALL
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = promo_codes.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
)
WITH CHECK (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = promo_codes.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

-- 9e. promo_redemptions policies
DROP POLICY IF EXISTS "Clients and owners view promo redemptions" ON public.promo_redemptions;
CREATE POLICY "Clients and owners view promo redemptions"
ON public.promo_redemptions FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR client_id = (SELECT auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.promo_codes pc
        JOIN public.businesses b ON b.id = pc.business_id
        WHERE pc.id = promo_redemptions.promo_code_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

-- 9f. recurring_series policies
DROP POLICY IF EXISTS "Participants view recurring series" ON public.recurring_series;
CREATE POLICY "Participants view recurring series"
ON public.recurring_series FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR client_id = (SELECT auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = recurring_series.business_id
          AND (
              b.owner_id = (SELECT auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = b.id
                    AND bs.user_id = (SELECT auth.uid())
                    AND bs.is_active = true
              )
          )
    )
);

DROP POLICY IF EXISTS "Clients insert own recurring series" ON public.recurring_series;
CREATE POLICY "Clients insert own recurring series"
ON public.recurring_series FOR INSERT
TO authenticated
WITH CHECK (
    public.is_platform_admin()
    OR client_id = (SELECT auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = recurring_series.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

-- 10. Extend protect_booking_financial_fields to guard promo, subtotal, and series columns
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
           OR NEW.subtotal_amount IS DISTINCT FROM OLD.subtotal_amount
           OR NEW.discount_amount IS DISTINCT FROM OLD.discount_amount
           OR NEW.promo_code_id IS DISTINCT FROM OLD.promo_code_id
           OR NEW.promo_code_snapshot IS DISTINCT FROM OLD.promo_code_snapshot
           OR NEW.series_id IS DISTINCT FROM OLD.series_id
           OR NEW.series_index IS DISTINCT FROM OLD.series_index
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
           OR NEW.subtotal_amount IS DISTINCT FROM OLD.subtotal_amount
           OR NEW.discount_amount IS DISTINCT FROM OLD.discount_amount
           OR NEW.promo_code_id IS DISTINCT FROM OLD.promo_code_id
           OR NEW.promo_code_snapshot IS DISTINCT FROM OLD.promo_code_snapshot
           OR NEW.series_id IS DISTINCT FROM OLD.series_id
           OR NEW.series_index IS DISTINCT FROM OLD.series_index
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
           OR NEW.payment_status IS DISTINCT FROM OLD.payment_status
           OR NEW.discount_amount IS DISTINCT FROM OLD.discount_amount
           OR NEW.promo_code_id IS DISTINCT FROM OLD.promo_code_id THEN
            RAISE EXCEPTION 'Direct updates to payment or promo ledger fields are forbidden; use trusted RPCs.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- 11. Blockout-aware get_available_slots RPC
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
    v_blocked_staff_count INT := 0;
    v_effective_capacity INT := 1;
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

        -- Clinic-wide blockout suppresses every slot in range
        IF v_is_avail AND EXISTS (
            SELECT 1 FROM public.staff_blockouts sb
            WHERE sb.business_id = p_business_id
              AND sb.staff_id IS NULL
              AND sb.start_time < v_slot_end
              AND sb.end_time > v_cursor
        ) THEN
            v_is_avail := false;
        END IF;

        IF v_is_avail THEN
            IF p_staff_id IS NOT NULL THEN
                IF EXISTS (
                    SELECT 1 FROM public.staff_blockouts sb
                    WHERE sb.business_id = p_business_id
                      AND sb.staff_id = p_staff_id
                      AND sb.start_time < v_slot_end
                      AND sb.end_time > v_cursor
                ) THEN
                    v_is_avail := false;
                END IF;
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
                SELECT COUNT(DISTINCT sb.staff_id)::int INTO v_blocked_staff_count
                FROM public.staff_blockouts sb
                JOIN public.business_staff bs ON bs.id = sb.staff_id
                WHERE sb.business_id = p_business_id
                  AND sb.staff_id IS NOT NULL
                  AND bs.is_active = true
                  AND COALESCE((bs.schedule_override->v_weekday->>'is_working')::boolean, true) = true
                  AND sb.start_time < v_slot_end
                  AND sb.end_time > v_cursor;

                v_effective_capacity := GREATEST(0, v_active_staff_count - v_blocked_staff_count);
                IF v_effective_capacity <= 0 THEN
                    v_is_avail := false;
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

                    IF v_overlap_count >= v_effective_capacity THEN
                        v_is_avail := false;
                    END IF;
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

-- 12. Validate promo code RPC (no public table exposure)
CREATE OR REPLACE FUNCTION public.validate_promo_code(
    p_business_id UUID,
    p_code TEXT,
    p_subtotal NUMERIC,
    p_service_ids UUID[] DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_clean_code TEXT;
    v_promo public.promo_codes;
    v_caller UUID;
    v_client_uses INT := 0;
    v_discount NUMERIC(10, 2) := 0.00;
    v_subtotal NUMERIC(10, 2);
BEGIN
    v_clean_code := lower(trim(COALESCE(p_code, '')));
    v_subtotal := GREATEST(0.00, COALESCE(p_subtotal, 0.00));
    IF v_clean_code = '' THEN
        RETURN jsonb_build_object('valid', false, 'error_code', 'empty', 'error_message', 'Enter a promo code.');
    END IF;

    SELECT * INTO v_promo
    FROM public.promo_codes
    WHERE business_id = p_business_id
      AND lower(trim(code)) = v_clean_code
    LIMIT 1;

    IF NOT FOUND OR NOT v_promo.is_active THEN
        RETURN jsonb_build_object('valid', false, 'error_code', 'not_found', 'error_message', 'Promo code is invalid or inactive.');
    END IF;

    IF v_promo.starts_at IS NOT NULL AND now() < v_promo.starts_at THEN
        RETURN jsonb_build_object('valid', false, 'error_code', 'not_started', 'error_message', 'This promo code is not active yet.');
    END IF;

    IF v_promo.expires_at IS NOT NULL AND now() > v_promo.expires_at THEN
        RETURN jsonb_build_object('valid', false, 'error_code', 'expired', 'error_message', 'This promo code has expired.');
    END IF;

    IF v_promo.max_uses IS NOT NULL AND v_promo.current_uses >= v_promo.max_uses THEN
        RETURN jsonb_build_object('valid', false, 'error_code', 'limit_reached', 'error_message', 'This promo code has reached its usage limit.');
    END IF;

    v_caller := (SELECT auth.uid());
    IF v_caller IS NOT NULL THEN
        SELECT COUNT(*)::int INTO v_client_uses
        FROM public.promo_redemptions pr
        WHERE pr.promo_code_id = v_promo.id
          AND pr.client_id = v_caller;

        IF v_client_uses >= v_promo.max_uses_per_client THEN
            RETURN jsonb_build_object('valid', false, 'error_code', 'client_limit_reached', 'error_message', 'You have already redeemed this promo code.');
        END IF;
    END IF;

    IF v_subtotal < COALESCE(v_promo.min_spend, 0.00) THEN
        RETURN jsonb_build_object(
            'valid', false,
            'error_code', 'min_spend',
            'error_message', 'Minimum spend of ' || v_promo.min_spend::text || ' is required for this code.'
        );
    END IF;

    IF v_promo.applicable_service_ids IS NOT NULL AND array_length(v_promo.applicable_service_ids, 1) > 0 THEN
        IF p_service_ids IS NULL OR NOT (v_promo.applicable_service_ids && p_service_ids) THEN
            RETURN jsonb_build_object(
                'valid', false,
                'error_code', 'service_ineligible',
                'error_message', 'This promo code does not apply to the selected services.'
            );
        END IF;
    END IF;

    IF v_promo.discount_type = 'percentage' THEN
        v_discount := ROUND((v_subtotal * (v_promo.discount_value / 100.0))::numeric, 2);
        IF v_promo.max_discount IS NOT NULL THEN
            v_discount := LEAST(v_discount, v_promo.max_discount);
        END IF;
    ELSE
        v_discount := v_promo.discount_value;
    END IF;

    v_discount := LEAST(v_subtotal, GREATEST(0.00, v_discount));

    RETURN jsonb_build_object(
        'valid', true,
        'promo_code_id', v_promo.id,
        'code', upper(trim(v_promo.code)),
        'discount_type', v_promo.discount_type,
        'discount_value', v_promo.discount_value,
        'discount_amount', v_discount,
        'final_total', GREATEST(0.00, v_subtotal - v_discount)
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.validate_promo_code(UUID, TEXT, NUMERIC, UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.validate_promo_code(UUID, TEXT, NUMERIC, UUID[]) TO anon, authenticated, service_role;

-- 13. Atomic promo redemption RPC
CREATE OR REPLACE FUNCTION public.redeem_promo_code(
    p_booking_id UUID,
    p_code TEXT
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_promo public.promo_codes;
    v_caller UUID;
    v_clean_code TEXT;
    v_service_ids UUID[];
    v_subtotal NUMERIC(10, 2);
    v_travel NUMERIC(10, 2);
    v_discount NUMERIC(10, 2);
    v_net_total NUMERIC(10, 2);
    v_client_uses INT := 0;
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    v_caller := (SELECT auth.uid());
    IF public.is_end_user_request() AND v_booking.client_id IS DISTINCT FROM v_caller AND NOT public.is_platform_admin() THEN
        RAISE EXCEPTION 'Forbidden: You cannot apply a promo to this booking.';
    END IF;

    IF v_booking.promo_code_id IS NOT NULL THEN
        RAISE EXCEPTION 'A promo code has already been applied to this booking.';
    END IF;

    v_clean_code := lower(trim(COALESCE(p_code, '')));
    SELECT * INTO v_promo
    FROM public.promo_codes
    WHERE business_id = v_booking.business_id
      AND lower(trim(code)) = v_clean_code
    FOR UPDATE;

    IF NOT FOUND OR NOT v_promo.is_active THEN
        RAISE EXCEPTION 'Promo code is invalid or inactive.';
    END IF;
    IF v_promo.starts_at IS NOT NULL AND now() < v_promo.starts_at THEN
        RAISE EXCEPTION 'This promo code is not active yet.';
    END IF;
    IF v_promo.expires_at IS NOT NULL AND now() > v_promo.expires_at THEN
        RAISE EXCEPTION 'This promo code has expired.';
    END IF;
    IF v_promo.max_uses IS NOT NULL AND v_promo.current_uses >= v_promo.max_uses THEN
        RAISE EXCEPTION 'This promo code has reached its usage limit.';
    END IF;

    SELECT COUNT(*)::int INTO v_client_uses
    FROM public.promo_redemptions
    WHERE promo_code_id = v_promo.id
      AND client_id = v_booking.client_id;

    IF v_client_uses >= v_promo.max_uses_per_client THEN
        RAISE EXCEPTION 'You have already redeemed this promo code.';
    END IF;

    SELECT COALESCE(array_agg(bi.service_id), ARRAY[v_booking.service_id]),
           COALESCE(SUM(bi.unit_price), GREATEST(0, v_booking.total_price - COALESCE(v_booking.travel_fee, 0)))
    INTO v_service_ids, v_subtotal
    FROM public.booking_items bi
    WHERE bi.booking_id = v_booking.id;

    IF v_subtotal < COALESCE(v_promo.min_spend, 0.00) THEN
        RAISE EXCEPTION 'Minimum spend not met for this promo code.';
    END IF;

    IF v_promo.applicable_service_ids IS NOT NULL AND array_length(v_promo.applicable_service_ids, 1) > 0 THEN
        IF NOT (v_promo.applicable_service_ids && v_service_ids) THEN
            RAISE EXCEPTION 'Promo code does not apply to the selected services.';
        END IF;
    END IF;

    IF v_promo.discount_type = 'percentage' THEN
        v_discount := ROUND((v_subtotal * (v_promo.discount_value / 100.0))::numeric, 2);
        IF v_promo.max_discount IS NOT NULL THEN
            v_discount := LEAST(v_discount, v_promo.max_discount);
        END IF;
    ELSE
        v_discount := v_promo.discount_value;
    END IF;

    v_discount := LEAST(v_subtotal, GREATEST(0.00, v_discount));
    v_travel := CASE WHEN COALESCE(v_booking.fulfillment_type, 'in_venue') = 'home_service'
                     THEN GREATEST(0.00, COALESCE(v_booking.travel_fee, 0.00))
                     ELSE 0.00 END;
    v_net_total := GREATEST(0.00, v_subtotal - v_discount + v_travel);

    UPDATE public.promo_codes
    SET current_uses = current_uses + 1,
        updated_at = now()
    WHERE id = v_promo.id;

    INSERT INTO public.promo_redemptions (promo_code_id, booking_id, client_id, discount_amount)
    VALUES (v_promo.id, v_booking.id, v_booking.client_id, v_discount);

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET subtotal_amount = v_subtotal + v_travel,
            discount_amount = v_discount,
            total_price = v_net_total,
            amount_due = GREATEST(0.00, v_net_total - COALESCE(amount_paid, 0.00)),
            promo_code_id = v_promo.id,
            promo_code_snapshot = upper(trim(v_promo.code)),
            updated_at = now()
        WHERE id = v_booking.id;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    RETURN jsonb_build_object(
        'booking_id', v_booking.id,
        'promo_code_id', v_promo.id,
        'code', upper(trim(v_promo.code)),
        'discount_amount', v_discount,
        'total_price', v_net_total
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.redeem_promo_code(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.redeem_promo_code(UUID, TEXT) TO authenticated, service_role;

-- 14. Smart waitlist offer, claim, and decline-cascade RPCs
CREATE OR REPLACE FUNCTION public.offer_next_waitlist_slot(
    p_business_id UUID,
    p_slot_start TIMESTAMPTZ,
    p_slot_end TIMESTAMPTZ,
    p_staff_id UUID DEFAULT NULL
)
RETURNS UUID AS $$
DECLARE
    v_business public.businesses;
    v_tz TEXT;
    v_slot_date DATE;
    v_slot_hour INT;
    v_slot_window TEXT;
    v_entry public.waitlist_entries;
    v_service_name TEXT;
BEGIN
    IF p_slot_start IS NULL OR p_slot_end IS NULL OR p_slot_start <= now() THEN
        RETURN NULL;
    END IF;

    SELECT * INTO v_business FROM public.businesses WHERE id = p_business_id;
    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    v_tz := COALESCE(NULLIF(trim(v_business.settings->>'timezone'), ''), 'Asia/Manila');
    v_slot_date := (p_slot_start AT TIME ZONE v_tz)::date;
    v_slot_hour := EXTRACT(HOUR FROM (p_slot_start AT TIME ZONE v_tz))::int;
    v_slot_window := CASE
        WHEN v_slot_hour < 12 THEN 'morning'
        WHEN v_slot_hour < 17 THEN 'afternoon'
        ELSE 'evening'
    END;

    -- Expire overdue offers first
    UPDATE public.waitlist_entries
    SET status = 'expired',
        updated_at = now()
    WHERE business_id = p_business_id
      AND status = 'offered'
      AND offer_expires_at IS NOT NULL
      AND offer_expires_at <= now();

    SELECT * INTO v_entry
    FROM public.waitlist_entries we
    WHERE we.business_id = p_business_id
      AND we.status = 'waiting'
      AND we.preferred_date = v_slot_date
      AND (we.preferred_window = 'any' OR we.preferred_window = v_slot_window)
      AND (we.staff_id IS NULL OR p_staff_id IS NULL OR we.staff_id = p_staff_id)
    ORDER BY we.created_at ASC
    LIMIT 1
    FOR UPDATE SKIP LOCKED;

    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    UPDATE public.waitlist_entries
    SET status = 'offered',
        offered_slot_start = p_slot_start,
        offered_slot_end = p_slot_end,
        offer_expires_at = now() + interval '30 minutes',
        updated_at = now()
    WHERE id = v_entry.id;

    SELECT name INTO v_service_name FROM public.services WHERE id = v_entry.service_id;

    INSERT INTO public.notifications (user_id, business_id, title, body, type)
    VALUES (
        v_entry.client_id,
        p_business_id,
        'Priority Slot Opened: ' || COALESCE(v_service_name, 'Appointment'),
        'A slot opened at ' || v_business.name || ' on ' || v_slot_date::text || '. Claim it within 30 minutes before it moves to the next person.',
        'waitlist_offer'
    );

    RETURN v_entry.id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.offer_next_waitlist_slot(UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.offer_next_waitlist_slot(UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.claim_waitlist_offer(
    p_waitlist_id UUID,
    p_booking_id UUID DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_entry public.waitlist_entries;
    v_caller UUID;
BEGIN
    SELECT * INTO v_entry
    FROM public.waitlist_entries
    WHERE id = p_waitlist_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Waitlist entry not found.';
    END IF;

    v_caller := (SELECT auth.uid());
    IF public.is_end_user_request() AND v_entry.client_id IS DISTINCT FROM v_caller AND NOT public.is_platform_admin() THEN
        RAISE EXCEPTION 'Forbidden: You do not own this waitlist offer.';
    END IF;

    IF v_entry.status <> 'offered' THEN
        RAISE EXCEPTION 'This waitlist offer is no longer active.';
    END IF;

    IF v_entry.offer_expires_at IS NOT NULL AND v_entry.offer_expires_at <= now() THEN
        UPDATE public.waitlist_entries
        SET status = 'expired', updated_at = now()
        WHERE id = v_entry.id;
        PERFORM public.offer_next_waitlist_slot(
            v_entry.business_id,
            v_entry.offered_slot_start,
            v_entry.offered_slot_end,
            v_entry.staff_id
        );
        RAISE EXCEPTION 'This waitlist offer has expired.';
    END IF;

    UPDATE public.waitlist_entries
    SET status = 'claimed',
        claimed_booking_id = COALESCE(p_booking_id, claimed_booking_id),
        updated_at = now()
    WHERE id = v_entry.id;

    RETURN jsonb_build_object(
        'waitlist_id', v_entry.id,
        'status', 'claimed',
        'offered_slot_start', v_entry.offered_slot_start,
        'offered_slot_end', v_entry.offered_slot_end
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.claim_waitlist_offer(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_waitlist_offer(UUID, UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.decline_waitlist_offer(
    p_waitlist_id UUID
)
RETURNS UUID AS $$
DECLARE
    v_entry public.waitlist_entries;
    v_caller UUID;
    v_can_manage BOOLEAN := false;
    v_next_id UUID;
BEGIN
    SELECT * INTO v_entry
    FROM public.waitlist_entries
    WHERE id = p_waitlist_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Waitlist entry not found.';
    END IF;

    v_caller := (SELECT auth.uid());
    SELECT EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = v_entry.business_id
          AND (
              b.owner_id = v_caller
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = b.id
                    AND bs.user_id = v_caller
                    AND bs.is_active = true
              )
          )
    ) INTO v_can_manage;

    IF public.is_end_user_request()
       AND v_entry.client_id IS DISTINCT FROM v_caller
       AND NOT v_can_manage
       AND NOT public.is_platform_admin() THEN
        RAISE EXCEPTION 'Forbidden: You cannot decline this waitlist offer.';
    END IF;

    UPDATE public.waitlist_entries
    SET status = CASE WHEN v_entry.client_id = v_caller THEN 'cancelled' ELSE 'expired' END,
        updated_at = now()
    WHERE id = v_entry.id;

    v_next_id := public.offer_next_waitlist_slot(
        v_entry.business_id,
        v_entry.offered_slot_start,
        v_entry.offered_slot_end,
        v_entry.staff_id
    );

    RETURN v_next_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.decline_waitlist_offer(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decline_waitlist_offer(UUID) TO authenticated, service_role;

-- 15. Trigger offering freed future slots to waitlist when a booking cancels
CREATE OR REPLACE FUNCTION public.handle_booking_cancelled_waitlist()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status
       AND NEW.status IN ('cancelled', 'rejected')
       AND NEW.start_time IS NOT NULL
       AND NEW.end_time IS NOT NULL
       AND NEW.start_time > now() THEN
        PERFORM public.offer_next_waitlist_slot(
            NEW.business_id,
            NEW.start_time,
            NEW.end_time,
            NEW.staff_id
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_booking_cancelled_offer_waitlist ON public.bookings;
CREATE TRIGGER trg_booking_cancelled_offer_waitlist
    AFTER UPDATE OF status ON public.bookings
    FOR EACH ROW EXECUTE FUNCTION public.handle_booking_cancelled_waitlist();

-- 16. Atomic recurring series cancellation RPC
CREATE OR REPLACE FUNCTION public.cancel_recurring_series(
    p_series_id UUID,
    p_from_index INT DEFAULT 1,
    p_reason TEXT DEFAULT NULL
)
RETURNS INT AS $$
DECLARE
    v_series public.recurring_series;
    v_caller UUID;
    v_is_manager BOOLEAN := false;
    v_cancelled_count INT := 0;
    v_remaining INT := 0;
BEGIN
    SELECT * INTO v_series
    FROM public.recurring_series
    WHERE id = p_series_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Recurring series not found.';
    END IF;

    v_caller := (SELECT auth.uid());
    SELECT EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = v_series.business_id
          AND (
              b.owner_id = v_caller
              OR EXISTS (
                  SELECT 1 FROM public.business_staff bs
                  WHERE bs.business_id = b.id
                    AND bs.user_id = v_caller
                    AND bs.is_active = true
              )
          )
    ) INTO v_is_manager;

    IF public.is_end_user_request()
       AND v_series.client_id IS DISTINCT FROM v_caller
       AND NOT v_is_manager
       AND NOT public.is_platform_admin() THEN
        RAISE EXCEPTION 'Forbidden: You cannot cancel this recurring series.';
    END IF;

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET status = 'cancelled',
            cancellation_reason = COALESCE(NULLIF(trim(COALESCE(p_reason, '')), ''), 'Recurring series cancelled'),
            updated_at = now()
        WHERE series_id = p_series_id
          AND COALESCE(series_index, 1) >= GREATEST(1, COALESCE(p_from_index, 1))
          AND status NOT IN ('completed', 'in_service', 'cancelled', 'rejected', 'no_show');
        GET DIAGNOSTICS v_cancelled_count = ROW_COUNT;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    SELECT COUNT(*)::int INTO v_remaining
    FROM public.bookings
    WHERE series_id = p_series_id
      AND status NOT IN ('cancelled', 'rejected', 'no_show');

    IF v_remaining = 0 THEN
        UPDATE public.recurring_series
        SET status = 'cancelled',
            updated_at = now()
        WHERE id = p_series_id;
    END IF;

    RETURN v_cancelled_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.cancel_recurring_series(UUID, INT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_recurring_series(UUID, INT, TEXT) TO authenticated, service_role;
