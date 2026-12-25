-- 04_analysis.sql
-- Each query answers one business question. Money is in Brazilian reais (R$).

SET search_path TO delivery;

\echo '--- Q1. Where do orders drop out between purchase and a happy customer?'
WITH steps AS (
    SELECT v.step_no, v.step_name, COUNT(*) FILTER (WHERE v.reached) AS orders
    FROM order_facts f
    CROSS JOIN LATERAL (VALUES
        (1, 'Purchased',             TRUE),
        (2, 'Payment approved',      f.approved_at IS NOT NULL),
        (3, 'Shipped',               f.shipped_at IS NOT NULL OR f.is_delivered),
        (4, 'Delivered',             f.is_delivered),
        (5, 'Delivered on time',     f.is_delivered AND NOT f.is_late),
        (6, 'On time, 4 or 5 stars', f.is_delivered AND NOT f.is_late AND f.review_score >= 4)
    ) AS v (step_no, step_name, reached)
    GROUP BY v.step_no, v.step_name
)
SELECT step_name,
       orders,
       ROUND(100.0 * orders / FIRST_VALUE(orders) OVER (ORDER BY step_no), 1) AS pct_of_purchases,
       LAG(orders) OVER (ORDER BY step_no) - orders                           AS lost_at_step
FROM steps
ORDER BY step_no;

\echo '--- Q2. Which step takes the longest, and which one is different when orders are late?'
SELECT CASE WHEN is_late THEN 'Late' ELSE 'On time' END                        AS result,
       COUNT(*)                                                               AS orders,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY approval_days))::numeric, 1) AS approval_days,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY seller_days))::numeric, 1)   AS seller_days,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY carrier_days))::numeric, 1)  AS carrier_days,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY total_days))::numeric, 1)    AS total_days,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY promised_days))::numeric, 1) AS promised_days
FROM order_facts
WHERE is_delivered
GROUP BY is_late
ORDER BY is_late;

\echo '--- Q3. What does a late delivery do to the review?'
SELECT CASE WHEN days_late <= 0 THEN '1. On time'
            WHEN days_late <= 3 THEN '2. 1-3 days late'
            WHEN days_late <= 7 THEN '3. 4-7 days late'
            ELSE                     '4. Over 7 days late' END                AS delivery,
       COUNT(*)                                                               AS reviewed_orders,
       ROUND(AVG(review_score), 2)                                            AS avg_score,
       ROUND(100.0 * AVG((review_score = 1)::int), 1)                         AS one_star_pct,
       ROUND(100.0 * AVG((review_score >= 4)::int), 1)                        AS four_or_five_pct
FROM order_facts
WHERE is_delivered AND review_score IS NOT NULL
GROUP BY 1
ORDER BY 1;

\echo '--- Q4. Who causes late deliveries: the seller or the carrier?'
SELECT CASE WHEN seller_missed_deadline THEN 'Seller shipped after the deadline'
            ELSE 'Seller shipped on time' END                                 AS handoff,
       COUNT(*)                                                               AS delivered,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)                     AS pct_of_delivered,
       COUNT(*) FILTER (WHERE is_late)                                        AS late,
       ROUND(100.0 * AVG(is_late::int), 1)                                    AS late_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE is_late)
             / SUM(COUNT(*) FILTER (WHERE is_late)) OVER (), 1)               AS pct_of_all_late
FROM order_facts
WHERE is_delivered AND seller_missed_deadline IS NOT NULL
GROUP BY seller_missed_deadline
ORDER BY late_pct DESC;

\echo '--- Q5. How many late deliveries would on-time shipping prevent?'
-- Compares each late-shipped order with orders shipped on time to the same
-- state in the same month. The gap is the estimated number of extra lates.
WITH base AS (
    SELECT customer_state, DATE_TRUNC('month', purchased_at) AS month, AVG(is_late::int) AS expected_rate
    FROM order_facts
    WHERE is_delivered AND seller_missed_deadline = FALSE
    GROUP BY 1, 2
)
SELECT COUNT(*)                                                               AS late_shipped_orders,
       SUM(f.is_late::int)                                                    AS arrived_late,
       ROUND(SUM(b.expected_rate))                                            AS expected_late,
       ROUND(SUM(f.is_late::int) - SUM(b.expected_rate))                      AS preventable,
       ROUND(100.0 * (SUM(f.is_late::int) - SUM(b.expected_rate))
             / (SELECT COUNT(*) FROM order_facts WHERE is_delivered AND is_late), 1) AS pct_of_all_late
FROM order_facts f
JOIN base b ON b.customer_state = f.customer_state
           AND b.month = DATE_TRUNC('month', f.purchased_at)
WHERE f.is_delivered AND f.seller_missed_deadline;

\echo '--- Q6. Are late shipments spread out or concentrated in a few sellers?'
WITH seller_totals AS (
    SELECT seller_id,
           COUNT(*)                                          AS shipped,
           COUNT(*) FILTER (WHERE seller_missed_deadline)    AS shipped_late
    FROM order_facts
    WHERE seller_id IS NOT NULL AND shipped_at IS NOT NULL
    GROUP BY seller_id
),
ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (ORDER BY shipped_late DESC, seller_id) AS seller_rank,
           SUM(shipped_late) OVER (ORDER BY shipped_late DESC, seller_id) AS running_late,
           SUM(shipped_late) OVER ()                         AS total_late,
           SUM(shipped) OVER (ORDER BY shipped_late DESC, seller_id) AS running_shipped,
           SUM(shipped) OVER ()                              AS total_shipped,
           COUNT(*) OVER ()                                  AS seller_count
    FROM seller_totals
)
SELECT seller_rank                                           AS top_sellers,
       ROUND(100.0 * seller_rank / seller_count, 1)          AS pct_of_sellers,
       ROUND(100.0 * running_shipped / total_shipped, 1)     AS pct_of_orders,
       ROUND(100.0 * running_late / total_late, 1)           AS pct_of_late_shipments
FROM ranked
WHERE seller_rank IN (10, 25, 50, 100, 250)
ORDER BY seller_rank;

\echo '--- Q6b. Which larger sellers ship late most often? (100+ orders)'
SELECT LEFT(seller_id, 8)                                                     AS seller,
       COUNT(*)                                                               AS shipped,
       ROUND(100.0 * AVG(seller_missed_deadline::int), 1)                     AS shipped_late_pct,
       ROUND(100.0 * AVG(is_late::int), 1)                                    AS arrived_late_pct,
       ROUND(AVG(review_score), 2)                                            AS avg_score,
       RANK() OVER (ORDER BY AVG(seller_missed_deadline::int) DESC)           AS worst_rank
FROM order_facts
WHERE seller_id IS NOT NULL AND shipped_at IS NOT NULL
GROUP BY seller_id
HAVING COUNT(*) >= 100
ORDER BY worst_rank
LIMIT 10;

\echo '--- Q7. Which states get the most late deliveries? (500+ orders)'
SELECT customer_state,
       COUNT(*)                                                               AS delivered,
       ROUND(100.0 * AVG(is_late::int), 1)                                    AS late_pct,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY total_days))::numeric, 1) AS median_days,
       ROUND(AVG(promised_days), 1)                                           AS avg_promised_days,
       COUNT(*) FILTER (WHERE is_late)                                        AS late_orders,
       ROUND(100.0 * COUNT(*) FILTER (WHERE is_late)
             / SUM(COUNT(*) FILTER (WHERE is_late)) OVER (), 1)               AS pct_of_listed_late
FROM order_facts
WHERE is_delivered
GROUP BY customer_state
HAVING COUNT(*) >= 500
ORDER BY late_pct DESC;

\echo '--- Q8. When did late deliveries spike?'
WITH monthly AS (
    SELECT DATE_TRUNC('month', purchased_at)::date AS month,
           COUNT(*)                                AS delivered,
           100.0 * AVG(is_late::int)               AS late_pct,
           100.0 * AVG(seller_missed_deadline::int) AS seller_late_pct,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY carrier_days) AS carrier_days,
           AVG(promised_days)                      AS promised_days
    FROM order_facts
    WHERE is_delivered
    GROUP BY 1
)
SELECT month,
       delivered,
       ROUND(100.0 * (delivered::numeric / LAG(delivered) OVER w - 1), 1)     AS volume_change_pct,
       ROUND(late_pct, 1)                                                     AS late_pct,
       ROUND(late_pct - LAG(late_pct) OVER w, 1)                              AS change_in_points,
       ROUND(seller_late_pct, 1)                                              AS seller_late_pct,
       ROUND(carrier_days::numeric, 1)                                        AS median_carrier_days,
       ROUND(promised_days, 1)                                                AS avg_promised_days
FROM monthly
WINDOW w AS (ORDER BY month)
ORDER BY month;

\echo '--- Q9. Are delivery promises too cautious?'
-- For the last six months, tests shorter promises against what really happened.
SELECT cut.days_shorter,
       COUNT(*)                                                               AS delivered,
       ROUND(AVG(f.promised_days - cut.days_shorter), 1)                      AS avg_promised_days,
       ROUND(100.0 * AVG((f.days_late + cut.days_shorter > 0)::int), 1)       AS late_pct
FROM order_facts f
CROSS JOIN (VALUES (0), (3), (5), (7), (10)) AS cut (days_shorter)
WHERE f.is_delivered AND f.purchased_at >= '2018-03-01'
GROUP BY cut.days_shorter
ORDER BY cut.days_shorter;

\echo '--- Q10. Do customers come back less after a late first order?'
-- Uses first orders delivered at least 180 days before the data ends, so
-- everyone has the same 180 days to return. The z-score says whether the gap
-- is bigger than chance (beyond 2 or -2).
WITH first_orders AS (
    SELECT DISTINCT ON (customer_unique_id) customer_unique_id, order_id, purchased_at, delivered_at, is_late, is_delivered
    FROM order_facts
    ORDER BY customer_unique_id, purchased_at, order_id
),
outcomes AS (
    SELECT f.is_late,
           EXISTS (
               SELECT 1 FROM order_facts n
               WHERE n.customer_unique_id = f.customer_unique_id
                 AND n.purchased_at > f.delivered_at
                 AND n.purchased_at <= f.delivered_at + INTERVAL '180 days'
           ) AS came_back
    FROM first_orders f
    CROSS JOIN report_params p
    WHERE f.is_delivered AND f.delivered_at < p.last_day - 180
),
rates AS (
    SELECT COUNT(*) FILTER (WHERE NOT is_late)             AS n1,
           AVG(came_back::int) FILTER (WHERE NOT is_late)  AS p1,
           COUNT(*) FILTER (WHERE is_late)                 AS n2,
           AVG(came_back::int) FILTER (WHERE is_late)      AS p2,
           AVG(came_back::int)                             AS p
    FROM outcomes
)
SELECT n1                                                  AS on_time_customers,
       ROUND(100 * p1, 2)                                  AS on_time_return_pct,
       n2                                                  AS late_customers,
       ROUND(100 * p2, 2)                                  AS late_return_pct,
       ROUND((p2 - p1) / SQRT(p * (1 - p) * (1.0 / n1 + 1.0 / n2)), 2) AS z_score
FROM rates;
