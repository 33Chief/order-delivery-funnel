-- 01_schema.sql
-- Creates every table. Safe to re-run: it rebuilds from zero.

DROP SCHEMA IF EXISTS delivery CASCADE;
CREATE SCHEMA delivery;
SET search_path TO delivery;

-- The dataset has only a handful of orders before January 2017 and after
-- August 2018, so the analysis covers the 20 full months between them.
CREATE TABLE report_params (first_day DATE NOT NULL, last_day DATE NOT NULL);
INSERT INTO report_params VALUES ('2017-01-01', '2018-08-31');

CREATE TABLE customers (
    customer_id        TEXT PRIMARY KEY,   -- one per order
    customer_unique_id TEXT NOT NULL,      -- one per person
    zip_prefix         TEXT,
    city               TEXT,
    state              TEXT NOT NULL
);

CREATE TABLE sellers (
    seller_id  TEXT PRIMARY KEY,
    zip_prefix TEXT,
    city       TEXT,
    state      TEXT NOT NULL
);

CREATE TABLE orders (
    order_id     TEXT PRIMARY KEY,
    customer_id  TEXT NOT NULL REFERENCES customers,
    order_status TEXT NOT NULL,
    purchased_at TIMESTAMP NOT NULL,
    approved_at  TIMESTAMP,
    shipped_at   TIMESTAMP,                -- handed to the carrier
    delivered_at TIMESTAMP,
    promised_at  TIMESTAMP NOT NULL        -- delivery date shown to the customer
);

CREATE TABLE order_items (
    order_id   TEXT NOT NULL REFERENCES orders,
    item_no    INT  NOT NULL,
    product_id TEXT NOT NULL,
    seller_id  TEXT NOT NULL REFERENCES sellers,
    ship_by    TIMESTAMP NOT NULL,         -- seller's deadline to ship
    price      NUMERIC(10,2) NOT NULL,
    freight    NUMERIC(10,2) NOT NULL,
    PRIMARY KEY (order_id, item_no)
);

-- An order can have more than one review, and a review id can repeat.
CREATE TABLE reviews (
    review_id   TEXT NOT NULL,
    order_id    TEXT NOT NULL REFERENCES orders,
    score       INT  NOT NULL CHECK (score BETWEEN 1 AND 5),
    title       TEXT,
    message     TEXT,
    created_at  TIMESTAMP,
    answered_at TIMESTAMP
);
CREATE INDEX ix_reviews_order ON reviews (order_id, answered_at);
