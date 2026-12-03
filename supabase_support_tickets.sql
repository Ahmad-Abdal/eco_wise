-- ==============================================================================
-- EcoWise 3-Way Support Tickets (User <-> Vendor <-> Super Admin)
-- + Store Review Likes & Replies Migration
-- ==============================================================================

-- 1. Support Tickets table
CREATE TABLE IF NOT EXISTS public.support_tickets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  user_name TEXT NOT NULL DEFAULT '',
  user_email TEXT NOT NULL DEFAULT '',
  store_id UUID REFERENCES public.stores(id) ON DELETE SET NULL,
  store_name TEXT,
  vendor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  vendor_name TEXT,
  subject TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'General Issue',
  description TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open'
    CHECK (status IN ('open', 'in_progress', 'in_review', 'not_done', 'done')),
  status_reason TEXT,
  updated_by_role TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at TIMESTAMPTZ
);

-- Additive columns when upgrading an existing support_tickets table
ALTER TABLE public.support_tickets
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS store_name TEXT,
  ADD COLUMN IF NOT EXISTS vendor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS vendor_name TEXT,
  ADD COLUMN IF NOT EXISTS status_reason TEXT,
  ADD COLUMN IF NOT EXISTS updated_by_role TEXT;

ALTER TABLE public.support_tickets DROP CONSTRAINT IF EXISTS support_tickets_status_check;
ALTER TABLE public.support_tickets
  ADD CONSTRAINT support_tickets_status_check
  CHECK (status IN ('open', 'in_progress', 'in_review', 'not_done', 'done'));

-- 2. Support Ticket Messages table (User <-> Vendor <-> Super Admin thread)
CREATE TABLE IF NOT EXISTS public.support_ticket_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id UUID NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  sender_role TEXT NOT NULL CHECK (sender_role IN ('user', 'vendor', 'admin')),
  sender_name TEXT NOT NULL DEFAULT '',
  message TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.support_ticket_messages DROP CONSTRAINT IF EXISTS support_ticket_messages_sender_role_check;
ALTER TABLE public.support_ticket_messages
  ADD CONSTRAINT support_ticket_messages_sender_role_check
  CHECK (sender_role IN ('user', 'vendor', 'admin'));

CREATE INDEX IF NOT EXISTS idx_support_tickets_user_id
  ON public.support_tickets(user_id);
CREATE INDEX IF NOT EXISTS idx_support_tickets_vendor_id
  ON public.support_tickets(vendor_id);
CREATE INDEX IF NOT EXISTS idx_support_tickets_store_id
  ON public.support_tickets(store_id);
CREATE INDEX IF NOT EXISTS idx_support_tickets_status_updated
  ON public.support_tickets(status, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_support_ticket_messages_ticket_created
  ON public.support_ticket_messages(ticket_id, created_at ASC);

-- 3. Touch ticket updated_at whenever a reply message is inserted
CREATE OR REPLACE FUNCTION public.touch_support_ticket_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  UPDATE public.support_tickets
  SET updated_at = NOW()
  WHERE id = NEW.ticket_id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_touch_support_ticket ON public.support_ticket_messages;
CREATE TRIGGER trg_touch_support_ticket
  AFTER INSERT ON public.support_ticket_messages
  FOR EACH ROW
  EXECUTE FUNCTION public.touch_support_ticket_updated_at();

-- 3b. Automatically send an instant apology & acknowledgment message to the
--     ticket chat whenever a user submits a ticket OR sends a ticket message.
CREATE OR REPLACE FUNCTION public.send_auto_support_ack()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_admin_id UUID;
  v_ticket_id UUID;
  v_fallback_id UUID;
  v_ack_text TEXT;
  v_created_at TIMESTAMPTZ;
BEGIN
  IF TG_TABLE_NAME = 'support_tickets' THEN
    v_ticket_id := NEW.id;
    v_fallback_id := NEW.user_id;
    v_created_at := GREATEST(NOW(), NEW.created_at + INTERVAL '1 millisecond');
    v_ack_text := 'Sorry for the inconvenience caused. We have received your ticket and will get back to you shortly.';
  ELSIF TG_TABLE_NAME = 'support_ticket_messages' THEN
    IF NEW.sender_role <> 'user' THEN
      RETURN NEW;
    END IF;
    v_ticket_id := NEW.ticket_id;
    v_fallback_id := NEW.sender_id;
    v_created_at := GREATEST(NOW(), NEW.created_at + INTERVAL '1 millisecond');
    v_ack_text := 'Sorry for the inconvenience caused. We have received your message and will get back to you shortly.';
  ELSE
    RETURN NEW;
  END IF;

  v_admin_id := (
    SELECT p.id
    FROM public.profiles p
    WHERE lower(p.email) = 'admin@ecowise.com'
       OR p.role = 'admin'
    ORDER BY (lower(p.email) = 'admin@ecowise.com') DESC
    LIMIT 1
  );

  INSERT INTO public.support_ticket_messages (
    ticket_id,
    sender_id,
    sender_role,
    sender_name,
    message,
    created_at
  ) VALUES (
    v_ticket_id,
    COALESCE(v_admin_id, v_fallback_id),
    'admin',
    'Super Admin · Auto-Reply',
    v_ack_text,
    v_created_at
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_auto_ack_new_ticket ON public.support_tickets;
CREATE TRIGGER trg_auto_ack_new_ticket
  AFTER INSERT ON public.support_tickets
  FOR EACH ROW
  EXECUTE FUNCTION public.send_auto_support_ack();

DROP TRIGGER IF EXISTS trg_auto_ack_user_message ON public.support_ticket_messages;
CREATE TRIGGER trg_auto_ack_user_message
  AFTER INSERT ON public.support_ticket_messages
  FOR EACH ROW
  WHEN (NEW.sender_role = 'user')
  EXECUTE FUNCTION public.send_auto_support_ack();

-- 4. Enable Row Level Security (RLS) for 3-Way Tickets
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_ticket_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Support tickets select" ON public.support_tickets;
DROP POLICY IF EXISTS "Support tickets insert" ON public.support_tickets;
DROP POLICY IF EXISTS "Support tickets update" ON public.support_tickets;

-- User sees own tickets; Vendor sees tickets for their store; Admin sees all tickets.
CREATE POLICY "Support tickets select"
ON public.support_tickets FOR SELECT
USING (
  auth.uid() = user_id
  OR auth.uid() = vendor_id
  OR EXISTS (SELECT 1 FROM public.stores s WHERE s.id = store_id AND s.vendor_id = auth.uid())
  OR (auth.jwt()->>'email') = 'admin@ecowise.com'
  OR EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
);

CREATE POLICY "Support tickets insert"
ON public.support_tickets FOR INSERT
WITH CHECK (auth.uid() = user_id);

-- Vendor can update status/reason on their store tickets.
-- Admin can update general tickets immediately OR store tickets once 24h pass unresolved.
CREATE POLICY "Support tickets update"
ON public.support_tickets FOR UPDATE
USING (
  auth.uid() = vendor_id
  OR EXISTS (SELECT 1 FROM public.stores s WHERE s.id = store_id AND s.vendor_id = auth.uid())
  OR (
    (
      (auth.jwt()->>'email') = 'admin@ecowise.com'
      OR EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
    )
    AND (
      store_id IS NULL
      OR vendor_id IS NULL
      OR (status <> 'done' AND created_at <= NOW() - INTERVAL '24 hours')
    )
  )
);

DROP POLICY IF EXISTS "Ticket messages select" ON public.support_ticket_messages;
DROP POLICY IF EXISTS "Ticket messages insert" ON public.support_ticket_messages;

CREATE POLICY "Ticket messages select"
ON public.support_ticket_messages FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM public.support_tickets t
    WHERE t.id = ticket_id
      AND (
        t.user_id = auth.uid()
        OR t.vendor_id = auth.uid()
        OR EXISTS (SELECT 1 FROM public.stores s WHERE s.id = t.store_id AND s.vendor_id = auth.uid())
        OR (auth.jwt()->>'email') = 'admin@ecowise.com'
        OR EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
      )
  )
);

-- Users & Vendors can chat while ticket is NOT 'done'.
-- Admin can reply to general tickets anytime, OR to unresolved store tickets after 24 hours.
CREATE POLICY "Ticket messages insert"
ON public.support_ticket_messages FOR INSERT
WITH CHECK (
  auth.uid() = sender_id
  AND (
    (
      sender_role = 'admin'
      AND (
        (auth.jwt()->>'email') = 'admin@ecowise.com'
        OR EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
      )
      AND EXISTS (
        SELECT 1 FROM public.support_tickets t
        WHERE t.id = ticket_id
          AND (
            t.store_id IS NULL
            OR t.vendor_id IS NULL
            OR (t.status <> 'done' AND t.created_at <= NOW() - INTERVAL '24 hours')
          )
      )
    )
    OR (
      sender_role = 'vendor'
      AND EXISTS (
        SELECT 1 FROM public.support_tickets t
        WHERE t.id = ticket_id
          AND t.status <> 'done'
          AND (
            t.vendor_id = auth.uid()
            OR EXISTS (SELECT 1 FROM public.stores s WHERE s.id = t.store_id AND s.vendor_id = auth.uid())
          )
      )
    )
    OR (
      sender_role = 'user'
      AND EXISTS (
        SELECT 1 FROM public.support_tickets t
        WHERE t.id = ticket_id
          AND t.user_id = auth.uid()
          AND t.status <> 'done'
      )
    )
  )
);

-- ==============================================================================
-- 5. Store Review Likes & Replies Tables (Vendor + Admin feedback on store reviews)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.store_review_likes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  review_id UUID NOT NULL REFERENCES public.store_ratings(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (review_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.store_review_replies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  review_id UUID NOT NULL REFERENCES public.store_ratings(id) ON DELETE CASCADE,
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  sender_role TEXT NOT NULL CHECK (sender_role IN ('vendor', 'admin')),
  sender_name TEXT NOT NULL DEFAULT '',
  reply_text TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_store_review_likes_review
  ON public.store_review_likes(review_id);
CREATE INDEX IF NOT EXISTS idx_store_review_replies_review
  ON public.store_review_replies(review_id, created_at ASC);
CREATE INDEX IF NOT EXISTS idx_store_review_replies_store
  ON public.store_review_replies(store_id);

ALTER TABLE public.store_review_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.store_review_replies ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Review likes select" ON public.store_review_likes;
DROP POLICY IF EXISTS "Review likes manage" ON public.store_review_likes;

CREATE POLICY "Review likes select"
ON public.store_review_likes FOR SELECT
USING (true);

CREATE POLICY "Review likes manage"
ON public.store_review_likes FOR ALL
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Review replies select" ON public.store_review_replies;
DROP POLICY IF EXISTS "Review replies insert" ON public.store_review_replies;

CREATE POLICY "Review replies select"
ON public.store_review_replies FOR SELECT
USING (true);

CREATE POLICY "Review replies insert"
ON public.store_review_replies FOR INSERT
WITH CHECK (
  auth.uid() = sender_id
  AND (
    (
      sender_role = 'admin'
      AND (
        (auth.jwt()->>'email') = 'admin@ecowise.com'
        OR EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'admin')
      )
    )
    OR (
      sender_role = 'vendor'
      AND EXISTS (
        SELECT 1 FROM public.stores s
        WHERE s.id = store_id AND s.vendor_id = auth.uid()
      )
    )
  )
);

-- 6. Enable Supabase Realtime replication for live tickets & review updates
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'support_tickets'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.support_tickets;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'support_ticket_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.support_ticket_messages;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'store_review_likes'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.store_review_likes;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'store_review_replies'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.store_review_replies;
  END IF;
END $$;
