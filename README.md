# Superstore E-Commerce Relational Database & Sales Analytics

This project normalizes the Kaggle Sample Superstore dataset (9,994 order line items spanning 2014 to 2017) from a flat CSV file into a 3NF relational MySQL database. The goal is to build a repeatable SQL pipeline covering staging, relational normalization, post-load reconciliation checks, analytical views, and index benchmarking with `EXPLAIN ANALYZE`. Final aggregated outputs are exported for a one-page dashboard tracking revenue, profit margins, regional performance, and discount impact.

## Dataset

Download the 21-column Sample Superstore CSV (`Sample - Superstore.csv`, ~9,994 rows) from Kaggle and place it at `data/raw/Sample - Superstore.csv` before running the SQL scripts.
