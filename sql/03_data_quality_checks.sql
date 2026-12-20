USE superstore_db;

-- 1. Row count reconciliation between staging and normalized tables
SELECT
    'row_count_staging_vs_order_items' AS check_name,
    (SELECT COUNT(*) FROM staging_orders) AS staging_value,
    (SELECT COUNT(*) FROM order_items) AS normalized_value,
    CASE
        WHEN (SELECT COUNT(*) FROM staging_orders) = (SELECT COUNT(*) FROM order_items) THEN 'PASS'
        ELSE 'FAIL'
    END AS status
UNION ALL
SELECT
    'distinct_orders_match',
    (SELECT COUNT(DISTINCT order_id) FROM staging_orders),
    (SELECT COUNT(*) FROM orders),
    CASE
        WHEN (SELECT COUNT(DISTINCT order_id) FROM staging_orders) = (SELECT COUNT(*) FROM orders) THEN 'PASS'
        ELSE 'FAIL'
    END
UNION ALL
SELECT
    'distinct_customers_match',
    (SELECT COUNT(DISTINCT customer_id) FROM staging_orders),
    (SELECT COUNT(*) FROM customers),
    CASE
        WHEN (SELECT COUNT(DISTINCT customer_id) FROM staging_orders) = (SELECT COUNT(*) FROM customers) THEN 'PASS'
        ELSE 'FAIL'
    END
UNION ALL
SELECT
    'distinct_products_match',
    (SELECT COUNT(DISTINCT product_id) FROM staging_orders),
    (SELECT COUNT(*) FROM products),
    CASE
        WHEN (SELECT COUNT(DISTINCT product_id) FROM staging_orders) = (SELECT COUNT(*) FROM products) THEN 'PASS'
        ELSE 'FAIL'
    END;

-- 2. Orphaned foreign key checks across all four relationships
SELECT
    'orphan_orders_customer_id' AS check_name,
    COUNT(*) AS orphan_count,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM orders AS o
LEFT JOIN customers AS c ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL
UNION ALL
SELECT
    'orphan_orders_location_id',
    COUNT(*),
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM orders AS o
LEFT JOIN locations AS l ON o.location_id = l.location_id
WHERE l.location_id IS NULL
UNION ALL
SELECT
    'orphan_order_items_order_id',
    COUNT(*),
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM order_items AS oi
LEFT JOIN orders AS o ON oi.order_id = o.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT
    'orphan_order_items_product_id',
    COUNT(*),
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM order_items AS oi
LEFT JOIN products AS p ON oi.product_id = p.product_id
WHERE p.product_id IS NULL;

-- 3. Null and blank checks (some Superstore CSV variants omit postal_code for Burlington, VT)
SELECT
    'null_or_blank_postal_codes' AS check_name,
    COUNT(*) AS issue_count,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'WARN' END AS status
FROM locations
WHERE postal_code IS NULL OR TRIM(postal_code) = ''
UNION ALL
SELECT
    'non_5_digit_postal_codes',
    COUNT(*),
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'WARN' END
FROM locations
WHERE postal_code IS NOT NULL AND CHAR_LENGTH(postal_code) <> 5
UNION ALL
SELECT
    'null_or_blank_customer_names',
    COUNT(*),
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM customers
WHERE customer_name IS NULL OR TRIM(customer_name) = ''
UNION ALL
SELECT
    'null_or_blank_product_names',
    COUNT(*),
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM products
WHERE product_name IS NULL OR TRIM(product_name) = '';

-- 4. Date sanity checks (ship_date must be on or after order_date)
SELECT
    'ship_date_before_order_date' AS check_name,
    SUM(CASE WHEN ship_date < order_date OR order_date IS NULL OR ship_date IS NULL THEN 1 ELSE 0 END) AS invalid_order_count,
    MIN(order_date) AS min_order_date,
    MAX(order_date) AS max_order_date,
    MIN(DATEDIFF(ship_date, order_date)) AS min_ship_days,
    MAX(DATEDIFF(ship_date, order_date)) AS max_ship_days,
    CASE
        WHEN SUM(CASE WHEN ship_date < order_date OR order_date IS NULL OR ship_date IS NULL THEN 1 ELSE 0 END) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS status
FROM orders;

-- 5. Revenue, profit, and quantity reconciliation against staging_orders (exact and to the cent)
SELECT
    'total_sales' AS metric,
    ROUND(s.total_sales, 2) AS staging_cents,
    ROUND(n.total_sales, 2) AS normalized_cents,
    (n.total_sales - s.total_sales) AS exact_diff,
    CASE
        WHEN ROUND(s.total_sales, 2) = ROUND(n.total_sales, 2)
         AND s.total_sales = n.total_sales THEN 'PASS'
        ELSE 'FAIL'
    END AS status
FROM (SELECT SUM(sales) AS total_sales FROM staging_orders) AS s
CROSS JOIN (SELECT SUM(sales) AS total_sales FROM order_items) AS n
UNION ALL
SELECT
    'total_profit',
    ROUND(s.total_profit, 2),
    ROUND(n.total_profit, 2),
    (n.total_profit - s.total_profit),
    CASE
        WHEN ROUND(s.total_profit, 2) = ROUND(n.total_profit, 2)
         AND s.total_profit = n.total_profit THEN 'PASS'
        ELSE 'FAIL'
    END
FROM (SELECT SUM(profit) AS total_profit FROM staging_orders) AS s
CROSS JOIN (SELECT SUM(profit) AS total_profit FROM order_items) AS n
UNION ALL
SELECT
    'total_quantity',
    s.total_qty,
    n.total_qty,
    (n.total_qty - s.total_qty),
    CASE WHEN s.total_qty = n.total_qty THEN 'PASS' ELSE 'FAIL' END
FROM (SELECT SUM(quantity) AS total_qty FROM staging_orders) AS s
CROSS JOIN (SELECT SUM(quantity) AS total_qty FROM order_items) AS n;
