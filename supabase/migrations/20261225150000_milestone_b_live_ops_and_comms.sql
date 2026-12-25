-- Gene - Dec, 25, 2026: Milestone B live operations, Realtime booking chat, en-route privacy-first GPS tracking, staff commissions, and append-only audit log

-- 1. Additive staff commission rate and booking tip columns
ALTER TABLE public.business_staff
    ADD COLUMN IF NOT EXISTS commission_rate NUMERIC(5, 2) NOT NULL DEFAULT 30.00
    CHECK (commission_rate >= 0 AND commission_rate <= 100);

ALTER TABLE public.bookings
    ADD COLUMN IF NOT EXISTS tip_amount NUMERIC(10, 2) NOT NULL DEFAULT 0.00
    CHECK (tip_amount >= 0);

-- 2. Two-way booking messages (Client <-> Business Owner / Staff)
CREATE TABLE IF NOT EXISTS public.booking_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    sender_role TEXT NOT NULL CHECK (sender_role IN ('client', 'staff', 'business_owner', 'admin')),
    sender_name_snapshot TEXT NOT NULL,
    body TEXT NOT NULL CHECK (length(trim(body)) >= 1 AND length(body) <= 2000),
    message_type TEXT NOT NULL DEFAULT 'text' CHECK (message_type IN ('text', 'quick_reply', 'system')),
    read_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 3. Privacy-first en-route live technician GPS location table
CREATE TABLE IF NOT EXISTS public.dispatch_locations (
    booking_id UUID PRIMARY KEY REFERENCES public.bookings(id) ON DELETE CASCADE,
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    staff_id UUID REFERENCES public.business_staff(id) ON DELETE SET NULL,
    latitude DOUBLE PRECISION CHECK (latitude IS NULL OR (latitude >= -90 AND latitude <= 90)),
    longitude DOUBLE PRECISION CHECK (longitude IS NULL OR (longitude >= -180 AND longitude <= 180)),
    heading DOUBLE PRECISION,
    speed_mps DOUBLE PRECISION,
    eta_minutes INT CHECK (eta_minutes IS NULL OR eta_minutes >= 0),
    distance_km NUMERIC(6, 2) CHECK (distance_km IS NULL OR distance_km >= 0),
    is_active BOOLEAN NOT NULL DEFAULT true,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 4. Append-only operational audit log
CREATE TABLE IF NOT EXISTS public.audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    actor_name_snapshot TEXT NOT NULL,
    actor_role TEXT NOT NULL,
    action TEXT NOT NULL,
    entity_type TEXT NOT NULL,
    entity_id TEXT,
    summary TEXT NOT NULL,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 5. Indexes
CREATE INDEX IF NOT EXISTS idx_booking_messages_booking_created ON public.booking_messages(booking_id, created_at ASC);
CREATE INDEX IF NOT EXISTS idx_booking_messages_business_id ON public.booking_messages(business_id);
CREATE INDEX IF NOT EXISTS idx_dispatch_locations_business_active ON public.dispatch_locations(business_id, is_active) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_audit_logs_business_created ON public.audit_logs(business_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_action ON public.audit_logs(business_id, action);

-- 6. Enable RLS on all Milestone B tables
ALTER TABLE public.booking_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dispatch_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- 6a. booking_messages policies (strict booking participants only)
DROP POLICY IF EXISTS "Participants view booking messages" ON public.booking_messages;
CREATE POLICY "Participants view booking messages"
ON public.booking_messages FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = booking_messages.booking_id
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

DROP POLICY IF EXISTS "Participants insert booking messages" ON public.booking_messages;
CREATE POLICY "Participants insert booking messages"
ON public.booking_messages FOR INSERT
TO authenticated
WITH CHECK (
    sender_id = (SELECT auth.uid())
    AND (
        public.is_platform_admin()
        OR EXISTS (
            SELECT 1 FROM public.bookings bk
            JOIN public.businesses b ON b.id = bk.business_id
            WHERE bk.id = booking_messages.booking_id
              AND bk.business_id = booking_messages.business_id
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

DROP POLICY IF EXISTS "Participants mark messages read" ON public.booking_messages;
CREATE POLICY "Participants mark messages read"
ON public.booking_messages FOR UPDATE
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = booking_messages.booking_id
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
WITH CHECK (
    sender_id = booking_messages.sender_id
);

-- 6b. dispatch_locations policies (strict en-route privacy window for client SELECT)
DROP POLICY IF EXISTS "En-route clients and dispatchers view live GPS" ON public.dispatch_locations;
CREATE POLICY "En-route clients and dispatchers view live GPS"
ON public.dispatch_locations FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = dispatch_locations.booking_id
          AND (
              (
                  bk.client_id = (SELECT auth.uid())
                  AND bk.status = 'en_route'
                  AND dispatch_locations.is_active = true
              )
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

DROP POLICY IF EXISTS "Business managers and staff update en-route GPS" ON public.dispatch_locations;
CREATE POLICY "Business managers and staff update en-route GPS"
ON public.dispatch_locations FOR ALL
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = dispatch_locations.booking_id
          AND bk.status = 'en_route'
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
)
WITH CHECK (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.bookings bk
        JOIN public.businesses b ON b.id = bk.business_id
        WHERE bk.id = dispatch_locations.booking_id
          AND bk.status = 'en_route'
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
);

-- 6c. audit_logs policies (append-only, owner & platform admin read only; zero UPDATE/DELETE policies)
DROP POLICY IF EXISTS "Owners and admins view audit logs" ON public.audit_logs;
CREATE POLICY "Owners and admins view audit logs"
ON public.audit_logs FOR SELECT
TO authenticated
USING (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = audit_logs.business_id
          AND b.owner_id = (SELECT auth.uid())
    )
);

DROP POLICY IF EXISTS "Authorized business actors append audit logs" ON public.audit_logs;
CREATE POLICY "Authorized business actors append audit logs"
ON public.audit_logs FOR INSERT
TO authenticated
WITH CHECK (
    public.is_platform_admin()
    OR EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = audit_logs.business_id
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

-- 7. Privacy trigger clearing live technician coordinates once booking leaves en_route
CREATE OR REPLACE FUNCTION public.handle_booking_clear_dispatch_location()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status = 'en_route' AND NEW.status IS DISTINCT FROM 'en_route' THEN
        UPDATE public.dispatch_locations
        SET is_active = false,
            latitude = NULL,
            longitude = NULL,
            heading = NULL,
            speed_mps = NULL,
            eta_minutes = 0,
            distance_km = 0,
            updated_at = now()
        WHERE booking_id = NEW.id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_booking_clear_dispatch_location ON public.bookings;
CREATE TRIGGER trg_booking_clear_dispatch_location
    AFTER UPDATE OF status ON public.bookings
    FOR EACH ROW EXECUTE FUNCTION public.handle_booking_clear_dispatch_location();

-- 8. Extend protect_booking_financial_fields to guard tip_amount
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
           OR NEW.tip_amount IS DISTINCT FROM OLD.tip_amount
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
           OR NEW.tip_amount IS DISTINCT FROM OLD.tip_amount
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

-- 9. Atomic audit log helper RPC
CREATE OR REPLACE FUNCTION public.record_audit_log(
    p_business_id UUID,
    p_action TEXT,
    p_entity_type TEXT,
    p_entity_id TEXT DEFAULT NULL,
    p_summary TEXT DEFAULT '',
    p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS UUID AS $$
DECLARE
    v_caller UUID;
    v_actor_name TEXT := 'System';
    v_actor_role TEXT := 'system';
    v_is_manager BOOLEAN := false;
    v_log_id UUID;
BEGIN
    v_caller := (SELECT auth.uid());
    IF public.is_end_user_request() THEN
        SELECT EXISTS (
            SELECT 1 FROM public.businesses b
            WHERE b.id = p_business_id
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

        IF NOT v_is_manager AND NOT public.is_platform_admin() THEN
            RAISE EXCEPTION 'Forbidden: You cannot write audit logs for this business.';
        END IF;
    END IF;

    IF v_caller IS NOT NULL THEN
        SELECT COALESCE(full_name, email, 'User'), COALESCE(role, 'staff')
        INTO v_actor_name, v_actor_role
        FROM public.profiles
        WHERE id = v_caller;
    END IF;

    INSERT INTO public.audit_logs (
        business_id, actor_id, actor_name_snapshot, actor_role,
        action, entity_type, entity_id, summary, metadata
    ) VALUES (
        p_business_id,
        v_caller,
        v_actor_name,
        v_actor_role,
        trim(p_action),
        trim(p_entity_type),
        p_entity_id,
        COALESCE(NULLIF(trim(p_summary), ''), trim(p_action)),
        COALESCE(p_metadata, '{}'::jsonb)
    )
    RETURNING id INTO v_log_id;

    RETURN v_log_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.record_audit_log(UUID, TEXT, TEXT, TEXT, TEXT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_audit_log(UUID, TEXT, TEXT, TEXT, TEXT, JSONB) TO authenticated, service_role;

-- 10. Atomic timeline staff/time reassignment RPC with blockout and overlap checks
CREATE OR REPLACE FUNCTION public.reassign_booking_slot(
    p_booking_id UUID,
    p_staff_id UUID,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_caller UUID;
    v_is_manager BOOLEAN := false;
    v_conflict_count INT := 0;
BEGIN
    IF p_start_time IS NULL OR p_end_time IS NULL OR p_end_time <= p_start_time THEN
        RAISE EXCEPTION 'Valid start_time and end_time are required.';
    END IF;

    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    v_caller := (SELECT auth.uid());
    SELECT EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = v_booking.business_id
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

    IF public.is_end_user_request() AND NOT v_is_manager AND NOT public.is_platform_admin() THEN
        RAISE EXCEPTION 'Forbidden: You cannot reassign bookings for this business.';
    END IF;

    IF p_staff_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.id = p_staff_id AND bs.business_id = v_booking.business_id AND bs.is_active = true
    ) THEN
        RAISE EXCEPTION 'Target staff member is not active for this business.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.staff_blockouts sb
        WHERE sb.business_id = v_booking.business_id
          AND (sb.staff_id IS NULL OR sb.staff_id = p_staff_id)
          AND sb.start_time < p_end_time
          AND sb.end_time > p_start_time
    ) THEN
        RAISE EXCEPTION 'Target time overlaps a scheduled PTO or clinic blockout.';
    END IF;

    IF p_staff_id IS NOT NULL THEN
        SELECT COUNT(*)::int INTO v_conflict_count
        FROM public.bookings b
        WHERE b.business_id = v_booking.business_id
          AND b.id <> p_booking_id
          AND b.staff_id = p_staff_id
          AND b.status NOT IN ('cancelled', 'rejected', 'no_show')
          AND b.start_time IS NOT NULL
          AND b.end_time IS NOT NULL
          AND b.start_time < p_end_time
          AND b.end_time > p_start_time;

        IF v_conflict_count > 0 THEN
            RAISE EXCEPTION 'Target staff member already has a conflicting booking in that slot.';
        END IF;
    END IF;

    BEGIN
        PERFORM set_config('app.trusted_booking_rpc', 'on', true);
        UPDATE public.bookings
        SET staff_id = p_staff_id,
            start_time = p_start_time,
            end_time = p_end_time,
            updated_at = now()
        WHERE id = p_booking_id;
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.trusted_booking_rpc', 'off', true);
        RAISE;
    END;

    PERFORM public.record_audit_log(
        v_booking.business_id,
        'booking_reassigned',
        'booking',
        p_booking_id::text,
        'Reassigned booking #' || upper(left(p_booking_id::text, 8)) || ' on schedule timeline',
        jsonb_build_object(
            'previous_staff_id', v_booking.staff_id,
            'new_staff_id', p_staff_id,
            'new_start_time', p_start_time,
            'new_end_time', p_end_time
        )
    );

    RETURN jsonb_build_object(
        'booking_id', p_booking_id,
        'staff_id', p_staff_id,
        'start_time', p_start_time,
        'end_time', p_end_time
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.reassign_booking_slot(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reassign_booking_slot(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ) TO authenticated, service_role;

-- 11. Privacy-guarded en-route GPS upsert RPC
CREATE OR REPLACE FUNCTION public.upsert_dispatch_location(
    p_booking_id UUID,
    p_latitude DOUBLE PRECISION,
    p_longitude DOUBLE PRECISION,
    p_heading DOUBLE PRECISION DEFAULT NULL,
    p_speed_mps DOUBLE PRECISION DEFAULT NULL,
    p_eta_minutes INT DEFAULT NULL,
    p_distance_km NUMERIC DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_booking public.bookings;
    v_caller UUID;
    v_is_manager BOOLEAN := false;
BEGIN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF v_booking.status <> 'en_route' THEN
        RAISE EXCEPTION 'Live GPS tracking is only permitted while booking status is en_route.';
    END IF;

    v_caller := (SELECT auth.uid());
    SELECT EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = v_booking.business_id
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

    IF public.is_end_user_request() AND NOT v_is_manager AND NOT public.is_platform_admin() THEN
        RAISE EXCEPTION 'Forbidden: You cannot publish GPS coordinates for this dispatch.';
    END IF;

    INSERT INTO public.dispatch_locations (
        booking_id, business_id, staff_id, latitude, longitude,
        heading, speed_mps, eta_minutes, distance_km, is_active, updated_at
    ) VALUES (
        v_booking.id,
        v_booking.business_id,
        v_booking.staff_id,
        p_latitude,
        p_longitude,
        p_heading,
        p_speed_mps,
        GREATEST(0, COALESCE(p_eta_minutes, 0)),
        GREATEST(0, COALESCE(p_distance_km, 0)),
        true,
        now()
    )
    ON CONFLICT (booking_id) DO UPDATE
    SET latitude = EXCLUDED.latitude,
        longitude = EXCLUDED.longitude,
        heading = EXCLUDED.heading,
        speed_mps = EXCLUDED.speed_mps,
        eta_minutes = EXCLUDED.eta_minutes,
        distance_km = EXCLUDED.distance_km,
        is_active = true,
        updated_at = now();

    RETURN jsonb_build_object(
        'booking_id', v_booking.id,
        'eta_minutes', GREATEST(0, COALESCE(p_eta_minutes, 0)),
        'is_active', true
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.upsert_dispatch_location(UUID, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, INT, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_dispatch_location(UUID, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, INT, NUMERIC) TO authenticated, service_role;

-- 12. Add booking_messages and dispatch_locations to supabase_realtime publication safely
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        IF NOT EXISTS (
            SELECT 1 FROM pg_publication_tables
            WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'booking_messages'
        ) THEN
            ALTER PUBLICATION supabase_realtime ADD TABLE public.booking_messages;
        END IF;
        IF NOT EXISTS (
            SELECT 1 FROM pg_publication_tables
            WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'dispatch_locations'
        ) THEN
            ALTER PUBLICATION supabase_realtime ADD TABLE public.dispatch_locations;
        END IF;
    END IF;
END $$;
