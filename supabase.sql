CREATE TABLE IF NOT EXISTS public.scores (
    name text NOT NULL,
    name_key text GENERATED ALWAYS AS (lower(name)) STORED UNIQUE,
    score integer NOT NULL CHECK (score BETWEEN 0 AND 1000000000),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CHECK (char_length(btrim(name)) BETWEEN 1 AND 20)
);

ALTER TABLE public.scores ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Scores are publicly readable" ON public.scores;
CREATE POLICY "Scores are publicly readable"
    ON public.scores
    FOR SELECT
    TO anon, authenticated
    USING (true);

GRANT USAGE ON SCHEMA public TO anon, authenticated;
REVOKE ALL ON TABLE public.scores FROM anon, authenticated;
GRANT SELECT ON TABLE public.scores TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.submit_score(p_name text, p_score integer)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    clean_name text;
BEGIN
    clean_name := regexp_replace(btrim(coalesce(p_name, '')), '[[:cntrl:]]', '', 'g');

    IF clean_name = '' OR char_length(clean_name) > 20 THEN
        RAISE EXCEPTION 'Nimen pitää olla 1–20 merkkiä.';
    END IF;

    IF p_score IS NULL OR p_score < 0 OR p_score > 1000000000 THEN
        RAISE EXCEPTION 'Virheellinen pistemäärä.';
    END IF;

    INSERT INTO public.scores AS current_score (name, score)
    VALUES (clean_name, p_score)
    ON CONFLICT (name_key) DO UPDATE
    SET name = EXCLUDED.name,
        score = GREATEST(current_score.score, EXCLUDED.score),
        updated_at = CASE
            WHEN EXCLUDED.score > current_score.score THEN now()
            ELSE current_score.updated_at
        END;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_score(text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.submit_score(text, integer) TO anon, authenticated;
