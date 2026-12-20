CREATE DATABASE IF NOT EXISTS superstore_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE superstore_db;

DROP TABLE IF EXISTS staging_orders;

-- Dates stay as raw M/D/YYYY text here and are cast to DATE during normalization.
-- Sales and profit use DECIMAL(12,4) because raw CSV values carry up to 4 decimals.
CREATE TABLE staging_orders (
    row_id INT NOT NULL,
    order_id VARCHAR(20) NOT NULL,
    order_date VARCHAR(20) NOT NULL,
    ship_date VARCHAR(20) NOT NULL,
    ship_mode VARCHAR(30) NOT NULL,
    customer_id VARCHAR(20) NOT NULL,
    customer_name VARCHAR(100) NOT NULL,
    segment VARCHAR(30) NOT NULL,
    country VARCHAR(50) NOT NULL,
    city VARCHAR(60) NOT NULL,
    state VARCHAR(50) NOT NULL,
    postal_code VARCHAR(10) NULL,
    region VARCHAR(20) NOT NULL,
    product_id VARCHAR(25) NOT NULL,
    category VARCHAR(30) NOT NULL,
    sub_category VARCHAR(30) NOT NULL,
    product_name VARCHAR(255) NOT NULL,
    sales DECIMAL(12,4) NOT NULL,
    quantity INT NOT NULL,
    discount DECIMAL(5,2) NOT NULL,
    profit DECIMAL(12,4) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Run from the repository root with:
--   mysql --local-infile=1 -u root -e "source sql/01_staging_and_schema.sql"
-- MySQL latin1 maps Windows-1252 (cp1252), matching smart quotes and non-ASCII bytes in the CSV.
-- ESCAPED BY '' ensures RFC 4180 doubled quotes ("") inside product names load verbatim.
LOAD DATA LOCAL INFILE 'data/raw/Sample - Superstore.csv'
INTO TABLE staging_orders
CHARACTER SET latin1
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY ''
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES (
    row_id,
    order_id,
    order_date,
    ship_date,
    ship_mode,
    customer_id,
    customer_name,
    segment,
    country,
    city,
    state,
    @postal_code,
    region,
    product_id,
    category,
    sub_category,
    product_name,
    sales,
    quantity,
    discount,
    profit
)
SET postal_code = NULLIF(TRIM(@postal_code), '');
