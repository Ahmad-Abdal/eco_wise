-- ==============================================================================
-- EcoWise Form Validation & Uniqueness RPCs
-- Run once in Supabase Dashboard -> SQL Editor
-- ==============================================================================

-- 1. Normalize phone numbers into canonical digits so formats like
--    "03014512001", "+923014512001", "+92 0301 4512001", "00923014512001"
--    all resolve to the exact same comparable value ("923014512001").
CREATE OR REPLACE FUNCTION public.normalize_phone_digits(raw_phone TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  d TEXT;
BEGIN
  IF raw_phone IS NULL OR btrim(raw_phone) = '' THEN
    RETURN '';
  END IF;

  d := regexp_replace(raw_phone, '[^0-9]', '', 'g');
  IF d = '' THEN
    RETURN '';
  END IF;

  -- Strip international 00 prefix if entered
  IF d LIKE '00%' AND length(d) > 4 THEN
    d := substr(d, 3);
  END IF;

  -- Canonicalize Pakistan numbers (+92 03XXXXXXXXX, +92 3XXXXXXXXX, 03XXXXXXXXX)
  IF d ~ '^920[0-9]{9,}$' THEN
    d := '92' || substr(d, 4);
  ELSIF d ~ '^03[0-9]{9,}$' THEN
    d := '92' || substr(d, 2);
  END IF;

  RETURN d;
END;
$$;

-- 2. Check whether an email is already registered anywhere (auth.users, profiles, vendor_applications)
--    Used on User Sign Up before calling supabase.auth.signUp so existing users/vendors cannot duplicate.
CREATE OR REPLACE FUNCTION public.check_email_registered(p_email TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_email TEXT := lower(btrim(COALESCE(p_email, '')));
  v_role TEXT := NULL;
  v_exists BOOLEAN := FALSE;
BEGIN
  IF v_email = '' THEN
    RETURN jsonb_build_object('exists', FALSE, 'role', '');
  END IF;

  SELECT p.role
  INTO v_role
  FROM public.profiles p
  WHERE lower(btrim(COALESCE(p.email, ''))) = v_email
  LIMIT 1;

  IF v_role IS NOT NULL THEN
    v_exists := TRUE;
  END IF;

  IF NOT v_exists THEN
    SELECT COALESCE(u.raw_user_meta_data->>'role', 'user')
    INTO v_role
    FROM auth.users u
    WHERE lower(btrim(COALESCE(u.email, ''))) = v_email
    LIMIT 1;

    IF v_role IS NOT NULL THEN
      v_exists := TRUE;
    END IF;
  END IF;

  IF NOT v_exists THEN
    IF EXISTS (
      SELECT 1
      FROM public.vendor_applications va
      WHERE lower(btrim(COALESCE(va.email, ''))) = v_email
    ) THEN
      v_exists := TRUE;
      v_role := 'vendor';
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'exists', v_exists,
    'role', COALESCE(v_role, '')
  );
END;
$$;

-- 3. Check all three uniqueness fields before allowing Vendor Registration:
--      - Email address (vs auth.users, profiles, vendor_applications)
--      - Shop / Store name (vs stores, non-rejected vendor_applications)
--      - Mobile number (vs existing vendors' profiles, non-rejected vendor_applications, stores)
CREATE OR REPLACE FUNCTION public.check_vendor_uniqueness(
  p_email TEXT,
  p_shop_name TEXT,
  p_phone TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_email TEXT := lower(btrim(COALESCE(p_email, '')));
  v_shop TEXT := lower(btrim(COALESCE(p_shop_name, '')));
  v_phone TEXT := public.normalize_phone_digits(p_phone);
  v_email_taken BOOLEAN := FALSE;
  v_shop_taken BOOLEAN := FALSE;
  v_phone_taken BOOLEAN := FALSE;
BEGIN
  -- Check email across existing auth users, profiles, and vendor applications
  IF v_email <> '' THEN
    v_email_taken :=
      EXISTS (SELECT 1 FROM auth.users u WHERE lower(btrim(COALESCE(u.email, ''))) = v_email)
      OR EXISTS (SELECT 1 FROM public.profiles p WHERE lower(btrim(COALESCE(p.email, ''))) = v_email)
      OR EXISTS (SELECT 1 FROM public.vendor_applications va WHERE lower(btrim(COALESCE(va.email, ''))) = v_email);
  END IF;

  -- Check shop/store name across existing stores and active/approved/pending applications
  IF v_shop <> '' THEN
    v_shop_taken :=
      EXISTS (SELECT 1 FROM public.stores s WHERE lower(btrim(COALESCE(s.name, ''))) = v_shop)
      OR EXISTS (
        SELECT 1
        FROM public.vendor_applications va
        WHERE lower(btrim(COALESCE(va.store_name, ''))) = v_shop
          AND va.status IN ('pending', 'approved')
      );
  END IF;

  -- Check mobile number against existing vendors, applications, and stores
  IF v_phone <> '' THEN
    v_phone_taken :=
      EXISTS (
        SELECT 1
        FROM public.profiles p
        WHERE (p.role = 'vendor' OR p.vendor_status IN ('pending', 'approved'))
          AND public.normalize_phone_digits(p.contact_number) = v_phone
      )
      OR EXISTS (
        SELECT 1
        FROM public.vendor_applications va
        WHERE va.status IN ('pending', 'approved')
          AND public.normalize_phone_digits(va.contact_number) = v_phone
      )
      OR EXISTS (
        SELECT 1
        FROM public.stores s
        WHERE public.normalize_phone_digits(s.phone) = v_phone
      );
  END IF;

  RETURN jsonb_build_object(
    'email_taken', v_email_taken,
    'shop_taken', v_shop_taken,
    'phone_taken', v_phone_taken
  );
END;
$$;

-- 4. Check store name & phone uniqueness when Admin or Vendor adds/updates a store
CREATE OR REPLACE FUNCTION public.check_store_uniqueness(
  p_shop_name TEXT,
  p_phone TEXT DEFAULT NULL,
  p_exclude_store_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_shop TEXT := lower(btrim(COALESCE(p_shop_name, '')));
  v_phone TEXT := public.normalize_phone_digits(p_phone);
  v_shop_taken BOOLEAN := FALSE;
  v_phone_taken BOOLEAN := FALSE;
BEGIN
  IF v_shop <> '' THEN
    v_shop_taken := EXISTS (
      SELECT 1
      FROM public.stores s
      WHERE lower(btrim(COALESCE(s.name, ''))) = v_shop
        AND (p_exclude_store_id IS NULL OR s.id <> p_exclude_store_id)
    );
  END IF;

  IF v_phone <> '' THEN
    v_phone_taken := EXISTS (
      SELECT 1
      FROM public.stores s
      WHERE public.normalize_phone_digits(s.phone) = v_phone
        AND (p_exclude_store_id IS NULL OR s.id <> p_exclude_store_id)
    );
  END IF;

  RETURN jsonb_build_object(
    'shop_taken', v_shop_taken,
    'phone_taken', v_phone_taken
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.normalize_phone_digits(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_email_registered(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_vendor_uniqueness(TEXT, TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_store_uniqueness(TEXT, TEXT, UUID) TO anon, authenticated;
