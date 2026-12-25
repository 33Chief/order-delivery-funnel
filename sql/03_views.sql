-- 03_views.sql
-- One row per order, with every date, delay, and review in one place.
-- All the analysis uses this view, so "late" means the same thing everywhere.

SET search_path TO delivery;

CREATE MATERIALIZED VIEW order_facts AS
WITH items AS (
    SELECT i.order_id,
           SUM(i.price)                AS item_value,
           SUM(i.freight)              AS freight_value,
           COUNT(DISTINCT i.seller_id) AS seller_count,
           MAX(i.ship_by)              AS ship_by,
           MIN(i.seller_id)            AS seller_id,
           MIN(s.state)                AS seller_state
    FROM order_items i
    JOIN sellers s USING (seller_id)
    GROUP BY i.order_id
),
latest_review AS (
    SELECT DISTINCT ON (order_id) order_id, score
    FROM reviews
    ORDER BY order_id, answered_at DESC, review_id
)
SELECT o.order_id,
       c.customer_unique_id,
       c.state                                      AS customer_state,
       i.seller_state,
       -- The seller is only certain when one seller filled the order
       CASE WHEN i.seller_count = 1 THEN i.seller_id END AS seller_id,
       o.order_status,
       o.purchased_at, o.approved_at, o.shipped_at, o.delivered_at,
       o.promised_at::date                          AS promised_date,
       i.item_value,
       i.freight_value,
       r.score                                      AS review_score,
       (o.order_status = 'delivered' AND o.delivered_at IS NOT NULL) AS is_delivered,
       -- The promise is a date, so arriving any time that day is on time
       o.delivered_at::date - o.promised_at::date   AS days_late,
       o.delivered_at::date > o.promised_at::date   AS is_late,
       o.shipped_at > i.ship_by                     AS seller_missed_deadline,
       -- Step times in days. Impossible sequences are left empty.
       EXTRACT(EPOCH FROM o.approved_at - o.purchased_at) / 86400.0 AS approval_days,
       CASE WHEN o.shipped_at >= o.approved_at
            THEN EXTRACT(EPOCH FROM o.shipped_at - o.approved_at) / 86400.0 END   AS seller_days,
       CASE WHEN o.delivered_at >= o.shipped_at
            THEN EXTRACT(EPOCH FROM o.delivered_at - o.shipped_at) / 86400.0 END  AS carrier_days,
       EXTRACT(EPOCH FROM o.delivered_at - o.purchased_at) / 86400.0              AS total_days,
       o.promised_at::date - o.purchased_at::date   AS promised_days
FROM orders o
JOIN customers c USING (customer_id)
CROSS JOIN report_params p
LEFT JOIN items i         USING (order_id)
LEFT JOIN latest_review r USING (order_id)
WHERE o.purchased_at::date BETWEEN p.first_day AND p.last_day;

CREATE UNIQUE INDEX ux_order_facts ON order_facts (order_id);
CREATE INDEX ix_order_facts_customer ON order_facts (customer_unique_id, purchased_at);
ANALYZE order_facts;
