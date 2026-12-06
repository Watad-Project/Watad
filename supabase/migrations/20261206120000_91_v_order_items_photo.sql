-- =====================================================================
-- 91_v_order_items_photo.sql  ·  the product photo on an order's lines
--
-- Bug (found testing on 2026-12-05): the order details page shows a gray
-- placeholder for every product, even when the listing has photos. The
-- page reads v_order_items (migration 25), which has no photo column:
-- marketplace_item_photos (migration 82) only reached
-- v_marketplace_items and v_admin_marketplace_items.
--
--   1. v_order_items gets photo_path: the listing's first photo
--      (position 0), or null when it has none. Added at the end, as
--      create or replace view only adds columns there.
--   2. Still security_invoker, so the photos' own RLS decides: the caller
--      sees the photo while they can see the item (marketplace_items
--      policy). An item the seller later deleted shows no photo, and the
--      app keeps its placeholder.
--
-- Changes no rows and notifies nobody.
-- =====================================================================

create or replace view public.v_order_items
with (security_invoker = true) as
select oi.order_id,
       o.status as order_status,
       oi.item_id,
       oi.item_name,
       oi.quantity,
       oi.price_at_purchase,
       oi.subtotal,
       oi.created_at,
       (select ph.storage_path
          from public.marketplace_item_photos ph
         where ph.item_id = oi.item_id
         order by ph.position
         limit 1) as photo_path
  from public.order_items oi
  join public.orders o on o.id = oi.order_id;

comment on view public.v_order_items is
  'Order lines visible to the order''s buyer, seller and admins, with the listing''s first photo (photo_path, null if none).';

revoke all on table public.v_order_items from public, anon, authenticated;
grant select on table public.v_order_items to authenticated;
