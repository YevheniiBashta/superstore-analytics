USE superstore_db;

-- Run this script immediately after 02_normalize_and_load.sql (before secondary indexes exist)
-- to reproduce both the baseline and post-index EXPLAIN ANALYZE plans.
ANALYZE TABLE customers, locations, products, orders, order_items;

-- ============================================================================
-- BEFORE SECONDARY INDEXES (only PK, UNIQUE, and InnoDB auto-FK indexes exist)
-- ============================================================================

-- Query 1: Date-range sales filter (Q4 2017 revenue and profit by date and customer)
-- Baseline: Table scan on orders (5,009 rows) + Sort (order_date, customer_id) + non-covering lookup on order_items.
-- Recorded before: cost=2717, actual time=3.05..7.46 ms.
EXPLAIN ANALYZE
SELECT
    o.order_date,
    o.customer_id,
    COUNT(DISTINCT o.order_id) AS order_count,
    ROUND(SUM(oi.sales), 2) AS total_sales,
    ROUND(SUM(oi.profit), 2) AS total_profit
FROM orders AS o
INNER JOIN order_items AS oi
    ON o.order_id = oi.order_id
WHERE o.order_date BETWEEN '2017-10-01' AND '2017-12-31'
GROUP BY o.order_date, o.customer_id;

-- Query 2: Customer segment order history (Corporate orders from 2017 onward)
-- Baseline: Table scan on customers (793 rows) + non-covering FK lookups on orders and order_items + temp table + Sort.
-- Recorded before: actual time=9.10..9.14 ms.
EXPLAIN ANALYZE
SELECT
    c.customer_id,
    c.customer_name,
    o.order_id,
    o.order_date,
    o.ship_mode,
    ROUND(SUM(oi.sales), 2) AS order_sales
FROM customers AS c
INNER JOIN orders AS o
    ON c.customer_id = o.customer_id
INNER JOIN order_items AS oi
    ON o.order_id = oi.order_id
WHERE c.segment = 'Corporate'
  AND o.order_date >= '2017-01-01'
GROUP BY c.customer_id, c.customer_name, o.order_id, o.order_date, o.ship_mode
ORDER BY o.order_date DESC;

-- Query 3: Regional profitability aggregation (West region by state)
-- Baseline: Full index scan on locations.uq_locations_natural (632 rows, because country leads the key) + Sort (state)
-- + non-covering FK lookup on order_items (3,203 rows).
-- Recorded before: cost=2765, actual time=1.15..13.70 ms.
EXPLAIN ANALYZE
SELECT
    l.region,
    l.state,
    COUNT(DISTINCT o.order_id) AS order_count,
    ROUND(SUM(oi.sales), 2) AS total_sales,
    ROUND(SUM(oi.profit), 2) AS total_profit
FROM locations AS l
INNER JOIN orders AS o
    ON l.location_id = o.location_id
INNER JOIN order_items AS oi
    ON o.order_id = oi.order_id
WHERE l.region = 'West'
GROUP BY l.region, l.state;

-- ============================================================================
-- TARGETED SECONDARY INDEXES
-- ============================================================================

-- Supports date-range filtering and eliminates GROUP BY sort on (order_date, customer_id);
-- InnoDB appends primary key order_id automatically, making this a covering index for Query 1.
CREATE INDEX idx_orders_date_customer
    ON orders (order_date, customer_id);

-- Extends the customer_id join key with order_date and ship_mode so Query 2 avoids table lookups on orders.
CREATE INDEX idx_orders_customer_date
    ON orders (customer_id, order_date, ship_mode);

-- Replaces full table scan on customers when filtering by segment and projecting customer_name.
CREATE INDEX idx_customers_segment_name
    ON customers (segment, customer_id, customer_name);

-- Puts region first (unlike uq_locations_natural which leads with country) and pre-orders state for GROUP BY.
CREATE INDEX idx_locations_region_state
    ON locations (region, state);

-- Covering index on order_items for order-level sales and profit aggregations, avoiding clustered-index lookups.
CREATE INDEX idx_order_items_order_metrics
    ON order_items (order_id, sales, profit);

ANALYZE TABLE customers, locations, products, orders, order_items;

-- ============================================================================
-- AFTER SECONDARY INDEXES
-- ============================================================================

-- Query 1 after: Covering index range scan on idx_orders_date_customer (632 rows, Sort eliminated)
-- + Covering index lookup on idx_order_items_order_metrics.
-- Recorded after: cost=1005 (-63%), actual time=0.04..3.91 ms (-48% total, ~70x faster first row).
EXPLAIN ANALYZE
SELECT
    o.order_date,
    o.customer_id,
    COUNT(DISTINCT o.order_id) AS order_count,
    ROUND(SUM(oi.sales), 2) AS total_sales,
    ROUND(SUM(oi.profit), 2) AS total_profit
FROM orders AS o
INNER JOIN order_items AS oi
    ON o.order_id = oi.order_id
WHERE o.order_date BETWEEN '2017-10-01' AND '2017-12-31'
GROUP BY o.order_date, o.customer_id;

-- Query 2 after: Covering index lookups across all three tables
-- (idx_customers_segment_name -> idx_orders_customer_date -> idx_order_items_order_metrics).
-- Recorded after: actual time=6.24..6.28 ms (-31%).
EXPLAIN ANALYZE
SELECT
    c.customer_id,
    c.customer_name,
    o.order_id,
    o.order_date,
    o.ship_mode,
    ROUND(SUM(oi.sales), 2) AS order_sales
FROM customers AS c
INNER JOIN orders AS o
    ON c.customer_id = o.customer_id
INNER JOIN order_items AS oi
    ON o.order_id = oi.order_id
WHERE c.segment = 'Corporate'
  AND o.order_date >= '2017-01-01'
GROUP BY c.customer_id, c.customer_name, o.order_id, o.order_date, o.ship_mode
ORDER BY o.order_date DESC;

-- Query 3 after: Covering index lookup on idx_locations_region_state (181 rows, Sort eliminated)
-- + Covering index lookups on orders and idx_order_items_order_metrics.
-- Recorded after: cost=2221 (-20%), actual time=0.87..11.10 ms (-19%).
EXPLAIN ANALYZE
SELECT
    l.region,
    l.state,
    COUNT(DISTINCT o.order_id) AS order_count,
    ROUND(SUM(oi.sales), 2) AS total_sales,
    ROUND(SUM(oi.profit), 2) AS total_profit
FROM locations AS l
INNER JOIN orders AS o
    ON l.location_id = o.location_id
INNER JOIN order_items AS oi
    ON o.order_id = oi.order_id
WHERE l.region = 'West'
GROUP BY l.region, l.state;
