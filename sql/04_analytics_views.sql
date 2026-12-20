USE superstore_db;

CREATE OR REPLACE VIEW v_monthly_sales_profit AS
WITH monthly AS (
    SELECT
        YEAR(o.order_date) AS order_year,
        MONTH(o.order_date) AS order_month_num,
        DATE_FORMAT(o.order_date, '%Y-%m') AS year_month_label,
        STR_TO_DATE(DATE_FORMAT(o.order_date, '%Y-%m-01'), '%Y-%m-%d') AS month_start_date,
        COUNT(DISTINCT o.order_id) AS order_count,
        SUM(oi.sales) AS raw_sales,
        SUM(oi.profit) AS raw_profit
    FROM orders AS o
    INNER JOIN order_items AS oi
        ON o.order_id = oi.order_id
    GROUP BY
        YEAR(o.order_date),
        MONTH(o.order_date),
        DATE_FORMAT(o.order_date, '%Y-%m'),
        STR_TO_DATE(DATE_FORMAT(o.order_date, '%Y-%m-01'), '%Y-%m-%d')
),
with_lag AS (
    SELECT
        order_year,
        order_month_num,
        year_month_label,
        month_start_date,
        order_count,
        raw_sales,
        raw_profit,
        LAG(raw_sales) OVER (ORDER BY month_start_date) AS prev_month_sales
    FROM monthly
)
SELECT
    order_year,
    order_month_num,
    year_month_label,
    month_start_date,
    order_count,
    ROUND(raw_sales, 2) AS total_sales,
    ROUND(raw_profit, 2) AS total_profit,
    ROUND(raw_profit / NULLIF(raw_sales, 0) * 100, 2) AS profit_margin_pct,
    ROUND(prev_month_sales, 2) AS prev_month_sales,
    ROUND((raw_sales - prev_month_sales) / NULLIF(prev_month_sales, 0) * 100, 2) AS mom_sales_growth_pct
FROM with_lag
ORDER BY month_start_date;

CREATE OR REPLACE VIEW v_category_performance AS
SELECT
    p.category,
    p.sub_category,
    COUNT(DISTINCT oi.order_id) AS order_count,
    COUNT(*) AS line_item_count,
    SUM(oi.quantity) AS total_quantity,
    ROUND(SUM(oi.sales), 2) AS total_sales,
    ROUND(SUM(oi.profit), 2) AS total_profit,
    ROUND(SUM(oi.profit) / NULLIF(SUM(oi.sales), 0) * 100, 2) AS profit_margin_pct,
    ROUND(AVG(oi.discount) * 100, 2) AS avg_discount_pct
FROM order_items AS oi
INNER JOIN products AS p
    ON oi.product_id = p.product_id
GROUP BY p.category, p.sub_category
ORDER BY p.category, total_profit DESC;

-- bucket_sort_order keeps discount ranges ordered numerically in BI charts instead of alphabetically.
CREATE OR REPLACE VIEW v_discount_impact AS
SELECT
    CASE
        WHEN oi.discount = 0 THEN 1
        WHEN oi.discount <= 0.10 THEN 2
        WHEN oi.discount <= 0.20 THEN 3
        WHEN oi.discount <= 0.30 THEN 4
        ELSE 5
    END AS bucket_sort_order,
    CASE
        WHEN oi.discount = 0 THEN '0%'
        WHEN oi.discount <= 0.10 THEN '1-10%'
        WHEN oi.discount <= 0.20 THEN '11-20%'
        WHEN oi.discount <= 0.30 THEN '21-30%'
        ELSE '>30%'
    END AS discount_bucket,
    COUNT(*) AS line_item_count,
    COUNT(DISTINCT oi.order_id) AS order_count,
    ROUND(SUM(oi.sales), 2) AS total_sales,
    ROUND(SUM(oi.profit), 2) AS total_profit,
    ROUND(AVG(oi.profit), 2) AS avg_profit_per_item,
    ROUND(SUM(oi.profit) / NULLIF(SUM(oi.sales), 0) * 100, 2) AS profit_margin_pct,
    ROUND(AVG(CASE WHEN oi.profit < 0 THEN 1 ELSE 0 END) * 100, 2) AS unprofitable_item_pct
FROM order_items AS oi
GROUP BY bucket_sort_order, discount_bucket
ORDER BY bucket_sort_order;

CREATE OR REPLACE VIEW v_regional_profitability AS
SELECT
    l.region,
    l.state,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_id) AS customer_count,
    ROUND(SUM(oi.sales), 2) AS total_sales,
    ROUND(SUM(oi.profit), 2) AS total_profit,
    ROUND(SUM(oi.profit) / NULLIF(SUM(oi.sales), 0) * 100, 2) AS profit_margin_pct,
    ROUND(SUM(oi.sales) / NULLIF(COUNT(DISTINCT o.order_id), 0), 2) AS avg_order_value
FROM orders AS o
INNER JOIN locations AS l
    ON o.location_id = l.location_id
INNER JOIN order_items AS oi
    ON o.order_id = oi.order_id
GROUP BY l.region, l.state
ORDER BY l.region, total_profit DESC;

-- One row per customer with segment-level repeat rate, average LTV, rank, and cumulative revenue.
CREATE OR REPLACE VIEW v_customer_segments AS
WITH customer_totals AS (
    SELECT
        c.segment,
        c.customer_id,
        c.customer_name,
        COUNT(DISTINCT o.order_id) AS order_count,
        CASE WHEN COUNT(DISTINCT o.order_id) > 1 THEN 1 ELSE 0 END AS is_repeat_customer,
        SUM(oi.sales) AS raw_ltv,
        SUM(oi.profit) AS raw_profit
    FROM customers AS c
    INNER JOIN orders AS o
        ON c.customer_id = o.customer_id
    INNER JOIN order_items AS oi
        ON o.order_id = oi.order_id
    GROUP BY c.segment, c.customer_id, c.customer_name
)
SELECT
    segment,
    customer_id,
    customer_name,
    order_count,
    is_repeat_customer,
    ROUND(raw_ltv, 2) AS lifetime_value,
    ROUND(raw_profit, 2) AS lifetime_profit,
    ROUND(raw_profit / NULLIF(raw_ltv, 0) * 100, 2) AS profit_margin_pct,
    DENSE_RANK() OVER (
        PARTITION BY segment
        ORDER BY raw_ltv DESC
    ) AS segment_rank,
    ROUND(
        AVG(is_repeat_customer) OVER (PARTITION BY segment) * 100,
        2
    ) AS segment_repeat_order_rate_pct,
    ROUND(
        AVG(raw_ltv) OVER (PARTITION BY segment),
        2
    ) AS segment_avg_ltv,
    ROUND(
        SUM(raw_ltv) OVER (
            PARTITION BY segment
            ORDER BY raw_ltv DESC, customer_id ASC
        ),
        2
    ) AS running_segment_revenue
FROM customer_totals
ORDER BY segment, segment_rank, customer_id;
