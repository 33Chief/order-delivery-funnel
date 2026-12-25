-- Builds and checks the whole project. From the repository root:
--   git clone --depth 1 https://github.com/olist/work-at-olist-data data/olist
--   createdb order_delivery
--   psql -d order_delivery -f run_all.sql
\set ON_ERROR_STOP on
\pset pager off
\i sql/01_schema.sql
\i sql/02_load_and_check.sql
\i sql/03_views.sql
\i sql/04_analysis.sql
\i tests/checks.sql
