# Superstore E-Commerce Relational Database & Sales Analytics

This project normalizes the Kaggle Sample Superstore dataset (9,994 order line items from 2014 to 2017, totaling $2,297,200.86 in sales and $286,397.02 in profit across 5,009 orders) from a flat CSV file into a 3NF MySQL 8.0 database. It covers raw CSV staging, relational schema design, post-load reconciliation checks, five analytical SQL views, `EXPLAIN ANALYZE` index benchmarking, and a one-page Power BI dashboard.

## Dashboard Preview

![Superstore Sales and Profitability Dashboard](images/dashboard_overview.png)

Source workbook: `dashboard/superstore_dashboard.pbix` (built from `data/exports/superstore_dashboard_fact.csv`, with individual SQL view exports in `data/exports/v_*.csv`).

## Relational Schema (3NF)

![3NF Relational Schema](images/schema_erd.png)

| Table | Primary Key | Rows | Key Columns & Notes |
| --- | --- | ---: | --- |
| `staging_orders` | — | 9,994 | Raw CSV landing table (`latin1`/cp1252 load into `utf8mb4`, raw `M/D/YYYY` dates) |
| `customers` | `customer_id` | 793 | `customer_name`, `segment` |
| `locations` | `location_id` | 632 | `country`, `region`, `state`, `city`, `postal_code` (leading zeros restored via `LPAD`) |
| `products` | `product_id` | 1,862 | `category`, `sub_category`, `product_name` (32 multi-name `product_id`s deduplicated by frequency) |
| `orders` | `order_id` | 5,009 | `order_date` (`DATE`), `ship_date` (`DATE`), `ship_mode`, `customer_id`, `location_id` |
| `order_items` | `row_id` | 9,994 | `order_id`, `product_id`, `sales`, `quantity`, `discount`, `profit` (`DECIMAL(10,4)` for cent-exact reconciliation) |

## Key Findings

- **Profit turns negative above 20% discount:** Items discounted 0–20% stayed profitable (+11.6% to +29.5% margin), while items above 20% lost $135,376 overall (`21-30%`: -10.05% margin; `>30%`: -48.16% margin).
- **Losses concentrate in 3 of 17 sub-categories:** Tables (-8.56% margin, -$17,725), Bookcases (-3.02%, -$3,473), and Supplies (-2.55%, -$1,189) lost money, while Copiers led total profit ($55,618 at 37.20% margin).
- **Central lags on margin despite strong sales:** West led profit at $108,418 (14.94% margin), whereas Central earned only $39,706 (7.92% margin), weighed down by losses in Texas (-$25,729) and Illinois (-$12,608).
- **Steady 4-year growth and retention:** From 2014 to 2017, annual sales grew 51.4% ($484K to $733K) and profit grew 88.6% ($50K to $93K), with repeat-order rates above 97% across all segments.

## Index Benchmarking (`EXPLAIN ANALYZE`)

Five targeted composite/covering indexes were added in `sql/05_indexing_and_explain.sql` (`idx_orders_date_customer`, `idx_orders_customer_date`, `idx_customers_segment_name`, `idx_locations_region_state`, `idx_order_items_order_metrics`) and benchmarked on MySQL 8.0.46 (warm cache):

| Query | Before Secondary Indexes | After Secondary Indexes | Change |
| --- | --- | --- | --- |
| Q1: Q4 2017 date-range sales filter | `Table scan on orders` (5,009 rows) + `Sort` / **7.46 ms** (cost 2,717) | `Covering index range scan` (632 rows, `Sort` removed) / **3.91 ms** (cost 1,005) | **-48%** total (~70x faster first row) |
| Q2: Corporate 2017+ order history | `Table scan on customers` + non-covering FK lookups / **9.14 ms** | `Covering index lookups` across all 3 tables / **6.28 ms** | **-31%** total |
| Q3: West region state aggregation | Full `Index scan` on `uq_locations_natural` (632 rows) + `Sort` / **13.70 ms** (cost 2,765) | `Covering index lookup` on `idx_locations_region_state` (181 rows, `Sort` removed) / **11.10 ms** (cost 2,221) | **-19%** total |

## How to Reproduce

1. **Dataset:** Download the 21-column Kaggle Sample Superstore CSV (~9,994 rows) and save it at `data/raw/Sample - Superstore.csv` (excluded from git via `.gitignore`).
2. **MySQL 8.0+ setup:** Ensure `local_infile=1` is enabled on your MySQL server, then run the scripts in order from the repository root:

```powershell
mysql --local-infile=1 -u root -e "source sql/01_staging_and_schema.sql"
mysql -u root -e "source sql/02_normalize_and_load.sql"
mysql -u root --table -e "source sql/03_data_quality_checks.sql"
mysql -u root -e "source sql/04_analytics_views.sql"
mysql -u root -e "source sql/05_indexing_and_explain.sql"
```

## Project Structure

```text
superstore-analytics/
├── .gitignore
├── README.md
├── data/
│   ├── raw/              # Sample - Superstore.csv (downloaded from Kaggle, gitignored)
│   └── exports/          # Aggregated view CSVs (v_*.csv) and joined fact CSV for Power BI
├── sql/
│   ├── 01_staging_and_schema.sql
│   ├── 02_normalize_and_load.sql
│   ├── 03_data_quality_checks.sql
│   ├── 04_analytics_views.sql
│   └── 05_indexing_and_explain.sql
├── dashboard/
│   └── superstore_dashboard.pbix
└── images/
    ├── dashboard_overview.png
    └── schema_erd.png
```
