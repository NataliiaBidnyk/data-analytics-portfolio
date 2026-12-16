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

→ Pipeline details, data profiling findings and code: [databricks/README.md](databricks/README.md)

**Power BI – reporting layer**
- Connects to the silver tables in **Import** mode: the data is copied into the
  report and updated when it is refreshed
- Power Query: the purchase timestamp is kept twice – as a date (to link to the
  date table) and as a full timestamp (to measure durations)
- Data model: orders and order items linked to a date table; a small table
  drives the metric selector in the trend chart
- Calculated columns and DAX measures for delivery stages, late orders, KPIs and targets
- There is no separate gold layer in Databricks; the Power BI model takes that role

## Refresh & Automation
- **Current state:**
  - The Databricks pipeline is started manually; each run only processes new files
  - The IBGE city notebook is run separately
  - Power BI is refreshed manually in Power BI Desktop
  - [add the 403 / token status, e.g. "refresh requires signing in to Databricks again"]
- **In production:**
  - A Databricks Job runs both steps in order (city notebook, then the pipeline) on a schedule
  - Power BI Service refreshes the report automatically after each run, using a
    service account instead of a personal login

## KPIs & Monitoring
| KPI | Definition | Target |
|---|---|---|
| Delivered Orders | Distinct delivered orders, by purchase month | – |
| On-Time Delivery Rate | Share of delivered orders delivered on or before the estimated date (calendar days) | 95% |
| Freight to Item Ratio | [your formula, e.g. total freight ÷ total item price] | 8% [explain source] |
| Avg Days to Deliver | Average calendar days from purchase to customer delivery | – |
| Days Late / % Over Promised | Days after the estimated date; days late ÷ promised days | – |

- Month-over-month changes: **percentage points (pp)** for rates, **%** for counts and averages
- Targets are defined once as measures and reused in cards, variance and the trend line
- "Where is time lost?" compares average stage durations for late vs. on-time orders

## Reliability & Maintenance
**In Databricks:**
- Every bronze table was profiled before cleaning (missing values, duplicates,
  keys, value ranges); the findings decided the silver rules
- Silver filters remove rows with missing IDs or invalid values (e.g. negative prices)
- A pipeline data quality rule drops payments without an order ID and counts them
- A code error stops the pipeline before any table is changed

**In Power BI (checks done during development):**
- Stage durations reconciled: payment + seller + carrier = total delivery time
- Found and fixed inconsistent "late" definitions (date vs. date-time comparison).
  On-time delivery for May 2018 changed from 91.76% to 93.44% after the fix
- Found a duration column that used a date-only purchase field instead of the full
  timestamp (gap up to ~0.8 days per order); fixed
- Blank dates are handled explicitly (shown as blank, not 0)

**Known limitations:**
- Only delivered orders are included: 96,478 of 99,441 orders (97%). The other 2,963
  (shipped, canceled, unavailable, etc.) are excluded
- Products without a category (610, 1.9%) are removed in the silver layer, so their
  order items have no product category in the dashboard
- Many orders show a delivery date of 19/09/2017, which suggests a batch status update;
  their real delivery date is unknown, which inflates delay figures for those months
- The first months (2016) have very few orders, so rates are unreliable there
- The most recent months may look better than reality, because late orders
  were not yet delivered when the data ends

**In production:** refresh failure alerts in Power BI Service, plus row-count and
blank-date checks after each refresh.

## Business Value
Designed to replace a manual monthly review: in one page the manager sees whether
the target was met, the trend over time, and whether delays come from sellers or
carriers. Example insight: late orders spend about [6×] longer in carrier transit
than on-time orders, while seller handling changes little, which points to carrier
performance as the main lever.
*(Portfolio project – no measured time savings.)*

## Tools
Databricks (Free Edition, SQL, Python), Power BI Desktop, Power Query, DAX

## Files
| File | Content |
|---|---|
| [Olist_Delivery_Performance.pbix](Olist_Delivery_Performance.pbix) | Power BI dashboard |
| [databricks/](databricks/) | Pipeline code (setup, bronze, data profiling, silver) and documentation |
| [images/](images/) | Dashboard screenshot |

## What I learned
[In your own words – e.g. defining a metric once, checking that parts add up to
the whole, percentage points vs. percent]

