-- =============================================================================
-- Migración: 20261228013619_marketplace_related_tiers.sql
-- Módulo: Marketplace — Reglas de alternativas por tipo/plan de vendedor y
--         soporte de ubicación de entrega opcional en productos relacionados
-- =============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.get_related_marketplace_items(
    p_item_id uuid,
    p_limit integer DEFAULT 8
)
RETURNS TABLE (
    id uuid,
    title text,
    description text,
    price numeric,
    is_free boolean,
    category text,
    facultad text,
    sede text,
    building_code text,
    location_detail text,
    contact_whatsapp text,
    contact_telegram text,
    contact_instagram text,
    contact_messenger text,
    social_links text[],
    image_urls text[],
    video_url text,
    is_sponsored boolean,
    sponsor_badge_text text,
    author_alias text,
    upvotes integer,
    reported_count integer,
    shares_count integer,
    moderation_status integer,
    status text,
    created_at timestamptz,
    updated_at timestamptz,
    expires_at timestamptz,
    is_legal_hold boolean,
    seller_public_id uuid,
    seller_business_name text,
    seller_plan_id text,
    seller_plan_name text,
    seller_badge_text text,
    seller_is_verified boolean,
    seller_is_on_campus boolean,
    seller_building_code text,
    is_mine boolean,
    is_upvoted_by_me boolean,
    is_bookmarked_by_me boolean,
    score numeric,
    is_hidden boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_category text;
    v_sede text;
    v_facultad text;
    v_building text;
    v_price numeric;
    v_is_free boolean;
    v_seller_id uuid;
    v_mod_status integer;
    v_deleted_at timestamptz;
    v_seller_plan public.marketplace_plans;
    v_seller_type text := 'student';
    v_source_plan_id text := 'free';
    v_limit integer;
    v_caller uuid;
BEGIN
    v_caller := (SELECT auth.uid());
    v_limit := LEAST(GREATEST(COALESCE(p_limit, 8), 1), 20);

    -- 1. Leer ítem de origen
    SELECT
        mi.category, mi.sede, mi.facultad, mi.building_code,
        mi.price, mi.is_free, mi.user_id, mi.moderation_status, mi.deleted_at
    INTO
        v_category, v_sede, v_facultad, v_building,
        v_price, v_is_free, v_seller_id, v_mod_status, v_deleted_at
    FROM public.marketplace_items mi
    WHERE mi.id = p_item_id;

    IF NOT FOUND OR v_deleted_at IS NOT NULL OR v_mod_status = 2 THEN
        RETURN;
    END IF;

    -- 2. Resolver plan efectivo y tipo de vendedor origen
    IF v_seller_id IS NOT NULL THEN
        v_seller_plan := public.get_effective_seller_plan(v_seller_id);
        v_source_plan_id := COALESCE(v_seller_plan.id, 'free');

        SELECT sp.seller_type
        INTO v_seller_type
        FROM public.seller_profiles sp
        WHERE sp.user_id = v_seller_id;

        -- Productos de locales: solo muestran más productos del mismo local (get_seller_catalog)
        IF COALESCE(v_seller_plan.hide_competitor_related, false) = true
           OR v_source_plan_id = 'business_local'
           OR COALESCE(v_seller_type, 'student') = 'local_business' THEN
            RETURN;
        END IF;
    END IF;

    -- 3. Búsqueda, filtrado por nivel de vendedor y ponderación de candidatos
    --    - Estudiante (free): prioriza por igual a emprendedores (pro_student) y locales (business_local)
    --      por encima de otros estudiantes (free).
    --    - Emprendedor (pro_student): muestra únicamente otros emprendedores (pro_student) y locales (business_local),
    --      con igual prioridad entre ambos.
    RETURN QUERY
    SELECT
        cand.id,
        cand.title,
        cand.description,
        cand.price,
        cand.is_free,
        cand.category,
        cand.facultad,
        cand.sede,
        cand.building_code,
        cand.location_detail,
        cand.contact_whatsapp,
        cand.contact_telegram,
        cand.contact_instagram,
        cand.contact_messenger,
        cand.social_links,
        cand.image_urls,
        cand.video_url,
        (cand.is_sponsored OR COALESCE(cand_plan.auto_sponsor_items, false)) AS is_sponsored,
        cand.sponsor_badge_text,
        cand.author_alias,
        cand.upvotes,
        cand.reported_count,
        cand.shares_count,
        cand.moderation_status,
        cand.status,
        cand.created_at,
        cand.updated_at,
        cand.expires_at,
        cand.is_legal_hold,
        cand_sp.public_id AS seller_public_id,
        cand_sp.business_name AS seller_business_name,
        COALESCE(cand_plan.id, 'free') AS seller_plan_id,
        COALESCE(cand_plan.name, 'Estudiante') AS seller_plan_name,
        CASE WHEN public.is_verified_seller(cand.user_id) THEN COALESCE(cand_plan.default_badge_text, cand.sponsor_badge_text) ELSE NULL END AS seller_badge_text,
        public.is_verified_seller(cand.user_id) AS seller_is_verified,
        COALESCE(cand_sp.is_currently_on_campus, false) AS seller_is_on_campus,
        cand_sp.current_building_code AS seller_building_code,
        (v_caller IS NOT NULL AND cand.user_id = v_caller) AS is_mine,
        (v_caller IS NOT NULL AND EXISTS (
            SELECT 1 FROM public.marketplace_upvotes mu
            WHERE mu.item_id = cand.id AND mu.user_id = v_caller
        )) AS is_upvoted_by_me,
        (v_caller IS NOT NULL AND EXISTS (
            SELECT 1 FROM public.marketplace_bookmarks mb
            WHERE mb.item_id = cand.id AND mb.user_id = v_caller
        )) AS is_bookmarked_by_me,
        (
            (CASE WHEN cand.category = v_category THEN 50.0 ELSE 0.0 END) +
            (CASE WHEN v_facultad IS NOT NULL AND v_facultad <> 'todas' AND cand.facultad = v_facultad THEN 25.0 ELSE 0.0 END) +
            (CASE WHEN v_sede IS NOT NULL AND trim(v_sede) <> '' AND v_sede <> 'todas' AND cand.sede = v_sede THEN 10.0 ELSE 0.0 END) +
            (CASE WHEN v_building IS NOT NULL AND trim(v_building) <> '' AND v_building <> 'todos' AND cand.building_code = v_building THEN 15.0 ELSE 0.0 END) +
            (CASE
                WHEN v_is_free AND cand.is_free THEN 10.0
                WHEN NOT v_is_free AND NOT cand.is_free AND v_price > 0
                     AND cand.price BETWEEN (v_price * 0.6) AND (v_price * 1.4) THEN 10.0
                ELSE 0.0
            END) +
            (CASE WHEN (cand.is_sponsored OR COALESCE(cand_plan.auto_sponsor_items, false)) THEN 20.0 ELSE 0.0 END) +
            LEAST(cand.upvotes, 10)::numeric
        )::numeric AS score,
        false AS is_hidden
    FROM public.marketplace_items cand
    LEFT JOIN public.seller_profiles cand_sp ON cand_sp.user_id = cand.user_id
    LEFT JOIN public.marketplace_plans cand_plan ON cand_plan.id = (
        CASE
            WHEN cand_sp.user_id IS NULL THEN 'free'
            WHEN cand_sp.plan_expires_at IS NOT NULL AND cand_sp.plan_expires_at <= now() THEN 'free'
            ELSE cand_sp.plan_id
        END
    )
    WHERE cand.id <> p_item_id
      AND (v_seller_id IS NULL OR cand.user_id <> v_seller_id)
      AND (
          v_sede IS NULL
          OR trim(v_sede) = ''
          OR v_sede = 'todas'
          OR cand.sede IS NULL
          OR trim(cand.sede) = ''
          OR cand.sede = 'todas'
          OR cand.sede = v_sede
      )
      AND cand.status = 'available'
      AND cand.moderation_status IN (0, 1)
      AND cand.deleted_at IS NULL
      AND (cand.expires_at IS NULL OR cand.expires_at > now())
      AND (
          cand.category = v_category
          OR (v_facultad IS NOT NULL AND v_facultad <> 'todas' AND cand.facultad = v_facultad)
      )
      AND (
          v_source_plan_id <> 'pro_student'
          OR COALESCE(cand_plan.id, 'free') IN ('pro_student', 'business_local')
      )
    ORDER BY
        CASE
            WHEN v_source_plan_id = 'free'
                 AND COALESCE(cand_plan.id, 'free') IN ('pro_student', 'business_local') THEN 0
            WHEN v_source_plan_id = 'free' THEN 1
            ELSE 0
        END ASC,
        score DESC,
        cand.created_at DESC,
        cand.id ASC
    LIMIT v_limit;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_related_marketplace_items(uuid, integer) TO anon, authenticated, service_role;

COMMIT;
