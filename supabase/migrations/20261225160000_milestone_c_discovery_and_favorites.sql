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
