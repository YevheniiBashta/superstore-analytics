USE superstore_db;

DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS locations;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
    customer_id VARCHAR(20) NOT NULL,
    customer_name VARCHAR(100) NOT NULL,
    segment VARCHAR(30) NOT NULL,
    PRIMARY KEY (customer_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Surrogate key is used because postal codes are not unique across cities/states and can be NULL.
CREATE TABLE locations (
    location_id INT NOT NULL AUTO_INCREMENT,
    country VARCHAR(50) NOT NULL,
    region VARCHAR(20) NOT NULL,
    state VARCHAR(50) NOT NULL,
    city VARCHAR(60) NOT NULL,
    postal_code VARCHAR(10) NULL,
    PRIMARY KEY (location_id),
    UNIQUE KEY uq_locations_natural (country, region, state, city, postal_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE products (
    product_id VARCHAR(25) NOT NULL,
    category VARCHAR(30) NOT NULL,
    sub_category VARCHAR(30) NOT NULL,
    product_name VARCHAR(255) NOT NULL,
    PRIMARY KEY (product_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE orders (
    order_id VARCHAR(20) NOT NULL,
    order_date DATE NOT NULL,
    ship_date DATE NOT NULL,
    ship_mode VARCHAR(30) NOT NULL,
    customer_id VARCHAR(20) NOT NULL,
    location_id INT NOT NULL,
    PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id) REFERENCES customers (customer_id),
    CONSTRAINT fk_orders_location FOREIGN KEY (location_id) REFERENCES locations (location_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Sales and profit keep 4 decimal places so totals reconcile with staging_orders to the cent
-- (rounding each row to 2 decimals drifts total sales by $0.21 and profit by $0.77).
CREATE TABLE order_items (
    row_id INT NOT NULL,
    order_id VARCHAR(20) NOT NULL,
    product_id VARCHAR(25) NOT NULL,
    sales DECIMAL(10,4) NOT NULL,
    quantity INT NOT NULL,
    discount DECIMAL(5,2) NOT NULL,
    profit DECIMAL(10,4) NOT NULL,
    PRIMARY KEY (row_id),
    CONSTRAINT fk_order_items_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
    CONSTRAINT fk_order_items_product FOREIGN KEY (product_id) REFERENCES products (product_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO customers (customer_id, customer_name, segment)
SELECT DISTINCT
    customer_id,
    customer_name,
    segment
FROM staging_orders
ORDER BY customer_id;

-- LPAD restores leading zeros stripped from 4-digit US East Coast postal codes in the raw CSV.
INSERT INTO locations (country, region, state, city, postal_code)
SELECT DISTINCT
    country,
    region,
    state,
    city,
    CASE
        WHEN postal_code IS NULL THEN NULL
        ELSE LPAD(postal_code, 5, '0')
    END AS normalized_postal_code
FROM staging_orders
ORDER BY country, region, state, city, normalized_postal_code;

-- 32 product_id values appear under two different product_name strings in the raw CSV;
-- pick the most frequent name per product_id with an alphabetical tie-break.
INSERT INTO products (product_id, category, sub_category, product_name)
WITH ranked_products AS (
    SELECT
        product_id,
        category,
        sub_category,
        product_name,
        ROW_NUMBER() OVER (
            PARTITION BY product_id
            ORDER BY COUNT(*) DESC, product_name ASC
        ) AS rn
    FROM staging_orders
    GROUP BY product_id, category, sub_category, product_name
)
SELECT
    product_id,
    category,
    sub_category,
    product_name
FROM ranked_products
WHERE rn = 1
ORDER BY product_id;

INSERT INTO orders (order_id, order_date, ship_date, ship_mode, customer_id, location_id)
SELECT DISTINCT
    s.order_id,
    STR_TO_DATE(s.order_date, '%m/%d/%Y') AS order_date,
    STR_TO_DATE(s.ship_date, '%m/%d/%Y') AS ship_date,
    s.ship_mode,
    s.customer_id,
    l.location_id
FROM staging_orders AS s
INNER JOIN locations AS l
    ON s.country = l.country
   AND s.region = l.region
   AND s.state = l.state
   AND s.city = l.city
   AND (
       CASE
           WHEN s.postal_code IS NULL THEN NULL
           ELSE LPAD(s.postal_code, 5, '0')
       END
   ) <=> l.postal_code
ORDER BY s.order_id;

INSERT INTO order_items (row_id, order_id, product_id, sales, quantity, discount, profit)
SELECT
    row_id,
    order_id,
    product_id,
    sales,
    quantity,
    discount,
    profit
FROM staging_orders
ORDER BY row_id;
