# Olist – Monthly Delivery Performance Review (Power BI)

![Dashboard](images/dashboard.png)

## Operational Purpose
Supports a **monthly delivery performance review** for an operations / logistics
manager. Each month the dashboard answers three questions:
1. Did we meet the on-time delivery target last month?
2. Where did delays come from – seller handling or carrier transit?
3. Which orders were most delayed, and by how much?

Scope: delivered orders only, grouped by purchase month (Olist public data, 2016–2018).
It is a retrospective review, not real-time order tracking.

## Data Architecture

```
Kaggle CSV files (9) ──► Databricks ──► Bronze ──► Silver ──► Power BI
IBGE API (city list) ──► Python notebook ──┘                  (data model + DAX)
```

**Data sources**
- [Olist Brazilian E-Commerce dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce/data) (Kaggle):
  9 CSV files – orders, order items, payments, reviews, customers, sellers,
  products, geolocation and category translation
- Official list of Brazilian cities from the public **IBGE API**, used to
  correct and standardise city names

**Databricks** (Free Edition, SQL pipeline)
- **Bronze:** the CSV files are loaded as they are; new files are picked up
  automatically on the next run
- **Silver:** correct data types, invalid rows removed, city names matched to the
  official IBGE names, duplicate reviews removed, readable labels
- **Gold:** There is no separate gold layer in Databricks; the Power BI model takes that role
  
→ Pipeline details, data profiling findings and code: [databricks/README.md](databricks/README.md)

**Power BI – reporting layer**
- Connects to the silver tables in **Import** mode: the data is copied into the
  report and updated when it is refreshed
- Star schema data model: two fact tables, orders (one row per order) and
  order items (one row per product in an order), with dimension tables for
  date, customers, products and sellers. This dashboard uses mainly orders
  and order items

## Refresh & Automation
- **Current state:**
  - The Databricks pipeline is started manually; each run only processes new files
  - Power BI is refreshed manually in Power BI Desktop
- **In production:**
  - A Databricks Job runs on a schedule
  - Power BI Service refreshes the report automatically after each run, using a
    service account instead of a personal login

## KPIs & Monitoring
| KPI | Definition | Target |
|---|---|---|
| Delivered Orders | Distinct delivered orders, by purchase month | – |
| On-Time Delivery Rate | Share of delivered orders delivered on or before the estimated date (calendar days) | 95% |
| Freight to Item Ratio | Total freight ÷ total item price | 8%  |
| Avg Days to Deliver | Average calendar days from purchase to customer delivery | – |
| Days Late (table) | Calendar days between the estimated and the actual delivery date | – |
| % Over Promised Time (table) | Days late ÷ promised days (purchase to estimated date) | Severity icons: >50% severe, 25–50% moderate, <25% minor |

- Month-over-month changes: **percentage points (pp)** for rates, **%** for counts and averages
- "Where is time lost?" compares average stage durations for late vs. on-time orders

## Reliability & Maintenance
**In Databricks:**
- During development, every bronze table was checked once for missing values,
  duplicates and wrong values; the results became the silver cleaning rules
- Silver filters skip rows with missing IDs or invalid values (e.g. negative prices).
  They skip 0 rows in the current data, and skipped rows stay in bronze
- Limitation: skipped rows are not reported (only payments has a rule that counts
  them, visible in the pipeline). Next step: counting rules on all silver tables
  and an email alert when rows are dropped

**In Power BI (checks done during development):**
- Numbers checked during development: the delivery stages add up to the total
  delivery time, and KPI values were recalculated by hand for sample orders
- Defined "late" by calendar date, not date and time: orders delivered on the
  promised day count as on time. This raised on-time delivery for May 2018
  from 91.76% to 93.44%

**Known limitations:**
- Orders that never arrived (2,963 of 99,441, about 3%: canceled, unavailable,
  still shipping) are not part of the on-time rate, so it does not show undelivered
  orders. A separate KPI (e.g. % of orders not delivered) would cover this
- Many orders show a delivery date of 19/09/2017, which suggests a batch status update;
  their real delivery date is unknown, which inflates delay figures for those months
- The first months (2016) have very few orders, so rates are unreliable there
- The most recent months may look better than reality, because late orders
  were not yet delivered when the data ends


## Business Value
Designed to replace a manual monthly review: in one page the manager sees whether
the target was met, the trend over time, and whether delays come from sellers or
carriers. Example insight: late orders spend about [6×] longer in carrier transit
than on-time orders, while seller handling changes little, which points to carrier
performance as the main lever.


## Tools
Databricks (Free Edition, SQL, Python), Power BI Desktop, Power Query, DAX

## Files
| File | Content |
|---|---|
| [Olist_Delivery_Performance.pbix](Olist_Delivery_Performance.pbix) | Power BI dashboard |
| [databricks/](databricks/) | Pipeline code (setup, bronze, data profiling, silver) and documentation |
| [images/](images/) | Dashboard screenshot |

