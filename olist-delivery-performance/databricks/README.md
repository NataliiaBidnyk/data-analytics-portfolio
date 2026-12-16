# Databricks Pipeline – Bronze and Silver Layers

This folder contains the code that prepares the Olist data for the Power BI dashboard.
For the business side of the project, see the [main README](../README.md).

![Pipeline graph](pipeline_graph.png)

## Overview

```
Kaggle CSV files (9) ──► Volume ──► Bronze tables ──► Silver tables ──► Power BI
IBGE API (city list) ──► Python notebook ──► bronze_ibge_municipios ──┘
```

- **Platform:** Databricks Free Edition, Unity Catalog, serverless compute
- **Pipeline:** Lakeflow Declarative Pipeline ("Olist Pipeline"), written in SQL, triggered mode
- **Catalog:** `olist`
  - schema `bronze` – volume `raw_files` with the original CSV files
  - schema `olist_layers` – all bronze and silver tables

## Files (in run order)

| File | What it does |
|---|---|
| [00_setup.sql](00_setup.sql) | Creates the catalog, schemas and the volume for the raw CSV files |
| [01_ibge_cities.py](01_ibge_cities.py) | Downloads the official list of Brazilian cities from the IBGE API and saves it as a bronze table |
| [02_bronze.sql](02_bronze.sql) | Pipeline: loads the 9 CSV files into bronze tables |
| [03_bronze_data_profiling.sql](03_bronze_data_profiling.sql) | Data quality checks on the bronze tables (not part of the pipeline) |
| [04_silver.sql](04_silver.sql) | Pipeline: cleans and types the data into silver tables |

## Bronze layer – raw data

- The CSV files are read from the volume with Auto Loader into **streaming tables**
- All columns are kept as text, so nothing is lost or changed on load
- Each row stores the **source file name** and **load time**, so every record can be traced
- **Incremental load:** each run only reads new files. "Output records: 0" in the
  pipeline graph means no new files since the last run
- The reviews file is read as multi-line CSV, because review comments can contain line breaks
- The IBGE city list is loaded separately by `01_ibge_cities.py` (Python), before the pipeline runs

## Data profiling – findings and decisions

Before building the silver layer, each bronze table was checked for missing values,
duplicates, keys and value ranges (`03_bronze_data_profiling.sql`).

| Finding | Decision in silver |
|---|---|
| `customer_id` is new for every order; `customer_unique_id` identifies the real customer | Both kept |
| Order items: `order_id` + `order_item_id` is unique; the same product can appear in several lines of one order | Used as the key; no deduplication needed |
| Orders: 99,441 orders, no duplicates; 97% delivered, 2,963 not delivered (shipped, canceled, unavailable…) | Order status kept; the dashboard uses delivered orders only |
| Payments: 103,886 rows for 99,440 orders – an order paid with several methods has several rows | Key is `order_id` + `payment_sequential`; no deduplication |
| Some orders have 2 reviews | Duplicate reviews removed; flag added for orders with a single review |
| Some review rows had invalid order IDs (a date or text), because comments contain line breaks | Reviews file read as multi-line CSV; re-checked: 0 invalid order IDs |
| One zip code has many coordinates (it covers a whole area) | Coordinates averaged per zip code |
| City names spelled in different ways, with or without accents | Cleaned and matched to the official IBGE city names |
| Payments of 0.00 exist (vouchers or store credit) | Kept as valid |
| 3 payments with type "not_defined" | Kept, labelled "Not Defined" |
| Zip codes all have 5 digits; coordinates are inside Brazil | No fix needed; zip codes padded to 5 digits as a safeguard |
| 610 of 32,951 products (1.9%) have no category | Removed from `silver_products` |

## Silver layer – clean data

| Table | Type | Main steps |
|---|---|---|
| `silver_orders` | Streaming table | Dates converted to timestamps; rows without order or customer ID removed |
| `silver_order_items` | Streaming table | Prices as decimals; filters for invalid rows (negative price or freight, missing IDs) – none found in the current data, so they act as safeguards; `total_item_value` = price + freight |
| `silver_order_payments` | Streaming table | Readable payment labels (e.g. "boleto" → "Bank Slip (Boleto)"); data quality rule on order ID (see below) |
| `silver_order_reviews` | Materialized view | Duplicate reviews removed (ROW_NUMBER); `is_single_review` flag |
| `silver_customers` | Materialized view | City and state matched to IBGE names; zip code padded to 5 digits |
| `silver_sellers` | Materialized view | Same city cleaning as customers |
| `silver_geolocation` | Materialized view | Average coordinates per zip code; city matched to IBGE names |
| `silver_products` | Materialized view | Category translated to English; products without a category removed |

**Streaming tables** only add new rows on each run. **Materialized views** are fully
recalculated on each run, because deduplication and joins need the complete data.

## Data quality

- **Filters** in silver remove rows with missing IDs and invalid values
  (e.g. negative prices, order item number ≤ 0)
- The ID and value filters currently remove **0 rows** (checked in the profiling); they
  protect against bad rows in future files. The only rows removed on purpose are the
  610 products without a category and the duplicate reviews
- **Pipeline expectation** on `silver_order_payments`: rows without an order ID are
  dropped, and the number of dropped rows is shown in the pipeline's data quality metrics
- **Fails safely:** a code error stops the pipeline before any table is changed

## Known points and improvements

- **Schema names:** separate `bronze` and `silver` schemas would be clearer than one
  `olist_layers` schema
- **Geolocation:** the table is grouped by zip code, city and state, so one zip code can
  have more than one row if its city name could not be matched. Check this before
  joining on zip code
- **Products without a category** (610, 1.9%) are removed, so their order items have
  no product category in Power BI
- **Automation:** the IBGE notebook and the pipeline are started separately. A Databricks
  Job could run both in order on a schedule
