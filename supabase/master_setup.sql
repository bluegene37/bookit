-- Gene - Nov, 04, 2026: Master setup script combining all BookIt migrations & seed data
-- Gene - Dec, 25, 2026: use `supabase db push` with supabase/migrations/ for production deploys; keep this combined script synced as a fallback reference only
-- Run this in your Supabase Dashboard SQL Editor (https://supabase.com/dashboard/project/<YOUR_PROJECT_REF>/sql/new)

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =====================================================================
-- 1. PROFILES TABLE
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    full_name TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'client' CHECK (role IN ('client', 'business_owner', 'admin')),
    phone TEXT,
    avatar_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 2. BUSINESS CATEGORIES & TEMPLATES
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.business_categories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    slug TEXT UNIQUE NOT NULL,
    description TEXT,
    icon TEXT NOT NULL DEFAULT 'category',
    display_order INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.business_templates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    category_id UUID NOT NULL REFERENCES public.business_categories(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    slug TEXT UNIQUE NOT NULL,
    description TEXT,
    icon TEXT NOT NULL DEFAULT 'business',
    booking_model TEXT NOT NULL CHECK (booking_model IN ('slot_based', 'date_range', 'daily')),
    default_settings JSONB NOT NULL DEFAULT '{}'::jsonb,
    ui_config JSONB NOT NULL DEFAULT '{}'::jsonb,
    starter_services JSONB NOT NULL DEFAULT '[]'::jsonb,
    starter_staff_roles JSONB NOT NULL DEFAULT '[]'::jsonb,
    display_order INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 3. BUSINESSES TABLE
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.businesses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    template_id UUID REFERENCES public.business_templates(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    slug TEXT UNIQUE NOT NULL,
    category TEXT NOT NULL,
    booking_model TEXT NOT NULL DEFAULT 'slot_based' CHECK (booking_model IN ('slot_based', 'date_range', 'daily')),
    description TEXT,
    address TEXT,
    city TEXT,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    contact_phone TEXT,
    contact_email TEXT,
    banner_url TEXT,
    logo_url TEXT,
    settings JSONB NOT NULL DEFAULT '{
        "slot_interval_minutes": 30,
        "buffer_minutes": 10,
        "requires_approval": false,
        "working_hours": {
            "monday": {"open": "09:00", "close": "18:00", "is_open": true},
            "tuesday": {"open": "09:00", "close": "18:00", "is_open": true},
            "wednesday": {"open": "09:00", "close": "18:00", "is_open": true},
            "thursday": {"open": "09:00", "close": "18:00", "is_open": true},
            "friday": {"open": "09:00", "close": "18:00", "is_open": true},
            "saturday": {"open": "09:00", "close": "14:00", "is_open": true},
            "sunday": {"open": "00:00", "close": "00:00", "is_open": false}
        }
    }'::jsonb,
    ui_config JSONB NOT NULL DEFAULT '{
        "resource_type": "person",
        "resource_label": "Specialist",
        "service_label": "Service",
        "show_staff_selection": true,
        "intake_fields": []
    }'::jsonb,
    stripe_account_id TEXT,
    stripe_charges_enabled BOOLEAN NOT NULL DEFAULT false,
    platform_fee_percent NUMERIC(4,2) NOT NULL DEFAULT 2.50,
    platform_fee_fixed NUMERIC(10,2) NOT NULL DEFAULT 0.30,
    rating_avg NUMERIC(3,2) NOT NULL DEFAULT 0.0,
    rating_count INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 4. BUSINESS STAFF TABLE
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.business_staff (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    specialty TEXT,
    bio TEXT,
    avatar_url TEXT,
    schedule_override JSONB DEFAULT '{}'::jsonb,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 5. SERVICES TABLE
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.services (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    description TEXT,
    duration_minutes INT NOT NULL DEFAULT 30,
    price NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    currency TEXT NOT NULL DEFAULT 'USD',
    payment_policy TEXT NOT NULL DEFAULT 'full_upfront' CHECK (payment_policy IN ('full_upfront', 'deposit', 'pay_at_venue')),
    deposit_type TEXT NOT NULL DEFAULT 'percentage' CHECK (deposit_type IN ('percentage', 'fixed')),
    deposit_amount NUMERIC(10,2) NOT NULL DEFAULT 20.00,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 6. BOOKINGS TABLE
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.bookings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    service_id UUID REFERENCES public.services(id) ON DELETE SET NULL,
    staff_id UUID REFERENCES public.business_staff(id) ON DELETE SET NULL,
    booking_model TEXT NOT NULL DEFAULT 'slot_based' CHECK (booking_model IN ('slot_based', 'date_range', 'daily')),
    start_time TIMESTAMPTZ,
    end_time TIMESTAMPTZ,
    date_from DATE,
    date_to DATE,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('awaiting_payment', 'pending', 'confirmed', 'completed', 'cancelled', 'rejected')),
    payment_status TEXT NOT NULL DEFAULT 'unpaid' CHECK (payment_status IN ('unpaid', 'deposit_paid', 'paid_in_full', 'refunded', 'partially_refunded')),
    hold_expires_at TIMESTAMPTZ,
    total_price NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    amount_paid NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    amount_due NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    client_notes TEXT,
    admin_notes TEXT,
    cancellation_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 7. PAYMENTS & REFUNDS TABLES
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    stripe_session_id TEXT UNIQUE,
    stripe_payment_intent_id TEXT UNIQUE,
    gross_amount NUMERIC(10,2) NOT NULL,
    application_fee_amount NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    stripe_fee_amount NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    net_amount NUMERIC(10,2) NOT NULL,
    currency TEXT NOT NULL DEFAULT 'usd',
    payment_status TEXT NOT NULL DEFAULT 'succeeded',
    receipt_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.refunds (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    payment_id UUID NOT NULL REFERENCES public.payments(id) ON DELETE CASCADE,
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    stripe_refund_id TEXT UNIQUE,
    amount NUMERIC(10,2) NOT NULL,
    reason TEXT,
    status TEXT NOT NULL DEFAULT 'succeeded',
    created_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 8. NOTIFICATIONS & REVIEWS TABLES
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    business_id UUID REFERENCES public.businesses(id) ON DELETE CASCADE,
    booking_id UUID REFERENCES public.bookings(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    type TEXT NOT NULL DEFAULT 'booking_status',
    is_read BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    booking_id UUID UNIQUE REFERENCES public.bookings(id) ON DELETE CASCADE,
    rating INT NOT NULL CHECK (rating >= 1 AND rating <= 5),
    comment TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 9. INDEXES
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_businesses_category ON public.businesses(category);
CREATE INDEX IF NOT EXISTS idx_businesses_owner ON public.businesses(owner_id);
CREATE INDEX IF NOT EXISTS idx_businesses_template ON public.businesses(template_id);
CREATE INDEX IF NOT EXISTS idx_business_templates_category ON public.business_templates(category_id);
CREATE INDEX IF NOT EXISTS idx_services_business ON public.services(business_id);
CREATE INDEX IF NOT EXISTS idx_staff_business ON public.business_staff(business_id);
CREATE INDEX IF NOT EXISTS idx_bookings_business ON public.bookings(business_id);
CREATE INDEX IF NOT EXISTS idx_bookings_client ON public.bookings(client_id);
CREATE INDEX IF NOT EXISTS idx_bookings_date ON public.bookings(start_time, date_from);
CREATE INDEX IF NOT EXISTS idx_payments_booking_id ON public.payments(booking_id);
CREATE INDEX IF NOT EXISTS idx_payments_business_id ON public.payments(business_id);
CREATE INDEX IF NOT EXISTS idx_refunds_booking_id ON public.refunds(booking_id);
CREATE INDEX IF NOT EXISTS idx_notifications_user ON public.notifications(user_id, is_read);
CREATE INDEX IF NOT EXISTS idx_reviews_business ON public.reviews(business_id);

-- =====================================================================
-- 10. ROW LEVEL SECURITY (RLS)
-- =====================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.businesses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.refunds ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reviews ENABLE ROW LEVEL SECURITY;

-- Public read policies
CREATE POLICY "Public read active categories" ON public.business_categories FOR SELECT USING (is_active = true);
CREATE POLICY "Public read active templates" ON public.business_templates FOR SELECT USING (is_active = true);
CREATE POLICY "Public read active businesses" ON public.businesses FOR SELECT USING (is_active = true OR auth.uid() = owner_id);
CREATE POLICY "Public read active staff" ON public.business_staff FOR SELECT USING (is_active = true);
CREATE POLICY "Public read active services" ON public.services FOR SELECT USING (is_active = true);
CREATE POLICY "Public read reviews" ON public.reviews FOR SELECT USING (true);

-- Authenticated profiles
CREATE POLICY "Users view profiles" ON public.profiles FOR SELECT TO authenticated USING (true);
CREATE POLICY "Users insert profile" ON public.profiles FOR INSERT TO authenticated WITH CHECK (auth.uid() = id);
CREATE POLICY "Users update profile" ON public.profiles FOR UPDATE TO authenticated USING (auth.uid() = id);

-- Owners manage businesses, staff, services
CREATE POLICY "Owners create businesses" ON public.businesses FOR INSERT TO authenticated WITH CHECK (auth.uid() = owner_id);
CREATE POLICY "Owners update businesses" ON public.businesses FOR UPDATE TO authenticated USING (auth.uid() = owner_id);

CREATE POLICY "Owners manage staff" ON public.business_staff FOR ALL TO authenticated USING (
    EXISTS (SELECT 1 FROM public.businesses b WHERE b.id = business_id AND b.owner_id = auth.uid())
);

CREATE POLICY "Owners manage services" ON public.services FOR ALL TO authenticated USING (
    EXISTS (SELECT 1 FROM public.businesses b WHERE b.id = business_id AND b.owner_id = auth.uid())
);

-- Bookings policies
CREATE POLICY "Users view bookings" ON public.bookings FOR SELECT TO authenticated USING (
    client_id = auth.uid() OR EXISTS (SELECT 1 FROM public.businesses b WHERE b.id = business_id AND b.owner_id = auth.uid())
);
CREATE POLICY "Clients create bookings" ON public.bookings FOR INSERT TO authenticated WITH CHECK (client_id = auth.uid());
/*
-- Gene - Nov, 03, 2026: Loose update policy allowing clients to alter all columns
CREATE POLICY "Users update bookings" ON public.bookings FOR UPDATE TO authenticated USING (
    client_id = auth.uid() OR EXISTS (SELECT 1 FROM public.businesses b WHERE b.id = business_id AND b.owner_id = auth.uid())
);
*/
-- Gene - Nov, 05, 2026: Hardened bookings policies separating owner management and client cancellation only
CREATE POLICY "Business owners update bookings" ON public.bookings FOR UPDATE TO authenticated USING (
    EXISTS (SELECT 1 FROM public.businesses b WHERE b.id = business_id AND b.owner_id = auth.uid())
);
CREATE POLICY "Clients can only cancel bookings" ON public.bookings FOR UPDATE TO authenticated USING (
    client_id = auth.uid()
) WITH CHECK (
    client_id = auth.uid() AND status = 'cancelled'
);

-- Payments & Refunds policies
CREATE POLICY "Users view payments" ON public.payments FOR SELECT TO authenticated USING (
    client_id = auth.uid() OR business_id IN (SELECT id FROM public.businesses WHERE owner_id = auth.uid())
);
CREATE POLICY "Users view refunds" ON public.refunds FOR SELECT TO authenticated USING (
    booking_id IN (SELECT id FROM public.bookings WHERE client_id = auth.uid() OR business_id IN (SELECT id FROM public.businesses WHERE owner_id = auth.uid()))
);

-- Notifications
CREATE POLICY "Users view notifications" ON public.notifications FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "Users update notifications" ON public.notifications FOR UPDATE TO authenticated USING (user_id = auth.uid());

-- Reviews
DROP POLICY IF EXISTS "Clients create reviews" ON public.reviews;
CREATE POLICY "Clients create reviews" ON public.reviews FOR INSERT TO authenticated WITH CHECK (
    client_id = auth.uid()
    AND EXISTS (
        SELECT 1 FROM public.bookings bk
        WHERE bk.id = booking_id AND bk.client_id = auth.uid() AND bk.status = 'completed'
    )
);
CREATE POLICY "Clients update reviews" ON public.reviews FOR UPDATE TO authenticated USING (client_id = auth.uid());

-- =====================================================================
-- 11. AUTOMATIC PROFILE CREATION TRIGGER
-- =====================================================================
/*
-- Gene - Nov, 03, 2026: Automatic profile creation trigger without search_path and loose role assignment
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (id, email, full_name, role, avatar_url)
    VALUES (
        NEW.id,
        NEW.email,
        COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1)),
        COALESCE(NEW.raw_user_meta_data->>'role', 'client'),
        NEW.raw_user_meta_data->>'avatar_url'
    )
    ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        full_name = EXCLUDED.full_name;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
*/
-- Gene - Nov, 05, 2026: Hardened profile creation with secure search_path and non-escalatable role logic
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (id, email, full_name, role, avatar_url)
    VALUES (
        NEW.id,
        NEW.email,
        COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1)),
        CASE 
            WHEN NEW.raw_user_meta_data->>'role' = 'business_owner' THEN 'business_owner'
            ELSE 'client'
        END,
        NEW.raw_user_meta_data->>'avatar_url'
    )
    ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        full_name = EXCLUDED.full_name;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- =====================================================================
-- 12. SEED DATA (CATEGORIES & TEMPLATES)
-- =====================================================================
INSERT INTO public.business_categories (id, name, slug, description, icon, display_order)
VALUES 
    ('c0000001-0000-0000-0000-000000000001', 'Healthcare & Clinics', 'healthcare-clinics', 'Dental practices, medical specialists, physical therapy, and clinical care.', 'medical_services_rounded', 1),
    ('c0000002-0000-0000-0000-000000000002', 'Wellness & Therapy', 'wellness-therapy', 'Mental health counseling, specialized post-op recovery retreats, and nutrition.', 'spa_rounded', 2),
    ('c0000003-0000-0000-0000-000000000003', 'Beauty & Personal Care', 'beauty-personal-care', 'Hair salons, barbershops, esthetics, medical spas, and nail care.', 'content_cut_rounded', 3),
    ('c0000004-0000-0000-0000-000000000004', 'Fitness & Coaching', 'fitness-coaching', '1-on-1 personal training, golf/tennis instruction, and specialized private coaching.', 'fitness_center_rounded', 4),
    ('c0000005-0000-0000-0000-000000000005', 'Professional Consulting', 'professional-consulting', 'Legal counsel, certified tax/accounting, financial advising, and architecture review.', 'gavel_rounded', 5),
    ('c0000006-0000-0000-0000-000000000006', 'Studios & Space Rentals', 'studios-space-rentals', 'Photography cycloramas, podcast/audio booths, and private production suites.', 'meeting_room_rounded', 6)
ON CONFLICT (id) DO NOTHING;

-- Gene - Nov, 22, 2026: Replaced broken non-hex template IDs ('t0000001') with valid hex UUIDs ('b0000001') and synced all 11 templates in Section 17
/*
INSERT INTO public.business_templates (
    id, category_id, name, slug, description, icon, booking_model,
    default_settings, ui_config, starter_services, starter_staff_roles, display_order
) VALUES 
(
    't0000001-0000-0000-0000-000000000001',
    'c0000001-0000-0000-0000-000000000001',
    'Dental Care Clinic',
    'dental-clinic',
    'Perfect for general dentists, orthodontists, periodontists, and oral surgeons.',
    'medical_information_rounded',
    'slot_based',
    '{"slot_interval_minutes": 30, "buffer_minutes": 10, "requires_approval": false, "working_hours": {"monday": {"open": "09:00", "close": "18:00", "is_open": true}, "tuesday": {"open": "09:00", "close": "18:00", "is_open": true}, "wednesday": {"open": "09:00", "close": "18:00", "is_open": true}, "thursday": {"open": "09:00", "close": "18:00", "is_open": true}, "friday": {"open": "09:00", "close": "17:00", "is_open": true}, "saturday": {"open": "10:00", "close": "15:00", "is_open": true}, "sunday": {"open": "00:00", "close": "00:00", "is_open": false}}}'::jsonb,
    '{"resource_type": "person", "resource_label": "Dentist / Specialist", "service_label": "Dental Treatment", "show_staff_selection": true, "intake_fields": [{"id": "dental_insurance", "label": "Do you have dental insurance?", "type": "boolean", "required": false}, {"id": "insurance_carrier", "label": "Insurance Provider / Member ID", "type": "text", "placeholder": "e.g. Delta Dental / Cigna", "required": false}, {"id": "anesthesia_allergies", "label": "Allergies to local anesthesia, latex, or antibiotics?", "type": "text", "placeholder": "None or specify", "required": false}, {"id": "chief_complaint", "label": "Primary reason for visit / symptoms", "type": "textarea", "placeholder": "Checkup, tooth sensitivity, toothache...", "required": true}]}'::jsonb,
    '[{"name": "Comprehensive Exam & Digital X-Ray", "description": "Full mouth exam, digital radiography, and preventive gum scoring.", "duration_minutes": 45, "price": 120.00, "payment_policy": "deposit_required", "deposit_amount": 30.00}, {"name": "Preventive Teeth Cleaning (Prophylaxis)", "description": "Ultrasonic scaling, stain removal, and fluoride polish.", "duration_minutes": 45, "price": 95.00, "payment_policy": "pay_at_venue"}, {"name": "In-Office Teeth Whitening", "description": "Professional 60-minute accelerated light-activated whitening treatment.", "duration_minutes": 60, "price": 350.00, "payment_policy": "deposit_required", "deposit_amount": 50.00}, {"name": "Orthodontic & Invisalign Consultation", "description": "3D intraoral digital scan and smile simulation.", "duration_minutes": 30, "price": 50.00, "payment_policy": "full_upfront"}]'::jsonb,
    '["General Dentist", "Lead Orthodontist", "Dental Hygienist", "Oral Surgeon"]'::jsonb,
    1
),
(
    't0000001-0000-0000-0000-000000000002',
    'c0000001-0000-0000-0000-000000000001',
    'Medical Specialist & Dermatology',
    'medical-dermatology',
    'Ideal for dermatologists, pediatricians, cardiologists, and outpatient clinical consultations.',
    'health_and_safety_rounded',
    'slot_based',
    '{"slot_interval_minutes": 45, "buffer_minutes": 15, "requires_approval": false, "working_hours": {"monday": {"open": "08:30", "close": "17:30", "is_open": true}, "tuesday": {"open": "08:30", "close": "17:30", "is_open": true}, "wednesday": {"open": "08:30", "close": "17:30", "is_open": true}, "thursday": {"open": "08:30", "close": "17:30", "is_open": true}, "friday": {"open": "08:30", "close": "16:00", "is_open": true}, "saturday": {"open": "00:00", "close": "00:00", "is_open": false}, "sunday": {"open": "00:00", "close": "00:00", "is_open": false}}}'::jsonb,
    '{"resource_type": "person", "resource_label": "Physician / Doctor", "service_label": "Consultation / Procedure", "show_staff_selection": true, "intake_fields": [{"id": "medical_history", "label": "Relevant past medical conditions or surgeries", "type": "textarea", "placeholder": "None or list conditions", "required": false}, {"id": "current_medications", "label": "Current daily medications / dosages", "type": "text", "placeholder": "e.g. Lisinopril 10mg", "required": false}, {"id": "referral_doctor", "label": "Referring Doctor (if applicable)", "type": "text", "placeholder": "Doctor name or clinic", "required": false}]}'::jsonb,
    '[{"name": "New Patient Clinical Consultation", "description": "Comprehensive physical evaluation and diagnostics review.", "duration_minutes": 45, "price": 180.00, "payment_policy": "deposit_required", "deposit_amount": 50.00}, {"name": "Targeted Follow-up & Treatment Review", "description": "Ongoing care monitoring and prescription adjustment.", "duration_minutes": 30, "price": 95.00, "payment_policy": "pay_at_venue"}, {"name": "Clinical Skin Check & Biopsy Review", "description": "Full-body dermatoscope inspection of moles and lesions.", "duration_minutes": 45, "price": 220.00, "payment_policy": "deposit_required", "deposit_amount": 50.00}]'::jsonb,
    '["Board Certified Dermatologist", "Attending Physician", "Clinical Nurse Specialist"]'::jsonb,
    2
),
(
    't0000001-0000-0000-0000-000000000003',
    'c0000002-0000-0000-0000-000000000002',
    'Post-Op Recovery & Wellness Suites',
    'recovery-suites',
    'Specialized multi-day post-operative clinical suites with nursing supervision and rehabilitation support.',
    'hotel_rounded',
    'date_range',
    '{"checkin_time": "14:00", "checkout_time": "11:00", "min_days": 2, "max_days": 30, "requires_approval": true}'::jsonb,
    '{"resource_type": "facility", "resource_label": "Care Suite / Room", "service_label": "Recovery Tier", "show_staff_selection": false, "intake_fields": [{"id": "surgery_type", "label": "Surgical procedure type & hospital", "type": "text", "placeholder": "e.g. Orthopedic knee replacement at UCSF", "required": true}, {"id": "surgery_date", "label": "Surgery discharge date", "type": "text", "placeholder": "MM/DD/YYYY", "required": true}, {"id": "mobility_level", "label": "Assistance needed (Wheelchair, Walker, Bedbound)", "type": "text", "placeholder": "Describe mobility needs", "required": true}, {"id": "dietary_restrictions", "label": "Nutritional restrictions / allergies", "type": "text", "placeholder": "e.g. Low sodium, Diabetic, Gluten-free", "required": false}]}'::jsonb,
    '[{"name": "Private Clinical Recovery Suite (Per Night)", "description": "Private suite with 24/7 dedicated RN monitoring, physical therapy access, and chef-curated meals.", "duration_minutes": 1440, "price": 450.00, "payment_policy": "deposit_required", "deposit_amount": 100.00}, {"name": "Executive Care Suite & Companion Bed (Per Night)", "description": "Expanded double suite accommodating patient and accompanying family member.", "duration_minutes": 1440, "price": 650.00, "payment_policy": "deposit_required", "deposit_amount": 150.00}]'::jsonb,
    '["Lead Registered Nurse (RN)", "Physical Therapist", "Nutritional Coordinator"]'::jsonb,
    3
)
ON CONFLICT (id) DO NOTHING;
*/

-- Gene - Nov, 15, 2026: Added Automotive & Detailing category and Car Wash / Auto Detailing templates
INSERT INTO public.business_categories (id, name, slug, description, icon, display_order)
VALUES (
    'c0000007-0000-0000-0000-000000000007',
    'Automotive & Detailing',
    'automotive-detailing',
    'Car wash, ceramic coatings, interior steam sanitization, and mobile detailing fleets.',
    'local_car_wash_rounded',
    7
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.business_templates (
    id, category_id, name, slug, description, icon, booking_model,
    default_settings, ui_config, starter_services, starter_staff_roles, display_order
)
VALUES
(
    'b0000001-0000-0000-0000-000000000010',
    'c0000007-0000-0000-0000-000000000007',
    'Auto Detailing & Car Wash',
    'auto-detailing-car-wash',
    'Hand foam washes, interior steam extraction, 1-step machine polish, and multi-year ceramic paint coatings.',
    'local_car_wash_rounded',
    'slot_based',
    '{"slot_interval_minutes": 30, "buffer_minutes": 10, "requires_approval": false, "deposit_percent": 25.0, "cancellation_window_hours": 24, "advance_booking_days": 30, "min_notice_hours": 2, "working_hours": {"monday": {"open": "08:00", "close": "18:00", "is_open": true}, "tuesday": {"open": "08:00", "close": "18:00", "is_open": true}, "wednesday": {"open": "08:00", "close": "18:00", "is_open": true}, "thursday": {"open": "08:00", "close": "18:00", "is_open": true}, "friday": {"open": "08:00", "close": "18:00", "is_open": true}, "saturday": {"open": "08:00", "close": "18:00", "is_open": true}, "sunday": {"open": "09:00", "close": "16:00", "is_open": true}}}'::jsonb,
    '{"resource_type": "bay_and_technician", "resource_label": "Detailing Bay & Specialist", "service_label": "Auto Detailing Package", "show_staff_selection": true, "intake_fields": [{"id": "vehicle_type", "label": "Vehicle Size & Class", "type": "select", "required": true, "options": ["Sedan / Hatchback", "Mid-Size SUV / Crossover", "Full-Size SUV / Pickup Truck", "Minivan / Commercial Van"]}, {"id": "vehicle_make_model_year", "label": "Vehicle Year, Make & Model", "type": "text", "required": true, "placeholder": "e.g. 2024 Porsche Macan, Chalk White"}, {"id": "license_plate", "label": "License Plate # & State", "type": "text", "required": true, "placeholder": "e.g. 7XYZ123 (CA)"}, {"id": "heavy_soiling_pet_hair", "label": "Excessive pet hair, interior mold, or heavy caked mud?", "type": "boolean", "required": true, "helper_text": "Additional manual steam extraction surcharge ($30-$50) may apply at intake inspection."}, {"id": "ceramic_matte_paint", "label": "Vehicle has existing ceramic coating, matte paint, or protective vinyl wrap?", "type": "boolean", "required": false, "helper_text": "Ensures pH-neutral foam wash and contact-free drying towels."}, {"id": "special_requests", "label": "Interior focus areas or special requests", "type": "textarea", "required": false, "placeholder": "Cup holder stains, engine bay wipe, child car seat sanitized..."}]}'::jsonb,
    '[{"name": "Signature Hand Wash & Wheel Decon", "description": "Touchless pre-foam, 2-bucket hand wash, iron wheel decontamination, and tire dressing.", "duration_minutes": 45, "price": 55.00, "payment_policy": "pay_at_venue"}, {"name": "Executive Interior Steam & Leather Care", "description": "Deep dry steam extraction, vents sanitized, leather conditioned, and carpet shampoo.", "duration_minutes": 90, "price": 165.00, "payment_policy": "deposit_required", "deposit_amount": 40.00}, {"name": "Complete Diamond Detail (In & Out)", "description": "Full exterior clay bar decontamination, 1-month sealant, and intensive interior steam sanitize.", "duration_minutes": 150, "price": 280.00, "payment_policy": "deposit_required", "deposit_amount": 70.00}, {"name": "1-Step Paint Correction & Machine Polish", "description": "Swirl mark and light scratch elimination restoring gloss and optical depth.", "duration_minutes": 180, "price": 380.00, "payment_policy": "deposit_required", "deposit_amount": 95.00}, {"name": "3-Year Pro Ceramic Coating Package", "description": "Full paint decontamination, multi-stage prep, and 9H SiO2 ceramic liquid glass application.", "duration_minutes": 240, "price": 850.00, "payment_policy": "deposit_required", "deposit_amount": 200.00}, {"name": "Engine Bay Steam Clean & Dressing", "description": "Safe low-moisture steam degreasing of plastics and hoses with satin UV protectant.", "duration_minutes": 45, "price": 75.00, "payment_policy": "pay_at_venue"}, {"name": "Headlight Restoration & UV Sealant", "description": "Wet-sanding yellowed foggy polycarbonate headlights with clear ceramic cure.", "duration_minutes": 45, "price": 90.00, "payment_policy": "pay_at_venue"}]'::jsonb,
    '["Bay 1: Master Certified Detailer & Paint Corrector", "Bay 2: Senior Interior Steam Specialist", "Bay 3: Ceramic Coating Technician"]'::jsonb,
    10
),
(
    'b0000001-0000-0000-0000-000000000011',
    'c0000007-0000-0000-0000-000000000007',
    'Express & Full-Service Car Wash',
    'express-car-wash',
    'High-throughput snow foam exterior washes, full inside-and-out vacuum packages, undercarriage mud flush, and hand wax bays.',
    'water_drop_rounded',
    'slot_based',
    '{"slot_interval_minutes": 15, "buffer_minutes": 5, "requires_approval": false, "deposit_percent": 0.0, "cancellation_window_hours": 2, "advance_booking_days": 14, "min_notice_hours": 0, "working_hours": {"monday": {"open": "07:00", "close": "20:00", "is_open": true}, "tuesday": {"open": "07:00", "close": "20:00", "is_open": true}, "wednesday": {"open": "07:00", "close": "20:00", "is_open": true}, "thursday": {"open": "07:00", "close": "20:00", "is_open": true}, "friday": {"open": "07:00", "close": "20:00", "is_open": true}, "saturday": {"open": "07:00", "close": "20:00", "is_open": true}, "sunday": {"open": "08:00", "close": "18:00", "is_open": true}}}'::jsonb,
    '{"resource_type": "wash_bay", "resource_label": "Wash Bay", "service_label": "Car Wash Package", "show_staff_selection": true, "intake_fields": [{"id": "vehicle_body_type", "label": "Vehicle Size & Body Type", "type": "select", "required": true, "options": ["Sedan / Coupe / Hatchback", "Compact SUV / Crossover", "Full-Size SUV / 3-Row / Pickup Truck", "Passenger Van / Lifted 4x4"]}, {"id": "vehicle_plate_and_model", "label": "License Plate # & Vehicle Make / Color", "type": "text", "required": true, "placeholder": "e.g. ABC-1234 • Silver Toyota Hilux / White Civic"}, {"id": "wash_addons", "label": "Optional Express Add-Ons (Select any)", "type": "multiselect", "required": false, "options": ["Undercarriage High-Pressure Mud & Salt Flush", "Hydrophobic Rain-Repellent Glass Coat", "Tire Gloss & Alloy Brake-Dust Brightener", "Pet Hair & Trunk Brush Extraction", "Antibacterial AC Vent Mist & Cabin Scent", "Child Car Seat Steam Sanitize"]}, {"id": "roof_rack_clearance_check", "label": "Does vehicle exceed 7 ft height or carry unsecured roof-box / open pickup bed cargo?", "type": "boolean", "required": true, "blocking_condition": true, "blocking_message": "Vehicles over 7 ft clearance or carrying loose roof/bed cargo cannot enter standard wash bays safely. Please remove loose cargo or contact the wash bay crew for oversize hand-wash clearance.", "helper_text": "Toggle ON only if over 7 ft height or carrying loose exterior items."}, {"id": "matte_wrap_or_ppf", "label": "Matte paint, vinyl wrap, PPF, or aftermarket antenna?", "type": "boolean", "required": false, "helper_text": "Crew will use pH-neutral snow foam and touch-safe microfiber drying."}, {"id": "valuables_acknowledgment", "label": "Pre-Wash Valuables & Exterior Inspection Check", "type": "signature", "required": true, "disclaimer": "I confirm personal valuables have been secured or removed from the cabin/console and power windows/sunroof are fully closed prior to wash bay entry."}]}'::jsonb,
    '[{"name": "Express Exterior Snow Foam & Dry", "description": "High-pressure pre-rinse, thick pH-neutral snow foam bath, spot-free RO rinse, and microfiber air-dry.", "duration_minutes": 20, "price": 18.00, "payment_policy": "pay_at_venue"}, {"name": "Full-Service Inside & Out Car Wash", "description": "Exterior snow foam hand wash, full cabin & trunk vacuum, dash/console wipe, door jambs, and streak-free glass.", "duration_minutes": 35, "price": 32.00, "payment_policy": "pay_at_venue"}, {"name": "SUV & Pickup Heavy Mud + Undercarriage Wash", "description": "High-pressure chassis & wheel-well mud flush, bug/tar removal, rubber mat scrub, and deep interior vacuum.", "duration_minutes": 45, "price": 45.00, "payment_policy": "pay_at_venue"}, {"name": "Deluxe Carnauba Hand Wax & Tire Shine", "description": "Full inside-and-out wash plus warm Brazilian carnauba hand wax for wet-look gloss and UV paint protection.", "duration_minutes": 50, "price": 58.00, "payment_policy": "deposit_required", "deposit_amount": 15.00}, {"name": "Rain-Shield Glass Coat & Alloy Wheel Decon", "description": "Iron brake-dust decontamination on rims, hydrophobic windshield polymer sealant, and satin tire dressing.", "duration_minutes": 40, "price": 48.00, "payment_policy": "pay_at_venue"}, {"name": "VIP Wash + SiO2 Spray Ceramic Sealant", "description": "Touchless foam wash, clay-mitt decon, 3-month hydrophobic SiO2 ceramic spray coat, and full interior wipe-down.", "duration_minutes": 60, "price": 75.00, "payment_policy": "deposit_required", "deposit_amount": 20.00}, {"name": "Cabin Seat Shampoo & Ozone Odor Reset", "description": "Fabric/carpet stain extraction, leather UV conditioning, and antibacterial AC ozone odor neutralizer.", "duration_minutes": 60, "price": 85.00, "payment_policy": "deposit_required", "deposit_amount": 20.00}]'::jsonb,
    '["Wash Bay 1 (Express Snow Foam & Exterior)", "Wash Bay 2 (Full-Service Inside & Out)", "Wash Bay 3 (SUV / Pickup & Hand Wax Bay)"]'::jsonb,
    11
)
ON CONFLICT (id) DO NOTHING;

-- =====================================================================
-- 13. SECURITY HARDENING, ROLE SAFEGUARDS & CONCURRENCY CONSTRAINTS
-- Gene - Nov, 05, 2026: Security protections against role-escalation, booking tampering, and double-booking
-- =====================================================================

-- 1. Enable btree_gist for timestamp range exclusion constraints
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- 2. Prevent Profile Role Self-Escalation
CREATE OR REPLACE FUNCTION public.protect_profile_role()
RETURNS TRIGGER AS $$
BEGIN
    IF (OLD.role IS DISTINCT FROM NEW.role) THEN
        IF auth.uid() = OLD.id AND auth.role() = 'authenticated' THEN
            IF OLD.role != 'admin' THEN
                RAISE EXCEPTION 'Access Denied: Users are not permitted to alter their account role.';
            END IF;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_protect_profile_role ON public.profiles;
CREATE TRIGGER trg_protect_profile_role
    BEFORE UPDATE OF role ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.protect_profile_role();

-- 3. Prevent Client Tampering with Financial / Payment Columns
CREATE OR REPLACE FUNCTION public.protect_booking_financial_fields()
RETURNS TRIGGER AS $$
BEGIN
    IF auth.role() = 'authenticated' AND auth.uid() = OLD.client_id AND NOT EXISTS (
        SELECT 1 FROM public.businesses b WHERE b.id = OLD.business_id AND b.owner_id = auth.uid()
    ) THEN
        IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status != 'cancelled' THEN
            RAISE EXCEPTION 'Clients are only permitted to cancel bookings.';
        END IF;

        IF NEW.payment_status IS DISTINCT FROM OLD.payment_status OR
           NEW.amount_paid IS DISTINCT FROM OLD.amount_paid OR
           NEW.amount_due IS DISTINCT FROM OLD.amount_due OR
           NEW.total_price IS DISTINCT FROM OLD.total_price THEN
            RAISE EXCEPTION 'Direct client manipulation of financial or payment columns is forbidden.';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS trg_protect_booking_financial_fields ON public.bookings;
CREATE TRIGGER trg_protect_booking_financial_fields
    BEFORE UPDATE ON public.bookings
    FOR EACH ROW EXECUTE FUNCTION public.protect_booking_financial_fields();

-- 4. Exclusion Constraint: Prevent Overlapping Staff Appointments (No Double-Booking)
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'no_overlapping_staff_slots'
    ) THEN
        ALTER TABLE public.bookings ADD CONSTRAINT no_overlapping_staff_slots
        EXCLUDE USING gist (
            business_id WITH =,
            staff_id WITH =,
            tstzrange(start_time, end_time) WITH &&
        ) WHERE (
            staff_id IS NOT NULL AND 
            start_time IS NOT NULL AND 
            end_time IS NOT NULL AND 
            status NOT IN ('cancelled', 'rejected')
        );
    END IF;
END $$;

-- =====================================================================
-- 14. AUTOMATED DUAL-STAGE REMINDER TRACKING
-- Gene - Nov, 05, 2026: Idempotent columns for 24-hour notice and 2-hour arrival SMS/email dispatch
-- =====================================================================
ALTER TABLE public.bookings
ADD COLUMN IF NOT EXISTS reminder_24h_sent TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS reminder_2h_sent TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_bookings_reminder_lookup 
ON public.bookings(status, start_time, reminder_24h_sent, reminder_2h_sent)
WHERE status = 'confirmed';

-- =====================================================================
-- 15. HIGH-SCALE COMPOSITE INDEXES, PERSISTENT CRM DOSSIERS & RPCS
-- Gene - Nov, 07, 2026: Added composite indexes, client_crm_dossiers table with RLS, and slot/CRM RPCs
-- Gene - Nov, 08, 2026: Hardened get_business_crm_profiles with strict owner/admin RBAC & bounded pagination
-- =====================================================================

CREATE INDEX IF NOT EXISTS idx_bookings_business_start_status
    ON public.bookings(business_id, start_time, status);

CREATE INDEX IF NOT EXISTS idx_bookings_business_date_from_status
    ON public.bookings(business_id, date_from, status);

CREATE INDEX IF NOT EXISTS idx_businesses_active_category_rating
    ON public.businesses(is_active, category, rating_avg DESC);

CREATE TABLE IF NOT EXISTS public.client_crm_dossiers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    medical_flags JSONB NOT NULL DEFAULT '[]'::jsonb,
    internal_staff_notes JSONB NOT NULL DEFAULT '[]'::jsonb,
    status_tag_override TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE(business_id, client_id)
);

CREATE INDEX IF NOT EXISTS idx_crm_dossiers_business_client
    ON public.client_crm_dossiers(business_id, client_id);

ALTER TABLE public.client_crm_dossiers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Business owners can view their client CRM dossiers" ON public.client_crm_dossiers;
CREATE POLICY "Business owners can view their client CRM dossiers"
ON public.client_crm_dossiers FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
);

DROP POLICY IF EXISTS "Business owners can manage their client CRM dossiers" ON public.client_crm_dossiers;
CREATE POLICY "Business owners can manage their client CRM dossiers"
ON public.client_crm_dossiers FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
);

CREATE OR REPLACE FUNCTION public.get_busy_slots_for_date(
    p_business_id UUID,
    p_date DATE,
    p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (
    booking_id UUID,
    staff_id UUID,
    start_time TIMESTAMPTZ,
    end_time TIMESTAMPTZ,
    status TEXT,
    hold_expires_at TIMESTAMPTZ
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        b.id AS booking_id,
        b.staff_id,
        b.start_time,
        b.end_time,
        b.status,
        b.hold_expires_at
    FROM public.bookings b
    WHERE b.business_id = p_business_id
      AND b.start_time IS NOT NULL
      AND b.end_time IS NOT NULL
      AND (b.start_time AT TIME ZONE 'UTC')::date = p_date
      AND (p_staff_id IS NULL OR b.staff_id IS NULL OR b.staff_id = p_staff_id)
      AND b.status NOT IN ('cancelled', 'rejected')
      AND (
          b.status != 'awaiting_payment'
          OR (b.hold_expires_at IS NOT NULL AND b.hold_expires_at > now())
      );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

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
    v_weekday TEXT;
    v_day_cfg JSONB;
    v_is_open BOOLEAN;
    v_open_str TEXT;
    v_close_str TEXT;
    v_step_interval INT;
    v_slot_duration INT;
    v_buffer_minutes INT;
    v_day_start TIMESTAMPTZ;
    v_day_end TIMESTAMPTZ;
    v_curr TIMESTAMPTZ;
    v_candidate_end TIMESTAMPTZ;
    v_occupied BOOLEAN;
BEGIN
    SELECT b.settings INTO v_settings
    FROM public.businesses b
    WHERE b.id = p_business_id;

    IF v_settings IS NULL THEN
        RETURN;
    END IF;

    v_step_interval := COALESCE((v_settings->>'slot_interval_minutes')::int, 30);
    IF v_step_interval <= 0 THEN v_step_interval := 30; END IF;

    v_slot_duration := COALESCE(NULLIF(p_duration_minutes, 0), v_step_interval);
    v_buffer_minutes := COALESCE((v_settings->>'buffer_minutes')::int, 0);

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

    v_day_start := (p_date::text || ' ' || v_open_str || ':00+00')::timestamptz;
    v_day_end := (p_date::text || ' ' || v_close_str || ':00+00')::timestamptz;

    v_curr := v_day_start;
    WHILE v_curr + make_interval(mins => v_slot_duration) <= v_day_end LOOP
        v_candidate_end := v_curr + make_interval(mins => v_slot_duration);

        SELECT EXISTS (
            SELECT 1
            FROM public.bookings bk
            WHERE bk.business_id = p_business_id
              AND bk.start_time IS NOT NULL
              AND bk.end_time IS NOT NULL
              AND (p_staff_id IS NULL OR bk.staff_id IS NULL OR bk.staff_id = p_staff_id)
              AND bk.status NOT IN ('cancelled', 'rejected')
              AND (
                  bk.status != 'awaiting_payment'
                  OR (bk.hold_expires_at IS NOT NULL AND bk.hold_expires_at > now())
              )
              AND v_curr < (bk.end_time + make_interval(mins => v_buffer_minutes))
              AND (v_candidate_end + make_interval(mins => v_buffer_minutes)) > bk.start_time
        ) INTO v_occupied;

        slot_start := v_curr;
        slot_end := v_candidate_end;
        is_available := NOT v_occupied;
        RETURN NEXT;

        v_curr := v_curr + make_interval(mins => v_step_interval);
    END LOOP;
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
BEGIN
    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (
            NOT EXISTS (
                SELECT 1 FROM public.businesses b
                WHERE b.id = p_business_id AND b.owner_id = auth.uid()
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.profiles p
                WHERE p.id = auth.uid() AND p.role = 'admin'
            )
        ) THEN
            RAISE EXCEPTION 'Forbidden: Only the business owner or platform administrator may access client CRM dossiers.';
        END IF;
    END IF;

    RETURN QUERY
    WITH agg AS (
        SELECT
            b.client_id,
            SUM(CASE WHEN b.status IN ('completed', 'confirmed', 'checked_in', 'in_service') THEN b.total_price ELSE 0 END) AS spend,
            COUNT(*) FILTER (WHERE b.status IN ('completed', 'confirmed', 'checked_in', 'in_service')) AS visits,
            COUNT(*) FILTER (WHERE b.status IN ('rejected')) AS no_shows,
            MIN(b.start_time) AS first_v,
            MAX(b.start_time) AS last_v
        FROM public.bookings b
        WHERE b.business_id = p_business_id
        GROUP BY b.client_id
    )
    SELECT
        agg.client_id,
        COALESCE(p.full_name, 'Patient / Client') AS full_name,
        COALESCE(p.email, 'client@example.com') AS email,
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

REVOKE EXECUTE ON FUNCTION public.get_business_crm_profiles(UUID, INT, INT) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_business_crm_profiles(UUID, INT, INT) TO authenticated, service_role;

-- =====================================================================
-- 16. HYBRID PAYMENT METHODS & REALTIME LEDGER
-- Gene - Nov, 07, 2026: Added GCash, Maya, Bank Transfer, and Stripe Card columns + Realtime publication
-- Gene - Nov, 08, 2026: Added non-negative financial integrity constraint on bookings
-- =====================================================================

ALTER TABLE public.bookings
ADD COLUMN IF NOT EXISTS payment_method TEXT DEFAULT 'stripe_card',
ADD COLUMN IF NOT EXISTS payment_reference TEXT,
ADD COLUMN IF NOT EXISTS payment_sender TEXT;

ALTER TABLE public.payments
ADD COLUMN IF NOT EXISTS payment_method TEXT NOT NULL DEFAULT 'stripe_card',
ADD COLUMN IF NOT EXISTS reference_number TEXT,
ADD COLUMN IF NOT EXISTS sender_account TEXT;

CREATE INDEX IF NOT EXISTS idx_payments_payment_method ON public.payments(payment_method);
CREATE INDEX IF NOT EXISTS idx_payments_reference_number ON public.payments(reference_number);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime' AND tablename = 'payments'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.payments;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_bookings_non_negative_amounts'
    ) THEN
        ALTER TABLE public.bookings
        ADD CONSTRAINT chk_bookings_non_negative_amounts
        CHECK (
            total_price >= 0 AND
            COALESCE(amount_paid, 0) >= 0 AND
            COALESCE(amount_due, 0) >= 0
        );
    END IF;
END $$;




-- =====================================================================
-- 17. DATABASE-DRIVEN PLATFORM SETTINGS, CONSTRAINTS, RPCS & TEMPLATE SYNC
-- =====================================================================
-- Gene - Nov, 22, 2026: Database-Driven Setup & Production Hardening Migration
-- 1. Creates `public.platform_settings` table with RLS and seeds universal currencies, booking models, scheduling presets, payment channels, CRM thresholds/presets, standee presets, and branding
-- 2. Fixes constraints on `profiles.role`, `services.payment_policy`, `bookings.status`, `bookings.payment_status`, and `bookings.client_id` nullable for walk-ins
-- 3. Adds missing operational columns on `bookings` (`checked_in_at`, `in_service_at`, `qr_token`, `intake_responses`, `walkin_client_name`, `currency`)
-- 4. Fixes multi-tenant staff & walk-in RLS policies on `bookings` and `businesses`
-- 5. Adds secure `reschedule_client_booking` and `submit_manual_payment` RPCs
-- 6. Updates `get_available_slots` RPC to enforce `business_staff.schedule_override` and `min_notice_hours`
-- 7. Syncs all 7 categories and 11+ business templates with valid hex UUIDs (`b0000001-...`), universal `ui_config` labels, currency, and explicit `deposit_type`

-- =====================================================================
-- 1. PLATFORM SETTINGS TABLE (Database-Driven Global Configuration)
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.platform_settings (
    key TEXT PRIMARY KEY,
    value JSONB NOT NULL,
    description TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.platform_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read platform settings" ON public.platform_settings;
CREATE POLICY "Public read platform settings"
ON public.platform_settings FOR SELECT
USING (true);

DROP POLICY IF EXISTS "Admins manage platform settings" ON public.platform_settings;
CREATE POLICY "Admins manage platform settings"
ON public.platform_settings FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid() AND p.role = 'admin'
    )
);

INSERT INTO public.platform_settings (key, value, description)
VALUES
    (
        'supported_currencies',
        '[
            {"code": "USD", "symbol": "$", "name": "US Dollar"},
            {"code": "PHP", "symbol": "₱", "name": "Philippine Peso"},
            {"code": "EUR", "symbol": "€", "name": "Euro"},
            {"code": "GBP", "symbol": "£", "name": "British Pound"},
            {"code": "SGD", "symbol": "S$", "name": "Singapore Dollar"},
            {"code": "AUD", "symbol": "A$", "name": "Australian Dollar"},
            {"code": "CAD", "symbol": "C$", "name": "Canadian Dollar"},
            {"code": "JPY", "symbol": "¥", "name": "Japanese Yen"}
        ]'::jsonb,
        'Supported ISO currencies and symbols available across business onboarding, catalogs, and checkout'
    ),
    (
        'booking_models',
        '[
            {
                "id": "slot_based",
                "title": "1. Time Slot Appointments",
                "short_label": "Time Slot Appointment",
                "description": "Clients choose a service, select a provider or resource, and book discrete time slots.",
                "icon": "calendar_today"
            },
            {
                "id": "date_range",
                "title": "2. Date Range Booking (Stays & Rentals)",
                "short_label": "Date Range Booking",
                "description": "Clients pick arrival and departure dates with automatic multi-day or nightly rate calculation.",
                "icon": "date_range"
            },
            {
                "id": "daily",
                "title": "3. Daily Session (Day Pass & Capacity)",
                "short_label": "Daily Session",
                "description": "Clients reserve full-day sessions or day passes on available open dates.",
                "icon": "view_day"
            }
        ]'::jsonb,
        'Universal booking model catalog with industry-neutral labels and descriptions'
    ),
    (
        'scheduling_presets',
        '{
            "slot_intervals": [15, 30, 45, 60],
            "buffer_options": [0, 5, 10, 15, 30],
            "open_times": ["06:00", "07:00", "08:00", "08:30", "09:00", "09:30", "10:00", "11:00", "12:00"],
            "close_times": ["14:00", "15:00", "16:00", "17:00", "17:30", "18:00", "19:00", "20:00", "21:00", "22:00", "23:00"],
            "default_advance_booking_days": 14,
            "default_min_notice_hours": 0
        }'::jsonb,
        'Configurable scheduling dropdown presets for admin business setup and slot generation'
    ),
    (
        'payment_channels',
        '[
            {
                "id": "stripe_card",
                "label": "Card (Stripe)",
                "channel_title": "Credit / Debit Card (Stripe)",
                "subtitle": "Online card checkout via Stripe Express",
                "requires_reference": false
            },
            {
                "id": "gcash",
                "label": "GCash",
                "channel_title": "GCash Express / QR Ph",
                "subtitle": "Clients scan QR or transfer to your GCash number and input their 13-digit Reference No.",
                "requires_reference": true,
                "reference_label": "13-Digit GCash Reference No.",
                "reference_hint": "e.g. 9018472615243",
                "sender_label": "Your GCash Name / Mobile No.",
                "sender_hint": "e.g. Alex Reyes (0917-XXX-XXXX)"
            },
            {
                "id": "maya",
                "label": "Maya",
                "channel_title": "Maya Digital Wallet",
                "subtitle": "Direct transfer via Maya mobile number or QR Ph",
                "requires_reference": true,
                "reference_label": "Maya Reference ID",
                "reference_hint": "Enter transaction reference number",
                "sender_label": "Your Maya Name / Mobile No.",
                "sender_hint": "e.g. Alex Reyes (0918-XXX-XXXX)"
            },
            {
                "id": "bank_transfer",
                "label": "Bank Transfer",
                "channel_title": "Bank Transfer (InstaPay / PESONet)",
                "subtitle": "Clients transfer to your business bank account",
                "requires_reference": true,
                "reference_label": "Bank Transfer Reference No.",
                "reference_hint": "Enter transaction reference number",
                "sender_label": "Your Sending Bank & Account Name",
                "sender_hint": "e.g. BPI Savings / Alex Reyes"
            }
        ]'::jsonb,
        'Supported checkout channels and input metadata (merchant receiving accounts stored per business)'
    ),
    (
        'crm_config',
        '{
            "vip_spend_threshold": 350,
            "vip_visits_threshold": 3,
            "regular_visits_threshold": 2,
            "lapsed_days": 90,
            "flag_presets_by_category": {
                "healthcare": ["Penicillin Allergy", "Latex Sensitivity", "Blood Thinners", "High Anxiety", "Lidocaine Sensitivity", "Pregnancy / Nursing"],
                "wellness": ["Essential Oil Sensitivity", "Pregnancy / Prenatal", "Deep Pressure Contraindication", "Mobility Assistance", "Dietary Allergy"],
                "beauty": ["Sensitive Scalp / Skin", "Color / Bleach History", "Keratin / Chemical Treated", "Adhesive / Latex Sensitivity"],
                "fitness": ["Knee / Joint Limitation", "Lower Back Sensitivity", "Asthma / Cardio Note", "Post-Rehab Clearance"],
                "automotive": ["Matte Paint / Vinyl Wrap", "Ceramic Coated", "Oversize / Over 7ft", "Heavy Pet Hair"],
                "default": ["VIP Preference", "Accessibility Needs", "Special Preparation", "Repeat Scheduling Preference"]
            }
        }'::jsonb,
        'Dynamic CRM segmentation thresholds and industry-aware dossier alert flag presets'
    ),
    /*
    (
        'standee_presets',
        '{
            "public_base_url": "https://bookit.app",
            "headlines": [
                "Scan to Book in 30 Seconds",
                "Walk-Ins Welcome — Check Today''s Openings",
                "Reserve Your Spot Now"
            ]
        }'::jsonb,
        'Public booking link base URL and headline presets for QR Standee Studio'
    ),
    */
    -- Gene - Dec, 19, 2026: point default standee base URL at bookit.genexis.dev
    (
        'standee_presets',
        '{
            "public_base_url": "https://bookit.genexis.dev",
            "headlines": [
                "Scan to Book in 30 Seconds",
                "Walk-Ins Welcome — Check Today''s Openings",
                "Reserve Your Spot Now"
            ]
        }'::jsonb,
        'Public booking link base URL and headline presets for QR Standee Studio'
    ),
    (
        'branding',
        '{
            "app_name": "BookIt",
            "discovery_subtitle": "Discover businesses, specialists & services",
            "search_placeholder": "Search businesses, services, or specialists...",
            "default_latitude": 37.7749,
            "default_longitude": -122.4194
        }'::jsonb,
        'Universal marketplace branding strings and default map coordinates'
    )
ON CONFLICT (key) DO UPDATE SET
    value = EXCLUDED.value,
    description = EXCLUDED.description,
    updated_at = now();

-- =====================================================================
-- 2. FIX SCHEMA CONSTRAINTS & MISSING BOOKINGS COLUMNS
-- =====================================================================
ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_role_check;
ALTER TABLE public.profiles
    ADD CONSTRAINT profiles_role_check
    CHECK (role IN ('client', 'staff', 'business_owner', 'admin'));

ALTER TABLE public.services DROP CONSTRAINT IF EXISTS services_payment_policy_check;
ALTER TABLE public.services
    ADD CONSTRAINT services_payment_policy_check
    CHECK (payment_policy IN ('full_upfront', 'deposit', 'deposit_required', 'pay_at_venue', 'free_consultation'));

-- Gene - Nov, 22, 2026: Ensure payment metadata columns exist on bookings and payments tables
-- ALTER TABLE public.bookings
--     ADD COLUMN IF NOT EXISTS checked_in_at TIMESTAMPTZ,
--     ADD COLUMN IF NOT EXISTS in_service_at TIMESTAMPTZ,
--     ADD COLUMN IF NOT EXISTS qr_token TEXT,
--     ADD COLUMN IF NOT EXISTS intake_responses JSONB NOT NULL DEFAULT '{}'::jsonb,
--     ADD COLUMN IF NOT EXISTS walkin_client_name TEXT,
--     ADD COLUMN IF NOT EXISTS currency TEXT NOT NULL DEFAULT 'USD';
ALTER TABLE public.bookings
    ADD COLUMN IF NOT EXISTS checked_in_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS in_service_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS qr_token TEXT,
    ADD COLUMN IF NOT EXISTS intake_responses JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS walkin_client_name TEXT,
    ADD COLUMN IF NOT EXISTS currency TEXT NOT NULL DEFAULT 'USD',
    ADD COLUMN IF NOT EXISTS payment_method TEXT,
    ADD COLUMN IF NOT EXISTS payment_reference TEXT,
    ADD COLUMN IF NOT EXISTS payment_sender TEXT;

ALTER TABLE public.payments
    ADD COLUMN IF NOT EXISTS payment_method TEXT,
    ADD COLUMN IF NOT EXISTS reference_number TEXT,
    ADD COLUMN IF NOT EXISTS sender_account TEXT;

-- Allow NULL client_id for walk-in bookings when walkin_client_name is provided
ALTER TABLE public.bookings ALTER COLUMN client_id DROP NOT NULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_bookings_client_or_walkin'
    ) THEN
        ALTER TABLE public.bookings
        ADD CONSTRAINT chk_bookings_client_or_walkin
        CHECK (client_id IS NOT NULL OR (walkin_client_name IS NOT NULL AND length(trim(walkin_client_name)) > 0));
    END IF;
END $$;

ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS bookings_status_check;
ALTER TABLE public.bookings
    ADD CONSTRAINT bookings_status_check
    CHECK (status IN (
        'awaiting_payment',
        'pending',
        'confirmed',
        'checked_in',
        'in_service',
        'completed',
        'cancelled',
        'rejected',
        'no_show'
    ));

ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS bookings_payment_status_check;
ALTER TABLE public.bookings
    ADD CONSTRAINT bookings_payment_status_check
    CHECK (payment_status IN (
        'unpaid',
        'pending_verification',
        'deposit_paid',
        'paid_in_full',
        'refunded',
        'partially_refunded'
    ));

-- Make handle_booking_status_notification safe when client_id is NULL (walk-ins without user account)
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
                WHEN NEW.status = 'checked_in' THEN 'You are checked in at ' || b_name || '.'
                WHEN NEW.status = 'in_service' THEN 'Your provider at ' || b_name || ' is ready for you now.'
                WHEN NEW.status = 'cancelled' THEN 'Your booking with ' || b_name || ' was cancelled.'
                WHEN NEW.status = 'completed' THEN 'Thank you for visiting ' || b_name || '. Please leave a review!'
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
-- 3. MULTI-TENANT STAFF & WALK-IN RLS POLICIES
-- =====================================================================
DROP POLICY IF EXISTS "Active businesses are publicly viewable" ON public.businesses;
DROP POLICY IF EXISTS "Public read active businesses" ON public.businesses;
CREATE POLICY "Public read active businesses"
ON public.businesses FOR SELECT
USING (
    is_active = true
    OR auth.uid() = owner_id
    OR EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = id AND bs.user_id = auth.uid() AND bs.is_active = true
    )
);

DROP POLICY IF EXISTS "Business owners and staff can create walk-in bookings" ON public.bookings;
CREATE POLICY "Business owners and staff can create walk-in bookings"
ON public.bookings FOR INSERT
TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = business_id AND b.owner_id = auth.uid()
    )
    OR EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = business_id AND bs.user_id = auth.uid() AND bs.is_active = true
    )
);

DROP POLICY IF EXISTS "Assigned staff can view business bookings" ON public.bookings;
CREATE POLICY "Assigned staff can view business bookings"
ON public.bookings FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = business_id AND bs.user_id = auth.uid() AND bs.is_active = true
    )
);

DROP POLICY IF EXISTS "Assigned staff can update operational booking status" ON public.bookings;
CREATE POLICY "Assigned staff can update operational booking status"
ON public.bookings FOR UPDATE
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.business_staff bs
        WHERE bs.business_id = business_id AND bs.user_id = auth.uid() AND bs.is_active = true
    )
);

-- =====================================================================
-- 4. SECURE RPCs FOR CLIENT RESCHEDULE & HYBRID MANUAL PAYMENT
-- =====================================================================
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
    v_business_name TEXT;
    v_conflict_exists BOOLEAN := false;
BEGIN
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF auth.role() IN ('anon', 'authenticated') THEN
        IF auth.uid() IS NULL OR (
            v_booking.client_id IS DISTINCT FROM auth.uid()
            AND NOT EXISTS (
                SELECT 1 FROM public.businesses b
                WHERE b.id = v_booking.business_id AND b.owner_id = auth.uid()
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.business_staff bs
                WHERE bs.business_id = v_booking.business_id AND bs.user_id = auth.uid() AND bs.is_active = true
            )
            AND NOT EXISTS (
                SELECT 1 FROM public.profiles p
                WHERE p.id = auth.uid() AND p.role = 'admin'
            )
        ) THEN
            RAISE EXCEPTION 'Forbidden: You do not have permission to reschedule this booking.';
        END IF;
    END IF;

    IF v_booking.status IN ('cancelled', 'rejected', 'completed', 'in_service', 'no_show') THEN
        RAISE EXCEPTION 'Bookings with status "%" cannot be rescheduled.', v_booking.status;
    END IF;

    IF v_booking.booking_model = 'slot_based' THEN
        IF p_new_start_time IS NULL OR p_new_end_time IS NULL OR p_new_end_time <= p_new_start_time THEN
            RAISE EXCEPTION 'Valid new start_time and end_time are required for slot-based rescheduling.';
        END IF;

        IF v_booking.staff_id IS NOT NULL THEN
            SELECT EXISTS (
                SELECT 1
                FROM public.bookings other
                WHERE other.id <> p_booking_id
                  AND other.business_id = v_booking.business_id
                  AND other.staff_id = v_booking.staff_id
                  AND other.start_time IS NOT NULL
                  AND other.end_time IS NOT NULL
                  AND other.status NOT IN ('cancelled', 'rejected', 'no_show')
                  AND (other.status <> 'awaiting_payment' OR (other.hold_expires_at IS NOT NULL AND other.hold_expires_at > now()))
                  AND tstzrange(other.start_time, other.end_time) && tstzrange(p_new_start_time, p_new_end_time)
            ) INTO v_conflict_exists;

            IF v_conflict_exists THEN
                RAISE EXCEPTION 'Selected time slot is no longer available.';
            END IF;
        END IF;

        UPDATE public.bookings
        SET start_time = p_new_start_time,
            end_time = p_new_end_time,
            reminder_24h_sent = NULL,
            reminder_2h_sent = NULL,
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;
    ELSE
        IF p_new_date_from IS NULL THEN
            RAISE EXCEPTION 'A valid new date_from is required for rescheduling.';
        END IF;

        UPDATE public.bookings
        SET date_from = p_new_date_from,
            date_to = COALESCE(p_new_date_to, v_booking.date_to),
            updated_at = now()
        WHERE id = p_booking_id
        RETURNING * INTO v_booking;
    END IF;

    IF v_booking.client_id IS NOT NULL THEN
        SELECT name INTO v_business_name FROM public.businesses WHERE id = v_booking.business_id;
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_booking.client_id,
            v_booking.business_id,
            v_booking.id,
            'Booking Rescheduled',
            'Your booking at ' || COALESCE(v_business_name, 'BookIt Business') || ' has been rescheduled.',
            'booking_rescheduled'
        );
    END IF;

    RETURN v_booking;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE EXECUTE ON FUNCTION public.reschedule_client_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, DATE, DATE) FROM anon;
GRANT EXECUTE ON FUNCTION public.reschedule_client_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, DATE, DATE) TO authenticated, service_role;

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
    v_app_fee NUMERIC(10,2);
    v_currency TEXT;
    v_ref TEXT;
    v_payment_id UUID;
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

    -- Gene - Nov, 22, 2026: Prevent payment submission on cancelled/rejected or already-settled bookings
    IF v_booking.status IN ('cancelled', 'rejected') THEN
        RAISE EXCEPTION 'Cancelled or rejected bookings cannot accept payments.';
    END IF;

    IF v_booking.payment_status IN ('paid_in_full', 'deposit_paid') THEN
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

    v_remaining_due := GREATEST(ROUND((v_total - v_charge_amount)::numeric, 2), 0.00);
    v_payment_status := CASE
        WHEN v_charge_amount <= 0 THEN 'unpaid'
        WHEN v_remaining_due <= 0 THEN 'paid_in_full'
        ELSE 'deposit_paid'
    END;

    v_app_fee := ROUND(((v_charge_amount * (COALESCE(v_business.platform_fee_percent, 2.50) / 100.0)) + COALESCE(v_business.platform_fee_fixed, 0.30))::numeric, 2);

    UPDATE public.bookings
    SET status = CASE WHEN COALESCE(v_business.settings->>'requires_approval', 'false')::boolean THEN 'pending' ELSE 'confirmed' END,
        payment_status = v_payment_status,
        amount_paid = v_charge_amount,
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
    -- Gene - Nov, 22, 2026: Keep stripe_payment_intent_id NULL for manual transfers to avoid UNIQUE collisions
    VALUES (
        p_booking_id,
        v_booking.business_id,
        COALESCE(v_booking.client_id, v_business.owner_id),
        -- v_ref,
        NULL,
        v_charge_amount,
        v_app_fee,
        0.00,
        v_charge_amount,
        v_currency,
        'succeeded',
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
            'Payment Recorded',
            'Your ' || upper(p_payment_method) || ' payment (' || upper(v_currency) || ' ' || v_charge_amount::text || ', Ref: ' || v_ref || ') has been recorded.',
            'payment_success'
        );
    END IF;

    IF v_business.owner_id IS NOT NULL AND v_business.owner_id IS DISTINCT FROM v_booking.client_id THEN
        INSERT INTO public.notifications (user_id, business_id, booking_id, title, body, type)
        VALUES (
            v_business.owner_id,
            v_booking.business_id,
            v_booking.id,
            'New Payment Received',
            'Direct transfer payment (' || upper(p_payment_method) || ' ' || upper(v_currency) || ' ' || v_charge_amount::text || ', Ref: ' || v_ref || ') submitted.',
            'payment_received'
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

-- =====================================================================
-- 5. UPGRADE get_available_slots RPC (Staff Shift Overrides & Notice Window)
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
    SELECT b.settings INTO v_settings
    FROM public.businesses b
    WHERE b.id = p_business_id;

    IF v_settings IS NULL THEN
        RETURN;
    END IF;

    v_step_interval := COALESCE((v_settings->>'slot_interval_minutes')::int, 30);
    IF v_step_interval <= 0 THEN v_step_interval := 30; END IF;

    v_slot_duration := COALESCE(NULLIF(p_duration_minutes, 0), v_step_interval);
    v_buffer_minutes := COALESCE((v_settings->>'buffer_minutes')::int, 0);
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

    v_day_start := (p_date::text || ' ' || v_open_str || ':00+00')::timestamptz;
    v_day_end := (p_date::text || ' ' || v_close_str || ':00+00')::timestamptz;
    IF v_has_break THEN
        v_break_start := (p_date::text || ' ' || v_break_start_str || ':00+00')::timestamptz;
        v_break_end := (p_date::text || ' ' || v_break_end_str || ':00+00')::timestamptz;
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
              AND v_curr < (bk.end_time + make_interval(mins => v_buffer_minutes))
              AND (v_candidate_end + make_interval(mins => v_buffer_minutes)) > bk.start_time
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
-- 6. SYNC ALL 7 CATEGORIES & 11 BUSINESS TEMPLATES (Valid Hex UUIDs + Universal ui_config)
-- =====================================================================
INSERT INTO public.business_categories (id, name, slug, description, icon, display_order, is_active)
VALUES
    ('c0000001-0000-0000-0000-000000000001', 'Healthcare & Clinics', 'healthcare-clinics', 'Dental practices, medical specialists, physical therapy, and clinical care.', 'medical_services_rounded', 1, true),
    ('c0000002-0000-0000-0000-000000000002', 'Wellness & Therapy', 'wellness-therapy', 'Mental health counseling, specialized post-op recovery retreats, and nutrition.', 'spa_rounded', 2, true),
    ('c0000003-0000-0000-0000-000000000003', 'Beauty & Personal Care', 'beauty-personal-care', 'Hair salons, barbershops, esthetics, medical spas, and nail care.', 'content_cut_rounded', 3, true),
    ('c0000004-0000-0000-0000-000000000004', 'Fitness & Coaching', 'fitness-coaching', '1-on-1 personal training, Pilates/yoga instruction, and specialized private coaching.', 'fitness_center_rounded', 4, true),
    ('c0000005-0000-0000-0000-000000000005', 'Professional Consulting', 'professional-consulting', 'Legal counsel, certified tax/accounting, financial advising, and architecture review.', 'gavel_rounded', 5, true),
    ('c0000006-0000-0000-0000-000000000006', 'Studios & Space Rentals', 'studios-space-rentals', 'Photography cycloramas, podcast/audio booths, and private production suites.', 'meeting_room_rounded', 6, true),
    ('c0000007-0000-0000-0000-000000000007', 'Automotive & Detailing', 'automotive-detailing', 'Car wash, ceramic coatings, interior steam sanitization, and mobile detailing fleets.', 'local_car_wash_rounded', 7, true)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    slug = EXCLUDED.slug,
    description = EXCLUDED.description,
    icon = EXCLUDED.icon,
    display_order = EXCLUDED.display_order,
    is_active = EXCLUDED.is_active;

-- Remove any legacy invalid non-hex IDs if present
DELETE FROM public.business_templates WHERE slug IN ('dental-clinic', 'medical-dermatology', 'recovery-suites') AND id::text LIKE 't0000001%';

INSERT INTO public.business_templates (
    id, category_id, name, slug, description, icon, booking_model,
    default_settings, ui_config, starter_services, starter_staff_roles, display_order, is_active
)
VALUES
(
    'b0000001-0000-0000-0000-000000000001',
    'c0000001-0000-0000-0000-000000000001',
    'Dental Care Clinic',
    'dental-clinic',
    'Perfect for general dentists, orthodontists, periodontists, and oral surgeons.',
    'medical_information_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":30,"buffer_minutes":10,"requires_approval":false,"advance_booking_days":30,"min_notice_hours":2,"working_hours":{"monday":{"open":"09:00","close":"18:00","is_open":true},"tuesday":{"open":"09:00","close":"18:00","is_open":true},"wednesday":{"open":"09:00","close":"18:00","is_open":true},"thursday":{"open":"09:00","close":"18:00","is_open":true},"friday":{"open":"09:00","close":"17:00","is_open":true},"saturday":{"open":"10:00","close":"15:00","is_open":true},"sunday":{"open":"00:00","close":"00:00","is_open":false}}}'::jsonb,
    '{"resource_type":"person","resource_label":"Dentist / Specialist","service_label":"Dental Treatment","client_label":"Patient","venue_label":"Clinic","booking_label":"Appointment","crm_flag_label":"Medical & Clinical Flags","crm_flag_presets":["Penicillin Allergy","Latex Sensitivity","Blood Thinners","High Dental Anxiety","Lidocaine Sensitivity","Pregnancy / Nursing"],"show_staff_selection":true,"intake_fields":[{"id":"dental_insurance","label":"Do you have dental insurance?","type":"boolean","required":false},{"id":"insurance_carrier","label":"Insurance Provider / Member ID","type":"text","placeholder":"e.g. Delta Dental / Cigna","required":false},{"id":"anesthesia_allergies","label":"Allergies to local anesthesia, latex, or antibiotics?","type":"text","placeholder":"None or specify","required":false},{"id":"chief_complaint","label":"Primary reason for visit / symptoms","type":"textarea","placeholder":"Checkup, tooth sensitivity, toothache...","required":true}]}'::jsonb,
    '[{"name":"Comprehensive Exam & Digital X-Ray","description":"Full mouth exam, digital radiography, and preventive gum scoring.","duration_minutes":45,"price":120.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":30.00},{"name":"Preventive Teeth Cleaning (Prophylaxis)","description":"Ultrasonic scaling, stain removal, and fluoride polish.","duration_minutes":45,"price":95.00,"payment_policy":"pay_at_venue"},{"name":"In-Office Teeth Whitening","description":"Professional 60-minute accelerated light-activated whitening treatment.","duration_minutes":60,"price":350.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":50.00},{"name":"Orthodontic & Invisalign Consultation","description":"3D intraoral digital scan and smile simulation.","duration_minutes":30,"price":50.00,"payment_policy":"full_upfront"}]'::jsonb,
    '["General Dentist","Lead Orthodontist","Dental Hygienist","Oral Surgeon"]'::jsonb,
    1,
    true
),
(
    'b0000001-0000-0000-0000-000000000002',
    'c0000001-0000-0000-0000-000000000001',
    'Aesthetic & Dermatology Clinic',
    'aesthetic-dermatology',
    'Medical aesthetics, laser dermatology, Botox/fillers, Morpheus8 RF, and clinical peels.',
    'health_and_safety_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":15,"buffer_minutes":15,"numbing_buffer_minutes":20,"requires_approval":true,"deposit_percent":30.0,"cancellation_window_hours":48,"advance_booking_days":60,"min_notice_hours":6,"working_hours":{"monday":{"open":"09:00","close":"18:00","is_open":true},"tuesday":{"open":"09:00","close":"18:00","is_open":true},"wednesday":{"open":"09:00","close":"18:00","is_open":true},"thursday":{"open":"09:00","close":"18:00","is_open":true},"friday":{"open":"09:00","close":"18:00","is_open":true},"saturday":{"open":"10:00","close":"16:00","is_open":true},"sunday":{"open":"00:00","close":"00:00","is_open":false}}}'::jsonb,
    '{"resource_type":"person_and_room_and_device","resource_label":"Medical Practitioner","service_label":"Aesthetic Treatment","client_label":"Patient","venue_label":"Clinic","booking_label":"Treatment","crm_flag_label":"Clinical Alerts & Contraindications","crm_flag_presets":["Accutane History","Lidocaine Sensitivity","Blood Thinners","HSV-1 Cold Sore Prophylaxis","Pregnancy / Nursing"],"show_staff_selection":true,"intake_fields":[{"id":"fitzpatrick_scale","label":"Fitzpatrick Skin Type","type":"select","required":true,"options":["Type I - Always burns, never tans","Type II - Usually burns, tans with difficulty","Type III - Sometimes mild burn, gradually tans","Type IV - Rarely burns, tans with ease","Type V - Very rarely burns, tans very easily","Type VI - Never burns, deeply pigmented"]},{"id":"accutane_history","label":"Used oral Isotretinoin (Accutane) within the past 6 months?","type":"boolean","required":true,"blocking_condition":true,"blocking_message":"Laser, RF microneedling, and chemical peels cannot be administered within 6 months of Accutane therapy due to scarring risks."},{"id":"blood_thinners_nsaids","label":"Currently taking blood thinners, Aspirin, Ibuprofen, or high-dose Fish Oil?","type":"boolean","required":true,"helper_text":"May increase injection-site bruising."},{"id":"pregnancy_lactation","label":"Currently pregnant, planning pregnancy, or breastfeeding?","type":"boolean","required":true,"blocking_condition":true,"blocking_message":"Cosmetic injectables and laser treatments are contraindicated during pregnancy and breastfeeding."},{"id":"hsv_cold_sores","label":"History of oral facial cold sores (HSV-1)?","type":"boolean","required":false,"helper_text":"If having lip filler or perioral laser, prophylactic antiviral medication is recommended."},{"id":"clinical_photo_consent","label":"I consent to pre- and post-treatment photographic documentation for my clinical record","type":"boolean","required":true}]}'::jsonb,
    '[{"name":"Botox / Dysport Wrinkle Relaxer","description":"Precision neuromodulator injections for forehead lines, crow''s feet, and frown lines.","duration_minutes":30,"price":320.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":96.00},{"name":"Juvederm / Restylane Dermal Filler","description":"Hyaluronic acid contouring for midface volume, cheekbones, and jawline definition.","duration_minutes":45,"price":650.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":195.00},{"name":"Morpheus8 RF Microneedling (Face & Neck)","description":"Fractional radiofrequency subdermal adipose remodeling for skin tightening.","duration_minutes":75,"price":950.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":285.00},{"name":"Deluxe Medical Hydrafacial with Booster","description":"Vortex-fusion deep pore cleansing, exfoliation, painless extraction, and antioxidant infusion.","duration_minutes":60,"price":275.00,"payment_policy":"pay_at_venue"}]'::jsonb,
    '["Board-Certified Dermatologist","Lead Aesthetic Nurse Injector","Senior Certified Laser Specialist"]'::jsonb,
    2,
    true
),
(
    'b0000001-0000-0000-0000-000000000003',
    'c0000002-0000-0000-0000-000000000002',
    'Post-Op Recovery & Wellness Suites',
    'recovery-suites',
    'Specialized multi-day post-operative clinical suites with nursing supervision and rehabilitation support.',
    'hotel_rounded',
    'date_range',
    '{"currency":"USD","checkin_time":"14:00","checkout_time":"11:00","min_days":2,"max_days":30,"requires_approval":true}'::jsonb,
    '{"resource_type":"facility","resource_label":"Care Suite / Room","service_label":"Recovery Tier","client_label":"Guest","venue_label":"Retreat","booking_label":"Reservation","crm_flag_label":"Care & Dietary Notes","crm_flag_presets":["Mobility Assistance","Post-Op Care Protocol","Dietary Allergy","Low-Sodium Meal Plan"],"show_staff_selection":false,"intake_fields":[{"id":"surgery_type","label":"Surgical procedure type & hospital","type":"text","placeholder":"e.g. Orthopedic knee replacement at UCSF","required":true},{"id":"surgery_date","label":"Surgery discharge date","type":"text","placeholder":"MM/DD/YYYY","required":true},{"id":"mobility_level","label":"Assistance needed (Wheelchair, Walker, Bedbound)","type":"text","placeholder":"Describe mobility needs","required":true},{"id":"dietary_restrictions","label":"Nutritional restrictions / allergies","type":"text","placeholder":"e.g. Low sodium, Diabetic, Gluten-free","required":false}]}'::jsonb,
    '[{"name":"Private Clinical Recovery Suite (Per Night)","description":"Private suite with 24/7 dedicated RN monitoring, physical therapy access, and chef-curated meals.","duration_minutes":1440,"price":450.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":100.00},{"name":"Executive Care Suite & Companion Bed (Per Night)","description":"Expanded double suite accommodating guest and accompanying family member.","duration_minutes":1440,"price":650.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":150.00}]'::jsonb,
    '["Lead Registered Nurse (RN)","Physical Therapist","Nutritional Coordinator"]'::jsonb,
    3,
    true
),
(
    'b0000001-0000-0000-0000-000000000004',
    'c0000002-0000-0000-0000-000000000002',
    'Mental Health & Therapy Practice',
    'mental-health-therapy',
    'Designed for licensed psychologists, counselors, psychotherapists, and family therapists.',
    'psychology_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":50,"buffer_minutes":10,"requires_approval":false,"advance_booking_days":30,"min_notice_hours":4,"working_hours":{"monday":{"open":"09:00","close":"19:00","is_open":true},"tuesday":{"open":"09:00","close":"19:00","is_open":true},"wednesday":{"open":"09:00","close":"19:00","is_open":true},"thursday":{"open":"09:00","close":"19:00","is_open":true},"friday":{"open":"09:00","close":"17:00","is_open":true},"saturday":{"open":"10:00","close":"14:00","is_open":true},"sunday":{"open":"00:00","close":"00:00","is_open":false}}}'::jsonb,
    '{"resource_type":"person","resource_label":"Therapist / Counselor","service_label":"Session Type","client_label":"Client","venue_label":"Practice","booking_label":"Session","crm_flag_label":"Session Preferences & Care Notes","crm_flag_presets":["Telehealth Preferred","Evening Slot Preference","Accessibility Needs","Couples Format"],"show_staff_selection":true,"intake_fields":[{"id":"preferred_format","label":"Session Format","type":"text","placeholder":"In-Person or Secure Video Call","required":true},{"id":"prior_therapy","label":"Have you worked with a counselor before?","type":"boolean","required":false},{"id":"primary_goals","label":"What are your primary goals for therapy?","type":"textarea","placeholder":"Anxiety management, life transition, relationship...","required":true}]}'::jsonb,
    '[{"name":"Individual Psychotherapy Session (50 min)","description":"Confidential one-on-one evidence-based therapy session.","duration_minutes":50,"price":160.00,"payment_policy":"full_upfront"},{"name":"Couples & Family Counseling (75 min)","description":"Systemic counseling focusing on communication and relationship dynamics.","duration_minutes":75,"price":230.00,"payment_policy":"full_upfront"},{"name":"Initial Consultation & Intake Assessment (60 min)","description":"Diagnostic evaluation and personalized treatment roadmap design.","duration_minutes":60,"price":190.00,"payment_policy":"full_upfront"}]'::jsonb,
    '["Licensed Clinical Psychologist (PsyD)","Licensed Marriage & Family Therapist (LMFT)","Clinical Social Worker (LCSW)"]'::jsonb,
    4,
    true
),
(
    'b0000001-0000-0000-0000-000000000005',
    'c0000003-0000-0000-0000-000000000003',
    'Hair & Beauty Salon',
    'hair-beauty-salon',
    'Lived-in balayage, precision cuts, Brazilian keratin smoothing, Russian volume lashes, and brow sculpt.',
    'content_cut_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":15,"buffer_minutes":10,"requires_approval":false,"deposit_percent":25.0,"cancellation_window_hours":48,"advance_booking_days":60,"min_notice_hours":4,"working_hours":{"monday":{"open":"00:00","close":"00:00","is_open":false},"tuesday":{"open":"09:00","close":"19:00","is_open":true},"wednesday":{"open":"09:00","close":"19:00","is_open":true},"thursday":{"open":"09:00","close":"20:00","is_open":true},"friday":{"open":"09:00","close":"20:00","is_open":true},"saturday":{"open":"09:00","close":"18:00","is_open":true},"sunday":{"open":"10:00","close":"17:00","is_open":true}}}'::jsonb,
    '{"resource_type":"stylist_chair_and_wash_basin","resource_label":"Master Stylist / Colorist","service_label":"Salon Service","client_label":"Guest","venue_label":"Salon","booking_label":"Appointment","crm_flag_label":"Color & Sensitivity Alerts","crm_flag_presets":["PPD Dye Patch Required","Sensitive Scalp","Keratin / Box Dye History","Lash Adhesive Sensitivity"],"show_staff_selection":true,"intake_fields":[{"id":"hair_chemical_history","label":"Chemical & Color History (Past 24 Months)","type":"multiselect","required":true,"options":["Virgin Hair (No color or chemicals ever)","Professional Salon Bleach / Highlights","At-Home Drugstore Box Dye / Black Color","Henna or Vegetable Dyes","Keratin Treatment / Brazilian Blowout","Chemical Perm or Relaxer"]},{"id":"current_hair_length","label":"Current Hair Length","type":"select","required":true,"options":["Pixie / Above Ears","Bob / Chin Length","Shoulder Length","Mid-Back Length","Waist Length or Longer (Requires extra time)"]},{"id":"ppd_allergy","label":"Have you ever experienced an allergic reaction or burning from hair dye (PPD)?","type":"boolean","required":true,"helper_text":"If yes, a 48-hour strand patch test is required prior to your chemical appointment."},{"id":"lash_contact_lenses","label":"Wearing contact lenses during lash appointments?","type":"boolean","required":false,"helper_text":"Please bring lens case or wear glasses to avoid eye irritation."}]}'::jsonb,
    '[{"name":"Lived-In Signature Balayage & Glaze","description":"Hand-painted multidimensional blonde with custom gloss tone and signature blowout.","duration_minutes":180,"price":320.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":75.00},{"name":"Master Stylist Precision Cut & Blowout","description":"Bespoke structural shear architecture, wash, and voluminous round-brush finish.","duration_minutes":60,"price":110.00,"payment_policy":"pay_at_venue"},{"name":"Brazilian Keratin Smoothing Complex","description":"Formaldehyde-free intensive amino smoothing eliminating 95% of frizz for 12 weeks.","duration_minutes":150,"price":350.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":100.00},{"name":"Full Set Russian Volume Lash Extensions","description":"Handmade lightweight 3D-6D volume fans delivering full, dark, fluffy lash drama.","duration_minutes":120,"price":220.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":50.00}]'::jsonb,
    '["Creative Director & Master Balayage Specialist","Senior Colorist & Keratin Expert","Certified Lash Master & Brow Sculptor"]'::jsonb,
    5,
    true
),
(
    'b0000001-0000-0000-0000-000000000006',
    'c0000003-0000-0000-0000-000000000003',
    'Day Spa & Massage Center',
    'day-spa-massage',
    'Therapeutic massage, basalt hot stones, infrared thermal suites, and couples romance duet rituals.',
    'spa_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":15,"buffer_minutes":15,"early_arrival_minutes":15,"requires_approval":false,"deposit_percent":25.0,"cancellation_window_hours":24,"advance_booking_days":90,"min_notice_hours":2,"working_hours":{"monday":{"open":"10:00","close":"20:00","is_open":true},"tuesday":{"open":"10:00","close":"20:00","is_open":true},"wednesday":{"open":"10:00","close":"20:00","is_open":true},"thursday":{"open":"10:00","close":"20:00","is_open":true},"friday":{"open":"10:00","close":"21:00","is_open":true},"saturday":{"open":"09:00","close":"20:00","is_open":true},"sunday":{"open":"10:00","close":"18:00","is_open":true}}}'::jsonb,
    '{"resource_type":"massage_therapist_and_treatment_room","resource_label":"Licensed Massage Therapist (LMT)","service_label":"Spa Ritual & Bodywork","client_label":"Guest","venue_label":"Spa","booking_label":"Session","crm_flag_label":"Allergies & Treatment Preferences","crm_flag_presets":["Nut / Carrier Oil Allergy","Essential Oil Sensitivity","Prenatal Protocol","Light Pressure Only","Hot Stone Sensitive"],"show_staff_selection":true,"intake_fields":[{"id":"desired_pressure","label":"Preferred Massage Pressure","type":"select","required":true,"options":["Light - Gentle flowing relaxation","Medium - Balanced stress relief and tension release","Firm - Deep muscle focus without sharp pain","Deep Tissue - Intense trigger point focus and myofascial release"]},{"id":"focus_and_avoid_areas","label":"Primary Focus Areas (Select all that apply)","type":"multiselect","required":true,"options":["Neck & Cervical Spine","Upper Shoulders & Trapezius","Lower Lumbar Back","Glutes & Sciatic Nerve","Legs & Hamstrings","Feet & Reflexology","Scalp & Temples","Avoid Glutes","Avoid Feet"]},{"id":"oil_scent_allergies","label":"Tree nut (almond carrier oil), iodine, or essential oil allergies?","type":"text","required":false,"placeholder":"None or specify allergies"},{"id":"pregnancy_status","label":"Are you currently pregnant?","type":"select","required":true,"options":["No","Yes - 1st Trimester (Under 12 weeks: contraindicated)","Yes - 2nd Trimester (13-27 weeks)","Yes - 3rd Trimester (28+ weeks)"]},{"id":"soundscape_ambience","label":"Treatment Room Soundscape Preference","type":"select","required":false,"options":["Gentle Ocean Waves & Rainfall","Tibetan Singing Bowls & Meditation","Soft Acoustic Piano & Cello","Complete Silence"]}]}'::jsonb,
    '[{"name":"Deep Tissue Neuromuscular Massage (60 min)","description":"Targeted myofascial release relieving chronic tension and muscle knots.","duration_minutes":60,"price":130.00,"payment_policy":"pay_at_venue"},{"name":"Basalt Heated Stone Full Body Therapy (75 min)","description":"Smooth volcanic river stones gliding deep heat into tired muscular tissues.","duration_minutes":75,"price":170.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":42.50},{"name":"Presidential Romance Duet Couples Massage (75 min)","description":"Side-by-side couples massage in our luxury fireplace suite.","duration_minutes":75,"price":320.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":160.00}]'::jsonb,
    '["Master Deep Tissue & Heated Stone Specialist","Sports Recovery & Myofascial Therapist","Holistic Aromatherapy & Prenatal Practitioner"]'::jsonb,
    6,
    true
),
(
    'b0000001-0000-0000-0000-000000000007',
    'c0000004-0000-0000-0000-000000000004',
    'Boutique Fitness Studio & Yoga',
    'fitness-pilates-yoga',
    'Reformer Pilates, 95° Infrared Vinyasa Yoga, 1-on-1 private movement analysis, and class credits.',
    'fitness_center_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":60,"buffer_minutes":10,"requires_approval":false,"deposit_percent":100.0,"cancellation_window_hours":12,"advance_booking_days":14,"min_notice_hours":1,"working_hours":{"monday":{"open":"06:00","close":"20:00","is_open":true},"tuesday":{"open":"06:00","close":"20:00","is_open":true},"wednesday":{"open":"06:00","close":"20:00","is_open":true},"thursday":{"open":"06:00","close":"20:00","is_open":true},"friday":{"open":"06:00","close":"19:00","is_open":true},"saturday":{"open":"07:00","close":"16:00","is_open":true},"sunday":{"open":"08:00","close":"14:00","is_open":true}}}'::jsonb,
    '{"resource_type":"instructor_and_studio_sanctuary","resource_label":"Certified Instructor","service_label":"Class / Private Session","client_label":"Member","venue_label":"Studio","booking_label":"Session","crm_flag_label":"Movement & Safety Flags","crm_flag_presets":["Knee / Meniscus Modification","Lower Back Modification","Shoulder / Wrist Prop Needed","Prenatal Modification","Grip Socks Checked"],"show_staff_selection":true,"intake_fields":[{"id":"fitness_experience_level","label":"Pilates / Yoga Experience Level","type":"select","required":true,"options":["First Timer (Never been on a Reformer before)","Beginner (1 - 5 classes completed)","Intermediate (Regular practitioner)","Advanced / Instructor"]},{"id":"injury_movement_limitations","label":"Current Injuries, Limitations or Surgeries (Select all that apply)","type":"multiselect","required":true,"options":["None - Healthy & Full Mobility","Lower Back Pain / Disc Herniation","Knee Pain / Meniscus / ACL","Neck / Cervical Spine","Shoulder / Rotator Cuff","Carpal Tunnel / Wrist Sensitivity","Diastasis Recti / Postpartum","Currently Pregnant"]},{"id":"grip_socks_acknowledgment","label":"Mandatory Grip Socks Policy Acknowledgment","type":"boolean","required":true,"helper_text":"Grip socks are strictly required for all Reformer classes for hygiene and traction."},{"id":"studio_liability_waiver","label":"Physical Activity Liability Release Waiver","type":"signature","required":true,"disclaimer":"I voluntarily participate in physical exercise at the studio and assume all risks of injury. I agree to inform the instructor of any pain or modifications needed."},{"id":"emergency_contact","label":"Emergency Contact (Name & Phone Number)","type":"text","required":true,"placeholder":"e.g. Alex Morgan - (555) 019-9988"}]}'::jsonb,
    '[{"name":"Signature Reformer Flow (All Levels)","description":"Full-body core integration, spinal articulation, and muscle endurance on Allegro 2 reformer.","duration_minutes":50,"price":36.00,"payment_policy":"full_upfront"},{"name":"95° Infrared Candlelight Vinyasa Yoga","description":"Therapeutic infrared heat promoting detoxifying sweat and deeper muscle flexibility.","duration_minutes":60,"price":28.00,"payment_policy":"full_upfront"},{"name":"1-on-1 Private Reformer & Movement Analysis","description":"Personalized kinetic biomechanics screen and tailored reformer workout.","duration_minutes":55,"price":115.00,"payment_policy":"full_upfront"}]'::jsonb,
    '["Lead Comprehensive Pilates Master Trainer","Senior Yoga Acharya & Sound Healer","Functional Movement & Mobility Coach"]'::jsonb,
    7,
    true
),
(
    'b0000001-0000-0000-0000-000000000008',
    'c0000005-0000-0000-0000-000000000005',
    'Legal & Financial Advisory',
    'legal-financial-advisory',
    'Built for attorneys, CPA tax advisors, financial planners, and corporate consultants.',
    'balance_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":60,"buffer_minutes":15,"requires_approval":true,"advance_booking_days":30,"min_notice_hours":24,"working_hours":{"monday":{"open":"09:00","close":"17:00","is_open":true},"tuesday":{"open":"09:00","close":"17:00","is_open":true},"wednesday":{"open":"09:00","close":"17:00","is_open":true},"thursday":{"open":"09:00","close":"17:00","is_open":true},"friday":{"open":"09:00","close":"16:00","is_open":true},"saturday":{"open":"00:00","close":"00:00","is_open":false},"sunday":{"open":"00:00","close":"00:00","is_open":false}}}'::jsonb,
    '{"resource_type":"person","resource_label":"Consultant / Attorney","service_label":"Advisory Engagement","client_label":"Client","venue_label":"Firm","booking_label":"Consultation","crm_flag_label":"Compliance & Matter Flags","crm_flag_presets":["Conflict Check Cleared","NDA On File","Retainer Active","Urgent Filing Deadline"],"show_staff_selection":true,"intake_fields":[{"id":"legal_matter","label":"Matter Type (Contract, Corporate, IP, Estate, Tax)","type":"text","placeholder":"e.g. Commercial Contract Review","required":true},{"id":"opposing_party","label":"Adverse / Opposing Party Name (for Conflict Check)","type":"text","placeholder":"Party or company name","required":true},{"id":"brief_summary","label":"Brief overview of question or matter","type":"textarea","placeholder":"Summarize key issues...","required":true}]}'::jsonb,
    '[{"name":"Initial Legal Strategy Consultation (60 min)","description":"Structured legal risk analysis, issue spotting, and engagement roadmap.","duration_minutes":60,"price":350.00,"payment_policy":"full_upfront"},{"name":"CPA Tax Planning & Entity Structure Review","description":"Tax mitigation optimization for business owners and high earners.","duration_minutes":60,"price":275.00,"payment_policy":"full_upfront"}]'::jsonb,
    '["Managing Partner / Attorney","Senior Tax CPA","Corporate Counsel"]'::jsonb,
    8,
    true
),
(
    'b0000001-0000-0000-0000-000000000009',
    'c0000006-0000-0000-0000-000000000006',
    'Photography & Podcast Studio',
    'photo-podcast-studio',
    'Designed for rentable production spaces, white cycloramas, and broadcast-ready podcast rooms.',
    'camera_indoor_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":60,"buffer_minutes":30,"requires_approval":false,"advance_booking_days":60,"min_notice_hours":4,"working_hours":{"monday":{"open":"08:00","close":"22:00","is_open":true},"tuesday":{"open":"08:00","close":"22:00","is_open":true},"wednesday":{"open":"08:00","close":"22:00","is_open":true},"thursday":{"open":"08:00","close":"22:00","is_open":true},"friday":{"open":"08:00","close":"23:00","is_open":true},"saturday":{"open":"08:00","close":"23:00","is_open":true},"sunday":{"open":"09:00","close":"21:00","is_open":true}}}'::jsonb,
    '{"resource_type":"facility","resource_label":"Studio Bay / Room","service_label":"Space Rental","client_label":"Producer / Client","venue_label":"Studio","booking_label":"Studio Booking","crm_flag_label":"Production & Gear Flags","crm_flag_presets":["200A Power Required","Cyclorama Repaint Add-On","Multi-Cam Podcast Rig","COI Insurance Verified"],"show_staff_selection":true,"intake_fields":[{"id":"crew_size","label":"Estimated Crew / Cast Size","type":"text","placeholder":"e.g. 5 people","required":true},{"id":"equipment_needs","label":"Special equipment requested (Strobes, Microphones, C-Stands)","type":"text","placeholder":"e.g. 4x Shure SM7B, Aputure 600d","required":false},{"id":"production_type","label":"Production Type (Fashion, Interview, Commercial)","type":"text","placeholder":"e.g. Video podcast recording","required":true}]}'::jsonb,
    '[{"name":"Soundproof 4-Mic Podcast Suite (Per Hour)","description":"Equipped with Shure SM7B mics, Rodecaster Pro II, Blackmagic 4K cameras, and studio headphones.","duration_minutes":60,"price":95.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":30.00},{"name":"White Cyclorama Photo & Video Bay (Per Hour)","description":"Corner infinity cove cyclorama with pre-rigged RGB ceiling grid and 200A power distribution.","duration_minutes":60,"price":140.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":50.00}]'::jsonb,
    '["Studio A (Cyclorama Cove)","Studio B (Podcast Suite)","Sound Stage C"]'::jsonb,
    9,
    true
),
(
    'b0000001-0000-0000-0000-000000000010',
    'c0000007-0000-0000-0000-000000000007',
    'Auto Detailing & Car Wash',
    'auto-detailing-car-wash',
    'Hand foam washes, interior steam extraction, 1-step machine polish, and multi-year ceramic paint coatings.',
    'local_car_wash_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":30,"buffer_minutes":10,"requires_approval":false,"deposit_percent":25.0,"cancellation_window_hours":24,"advance_booking_days":30,"min_notice_hours":2,"working_hours":{"monday":{"open":"08:00","close":"18:00","is_open":true},"tuesday":{"open":"08:00","close":"18:00","is_open":true},"wednesday":{"open":"08:00","close":"18:00","is_open":true},"thursday":{"open":"08:00","close":"18:00","is_open":true},"friday":{"open":"08:00","close":"18:00","is_open":true},"saturday":{"open":"08:00","close":"18:00","is_open":true},"sunday":{"open":"09:00","close":"16:00","is_open":true}}}'::jsonb,
    '{"resource_type":"bay_and_technician","resource_label":"Detailing Bay & Specialist","service_label":"Auto Detailing Package","client_label":"Driver / Owner","venue_label":"Shop","booking_label":"Detail Booking","crm_flag_label":"Vehicle & Paint Flags","crm_flag_presets":["Matte Paint / Vinyl Wrap","Ceramic Coated","PPF Protected","Heavy Pet Hair","Low Clearance Exotic"],"show_staff_selection":true,"intake_fields":[{"id":"vehicle_type","label":"Vehicle Size & Class","type":"select","required":true,"options":["Sedan / Hatchback","Mid-Size SUV / Crossover","Full-Size SUV / Pickup Truck","Minivan / Commercial Van"]},{"id":"vehicle_make_model_year","label":"Vehicle Year, Make & Model","type":"text","required":true,"placeholder":"e.g. 2024 Porsche Macan, Chalk White"},{"id":"license_plate","label":"License Plate # & State","type":"text","required":true,"placeholder":"e.g. 7XYZ123 (CA)"},{"id":"heavy_soiling_pet_hair","label":"Excessive pet hair, interior mold, or heavy caked mud?","type":"boolean","required":true,"helper_text":"Additional manual steam extraction surcharge ($30-$50) may apply at intake inspection."},{"id":"ceramic_matte_paint","label":"Vehicle has existing ceramic coating, matte paint, or protective vinyl wrap?","type":"boolean","required":false,"helper_text":"Ensures pH-neutral foam wash and contact-free drying towels."},{"id":"special_requests","label":"Interior focus areas or special requests","type":"textarea","required":false,"placeholder":"Cup holder stains, engine bay wipe, child car seat sanitized..."}]}'::jsonb,
    '[{"name":"Signature Hand Wash & Wheel Decon","description":"Touchless pre-foam, 2-bucket hand wash, iron wheel decontamination, and tire dressing.","duration_minutes":45,"price":55.00,"payment_policy":"pay_at_venue"},{"name":"Executive Interior Steam & Leather Care","description":"Deep dry steam extraction, vents sanitized, leather conditioned, and carpet shampoo.","duration_minutes":90,"price":165.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":40.00},{"name":"Complete Diamond Detail (In & Out)","description":"Full exterior clay bar decontamination, 1-month sealant, and intensive interior steam sanitize.","duration_minutes":150,"price":280.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":70.00},{"name":"3-Year Pro Ceramic Coating Package","description":"Full paint decontamination, multi-stage prep, and 9H SiO2 ceramic liquid glass application.","duration_minutes":240,"price":850.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":200.00}]'::jsonb,
    '["Bay 1: Master Certified Detailer & Paint Corrector","Bay 2: Senior Interior Steam Specialist","Bay 3: Ceramic Coating Technician"]'::jsonb,
    10,
    true
),
(
    'b0000001-0000-0000-0000-000000000011',
    'c0000007-0000-0000-0000-000000000007',
    'Express & Full-Service Car Wash',
    'express-car-wash',
    'High-throughput snow foam exterior washes, full inside-and-out vacuum packages, undercarriage mud flush, and hand wax bays.',
    'water_drop_rounded',
    'slot_based',
    '{"currency":"USD","slot_interval_minutes":15,"buffer_minutes":5,"requires_approval":false,"deposit_percent":0.0,"cancellation_window_hours":2,"advance_booking_days":14,"min_notice_hours":0,"working_hours":{"monday":{"open":"07:00","close":"20:00","is_open":true},"tuesday":{"open":"07:00","close":"20:00","is_open":true},"wednesday":{"open":"07:00","close":"20:00","is_open":true},"thursday":{"open":"07:00","close":"20:00","is_open":true},"friday":{"open":"07:00","close":"20:00","is_open":true},"saturday":{"open":"07:00","close":"20:00","is_open":true},"sunday":{"open":"08:00","close":"18:00","is_open":true}}}'::jsonb,
    '{"resource_type":"wash_bay","resource_label":"Wash Bay","service_label":"Car Wash Package","client_label":"Driver","venue_label":"Wash Station","booking_label":"Wash Slot","crm_flag_label":"Vehicle & Bay Clearance Flags","crm_flag_presets":["Matte Paint / Wrap","Oversize / Over 7ft","Aftermarket Roof Rack","Child Seat Steam Care"],"show_staff_selection":true,"intake_fields":[{"id":"vehicle_body_type","label":"Vehicle Size & Body Type","type":"select","required":true,"options":["Sedan / Coupe / Hatchback","Compact SUV / Crossover","Full-Size SUV / 3-Row / Pickup Truck","Passenger Van / Lifted 4x4"]},{"id":"vehicle_plate_and_model","label":"License Plate # & Vehicle Make / Color","type":"text","required":true,"placeholder":"e.g. ABC-1234 • Silver Toyota Hilux / White Civic"},{"id":"wash_addons","label":"Optional Express Add-Ons (Select any)","type":"multiselect","required":false,"options":["Undercarriage High-Pressure Mud & Salt Flush","Hydrophobic Rain-Repellent Glass Coat","Tire Gloss & Alloy Brake-Dust Brightener","Pet Hair & Trunk Brush Extraction","Antibacterial AC Vent Mist & Cabin Scent","Child Car Seat Steam Sanitize"]},{"id":"roof_rack_clearance_check","label":"Does vehicle exceed 7 ft height or carry unsecured roof-box / open pickup bed cargo?","type":"boolean","required":true,"blocking_condition":true,"blocking_message":"Vehicles over 7 ft clearance or carrying loose roof/bed cargo cannot enter standard wash bays safely. Please remove loose cargo or contact the wash bay crew for oversize hand-wash clearance.","helper_text":"Toggle ON only if over 7 ft height or carrying loose exterior items."},{"id":"matte_wrap_or_ppf","label":"Matte paint, vinyl wrap, PPF, or aftermarket antenna?","type":"boolean","required":false,"helper_text":"Crew will use pH-neutral snow foam and touch-safe microfiber drying."},{"id":"valuables_acknowledgment","label":"Pre-Wash Valuables & Exterior Inspection Check","type":"signature","required":true,"disclaimer":"I confirm personal valuables have been secured or removed from the cabin/console and power windows/sunroof are fully closed prior to wash bay entry."}]}'::jsonb,
    '[{"name":"Express Exterior Snow Foam & Dry","description":"High-pressure pre-rinse, thick pH-neutral snow foam bath, spot-free RO rinse, and microfiber air-dry.","duration_minutes":20,"price":18.00,"payment_policy":"pay_at_venue"},{"name":"Full-Service Inside & Out Car Wash","description":"Exterior snow foam hand wash, full cabin & trunk vacuum, dash/console wipe, door jambs, and streak-free glass.","duration_minutes":35,"price":32.00,"payment_policy":"pay_at_venue"},{"name":"SUV & Pickup Heavy Mud + Undercarriage Wash","description":"High-pressure chassis & wheel-well mud flush, bug/tar removal, rubber mat scrub, and deep interior vacuum.","duration_minutes":45,"price":45.00,"payment_policy":"pay_at_venue"},{"name":"Deluxe Carnauba Hand Wax & Tire Shine","description":"Full inside-and-out wash plus warm Brazilian carnauba hand wax for wet-look gloss and UV paint protection.","duration_minutes":50,"price":58.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":15.00},{"name":"VIP Wash + SiO2 Spray Ceramic Sealant","description":"Touchless foam wash, clay-mitt decon, 3-month hydrophobic SiO2 ceramic spray coat, and full interior wipe-down.","duration_minutes":60,"price":75.00,"payment_policy":"deposit","deposit_type":"fixed","deposit_amount":20.00}]'::jsonb,
    '["Wash Bay 1 (Express Snow Foam & Exterior)","Wash Bay 2 (Full-Service Inside & Out)","Wash Bay 3 (SUV / Pickup & Hand Wax Bay)"]'::jsonb,
    11,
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

-- =====================================================================
-- SECTION 20: PRODUCTION QA HARDENING (Synced from 20261202000001_production_qa_hardening.sql)
-- =====================================================================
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

        /*
        v_travel_fee := GREATEST(0.00, COALESCE(NEW.travel_fee, 0.00));
        */
        -- Gene - Dec, 3, 2026: zero out travel_fee on in_venue bookings and cap home_service fee to max_travel_fee
        IF COALESCE(NEW.fulfillment_type, 'in_venue') = 'home_service' THEN
            v_travel_fee := LEAST(
                GREATEST(0.00, COALESCE((v_business.service_area->>'max_travel_fee')::numeric, 350.00)),
                GREATEST(0.00, COALESCE(NEW.travel_fee, 0.00))
            );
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
-- Gene - Dec, 3, 2026: align payments schema columns, sync legacy/v2 aliases, and drop 4-arg submit_manual_payment overload
ALTER TABLE public.payments ALTER COLUMN client_id DROP NOT NULL;
ALTER TABLE public.payments
    ADD COLUMN IF NOT EXISTS stripe_checkout_session_id TEXT,
    ADD COLUMN IF NOT EXISTS platform_fee NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    ADD COLUMN IF NOT EXISTS payment_type TEXT NOT NULL DEFAULT 'full',
    ADD COLUMN IF NOT EXISTS payment_reference TEXT,
    ADD COLUMN IF NOT EXISTS payment_sender TEXT;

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

    /*
    v_pay_amount := GREATEST(0.01, LEAST(COALESCE(p_amount, v_booking.amount_due, v_booking.total_price), COALESCE(v_booking.total_price, 0.01)));
    */
    -- Gene - Dec, 3, 2026: honor service deposit policy when p_amount is omitted on first manual transfer
    IF p_amount IS NOT NULL THEN
        v_pay_amount := GREATEST(0.01, LEAST(p_amount, GREATEST(0.01, COALESCE(v_booking.total_price, 0.01))));
    ELSIF v_booking.service_id IS NOT NULL AND COALESCE(v_booking.amount_paid, 0) = 0 THEN
        SELECT CASE
            WHEN s.payment_policy IN ('deposit', 'deposit_required') AND s.deposit_type = 'percentage'
                THEN ROUND((GREATEST(0.01, COALESCE(v_booking.total_price, 0.01)) * (COALESCE(s.deposit_amount, 20) / 100.0))::numeric, 2)
            WHEN s.payment_policy IN ('deposit', 'deposit_required')
                THEN LEAST(GREATEST(0.01, COALESCE(v_booking.total_price, 0.01)), GREATEST(0.01, COALESCE(s.deposit_amount, COALESCE(v_booking.total_price, 0.01))))
            ELSE GREATEST(0.01, COALESCE(v_booking.amount_due, v_booking.total_price, 0.01))
        END
        INTO v_pay_amount
        FROM public.services s
        WHERE s.id = v_booking.service_id;

        v_pay_amount := GREATEST(0.01, COALESCE(v_pay_amount, v_booking.amount_due, v_booking.total_price, 0.01));
    ELSE
        v_pay_amount := GREATEST(0.01, LEAST(COALESCE(v_booking.amount_due, v_booking.total_price, 0.01), GREATEST(0.01, COALESCE(v_booking.total_price, 0.01))));
    END IF;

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


-- =====================================================================
-- MIGRATION: 20261224080508_supabase_security_hardening.sql
-- =====================================================================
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

-- Gene - Dec, 25, 2026: fail closed on disabled manual payment methods in submit_manual_payment and allow participant UPDATE on booking-evidence storage objects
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

-- Gene - Dec, 25, 2026: Milestone C client_favorites table with per-user RLS and indexes
CREATE TABLE IF NOT EXISTS public.client_favorites (
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, business_id)
);

CREATE INDEX IF NOT EXISTS idx_client_favorites_user_created
    ON public.client_favorites (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_client_favorites_business
    ON public.client_favorites (business_id);

ALTER TABLE public.client_favorites ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own saved favorites" ON public.client_favorites;
CREATE POLICY "Users can view their own saved favorites"
    ON public.client_favorites
    FOR SELECT
    TO authenticated
    USING ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can save their own favorites" ON public.client_favorites;
CREATE POLICY "Users can save their own favorites"
    ON public.client_favorites
    FOR INSERT
    TO authenticated
    WITH CHECK ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can remove their own favorites" ON public.client_favorites;
CREATE POLICY "Users can remove their own favorites"
    ON public.client_favorites
    FOR DELETE
    TO authenticated
    USING ((SELECT auth.uid()) = user_id);
