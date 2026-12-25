-- 02_load_and_check.sql
-- Loads the Olist CSVs, then counts the problems in the raw data.
-- Run from the repository root, after downloading the data (see README).

SET search_path TO delivery;

\copy customers FROM 'data/olist/datasets/olist_customers_dataset.csv' WITH (FORMAT csv, HEADER, ENCODING 'UTF8')
\copy sellers FROM 'data/olist/datasets/olist_sellers_dataset.csv' WITH (FORMAT csv, HEADER, ENCODING 'UTF8')
\copy orders FROM 'data/olist/datasets/olist_orders_dataset.csv' WITH (FORMAT csv, HEADER, ENCODING 'UTF8')
\copy order_items FROM 'data/olist/datasets/olist_order_items_dataset.csv' WITH (FORMAT csv, HEADER, ENCODING 'UTF8')
\copy reviews FROM 'data/olist/datasets/olist_order_reviews_dataset.csv' WITH (FORMAT csv, HEADER, ENCODING 'UTF8')

ANALYZE;

\echo '--- DQ. Problems found in the raw data'
SELECT 'Orders loaded' AS check_name, COUNT(*) AS row_count FROM orders
UNION ALL
SELECT 'Orders outside the 20-month window', COUNT(*)
FROM orders, report_params
WHERE purchased_at::date NOT BETWEEN first_day AND last_day
UNION ALL
SELECT 'Shipped before payment was approved', COUNT(*) FROM orders WHERE shipped_at < approved_at
UNION ALL
SELECT 'Delivered before it was shipped', COUNT(*) FROM orders WHERE delivered_at < shipped_at
UNION ALL
SELECT 'Marked delivered with a missing date', COUNT(*)
FROM orders
WHERE order_status = 'delivered'
  AND (approved_at IS NULL OR shipped_at IS NULL OR delivered_at IS NULL)
UNION ALL
SELECT 'Canceled, but has a delivery date', COUNT(*)
FROM orders WHERE order_status = 'canceled' AND delivered_at IS NOT NULL
UNION ALL
SELECT 'Orders with no items', COUNT(*)
FROM orders o WHERE NOT EXISTS (SELECT 1 FROM order_items i WHERE i.order_id = o.order_id)
UNION ALL
SELECT 'Orders with more than one review', COUNT(*)
FROM (SELECT order_id FROM reviews GROUP BY order_id HAVING COUNT(*) > 1) x
ORDER BY row_count DESC, check_name;
