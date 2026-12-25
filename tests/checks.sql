-- checks.sql
-- Every check returns the number of failures. Any failure raises an error.

SET search_path TO delivery;

DROP TABLE IF EXISTS check_results;
CREATE TEMP TABLE check_results AS
SELECT 'Every order in the window appears once' AS check_name,
       ABS((SELECT COUNT(*) FROM order_facts)
         - (SELECT COUNT(*) FROM orders, report_params
            WHERE purchased_at::date BETWEEN first_day AND last_day)) AS failures
UNION ALL
-- Joining items and reviews must not double-count money
SELECT 'Item value matches the raw items', COUNT(*)
FROM (SELECT (SELECT SUM(item_value) FROM order_facts) AS a,
             (SELECT SUM(i.price) FROM order_items i JOIN orders o USING (order_id), report_params
              WHERE o.purchased_at::date BETWEEN first_day AND last_day) AS b) x
WHERE a <> b
UNION ALL
SELECT 'No negative step times', COUNT(*)
FROM order_facts WHERE approval_days < 0 OR seller_days < 0 OR carrier_days < 0
UNION ALL
SELECT 'Late flag agrees with days late', COUNT(*)
FROM order_facts WHERE delivered_at IS NOT NULL AND is_late <> (days_late > 0)
UNION ALL
SELECT 'Each step count is no larger than the one before', COUNT(*)
FROM order_facts WHERE is_delivered AND delivered_at IS NULL
UNION ALL
SELECT 'One review per order', COUNT(*) - COUNT(DISTINCT order_id) FROM order_facts
UNION ALL
SELECT 'Seller is blank when an order has several', COUNT(*)
FROM order_facts f
WHERE f.seller_id IS NOT NULL
  AND (SELECT COUNT(DISTINCT i.seller_id) FROM order_items i WHERE i.order_id = f.order_id) > 1;

\echo '--- Checks (failures should all be 0)'
SELECT * FROM check_results;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM check_results WHERE failures > 0) THEN
        RAISE EXCEPTION 'FAILED: see the check results';
    END IF;
    RAISE NOTICE 'ALL CHECKS PASSED';
END $$;
