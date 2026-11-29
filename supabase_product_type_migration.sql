-- ==============================================================================
-- EcoWise product_type Filter Migration & match_products RPC Update
-- Run once in Supabase Dashboard -> SQL Editor
-- ==============================================================================

-- 1. Add product_type column + index on products (no embeddings need regenerating)
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS product_type TEXT;

CREATE INDEX IF NOT EXISTS idx_products_product_type
  ON public.products(product_type);

-- 2. One-time backfill for existing products using product names
UPDATE public.products
SET product_type = CASE
  WHEN name ~* '(toothbrush)' THEN 'Toothbrushes'
  WHEN name ~* '(floss|toothpaste|mouthwash)' THEN 'Oral & Dental Care'
  WHEN name ~* '(straw)' THEN 'Straws'
  WHEN name ~* '(mug|cup|tumbler)' THEN 'Cups & Mugs'
  WHEN name ~* '(bottle|flask)' THEN 'Bottles & Flasks'
  WHEN name ~* '(spoon|fork|knife|cutlery|chopstick|utensil)' THEN 'Cutlery & Spoons'
  WHEN name ~* '(plate|bowl|tableware|dinnerware)' THEN 'Plates & Bowls'
  WHEN name ~* '(container|lunchbox|lunch box|tiffin)' THEN 'Food Containers'
  WHEN name ~* '(basket|organizer|jar|bin|rack|storage)' THEN 'Storage & Organizers'
  WHEN name ~* '(tote|bag|pouch|sack)' THEN 'Reusable Bags'
  WHEN name ~* '(soap|shampoo|conditioner|lotion|wash|sanitizer|dispenser)' THEN 'Soaps & Skincare'
  WHEN name ~* '(razor|shav|comb|brush)' THEN 'Razors & Grooming'
  WHEN name ~* '(dish|scrub|sponge)' THEN 'Dishwashing'
  WHEN name ~* '(laundry|dryer ball|fabric)' THEN 'Laundry Care'
  WHEN name ~* '(cleaner|detergent|spray|disinfectant)' THEN 'Cleaners & Sprays'
  WHEN name ~* '(shirt|cotton|linen|apparel|towel|cloth)' THEN 'Apparel & Textiles'
  WHEN name ~* '(paper|napkin|wrap|box|packaging|mailer)' THEN 'Paper & Packaging'
  ELSE 'Other'
END
WHERE product_type IS NULL;

-- 3. Update match_products so alternatives filter strictly BEFORE top-N cutoff
--    - If filter_product_type is provided and <> 'Other': hard-match p.product_type
--    - Else if filter_category is provided: fallback to p.category
--    - Else (free-text /search): match across all products
DROP FUNCTION IF EXISTS public.match_products(vector, integer, uuid);
DROP FUNCTION IF EXISTS public.match_products(vector, integer, uuid, text, text);

CREATE OR REPLACE FUNCTION public.match_products(
  query_embedding vector,
  match_count integer,
  exclude_id uuid DEFAULT NULL,
  filter_product_type text DEFAULT NULL,
  filter_category text DEFAULT NULL
)
RETURNS TABLE (
  id uuid,
  name text,
  brand text,
  category text,
  product_type text,
  price double precision,
  image_url text,
  eco_score integer,
  similarity double precision
)
LANGUAGE sql
STABLE
AS $$
  SELECT
    p.id,
    p.name,
    p.brand,
    p.category,
    p.product_type,
    p.price::double precision,
    p.image_url,
    p.eco_score::int,
    1 - (p.embedding <=> query_embedding) AS similarity
  FROM public.products p
  WHERE p.embedding IS NOT NULL
    AND (exclude_id IS NULL OR p.id <> exclude_id)
    AND (
      CASE
        WHEN filter_product_type IS NOT NULL
             AND btrim(filter_product_type) <> ''
             AND filter_product_type <> 'Other'
          THEN p.product_type = filter_product_type
        WHEN filter_category IS NOT NULL
             AND btrim(filter_category) <> ''
          THEN p.category = filter_category
        ELSE TRUE
      END
    )
  ORDER BY p.embedding <=> query_embedding
  LIMIT match_count;
$$;
