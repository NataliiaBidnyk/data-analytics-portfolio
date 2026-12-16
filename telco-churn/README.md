# Telco Customer Churn Analysis

Python analysis of what factors are linked to customer churn at a telecom company, which groups are most at risk, and how much revenue churn costs.

**Tools:** Python (pandas, matplotlib, seaborn, SciPy), Jupyter Notebook

## Business Question

Which customers are most likely to leave, why, and how much revenue does churn cost the company? What actions could reduce it?

## Dataset

[Telco Customer Churn](https://www.kaggle.com/datasets/blastchar/telco-customer-churn) (IBM sample data, via Kaggle): 7,043 customers of a fictional telecom company, 21 columns. It covers demographics, subscribed services, contract and billing details, and whether the customer left the company.

**Limitations of the data:** one snapshot with no dates (the churn period is not clearly defined), sample data (not a real company), and no information on why customers left.

## Methodology

1. **Data cleaning** ([01_data_cleaning.ipynb](01_data_cleaning.ipynb)): checked duplicates and missing values, fixed data types and formats, and made categories consistent. No rows removed.
2. **Exploratory analysis** ([02_churn_analysis.ipynb](02_churn_analysis.ipynb)): compared churn rates across customer groups (e.g. contract, tenure, payment method), then combined the strongest factors into high-risk segments.
3. **Statistical tests:** chi-square tests to check that differences between groups are not random, plus correlations.
4. **Segments and revenue:** high-risk groups, their size, and the monthly revenue lost to churn.

## Key Findings

Overall, **26.5% of customers left** (1,869 of 7,043).

### What factors are linked to churn?

- **Short contracts make it easy to leave.** 43% of month-to-month customers left, compared with 11% on one-year and 3% on two-year contracts.
- **Customers with fewer extra services leave more.** Among internet customers, churn falls from 52% with no add-ons to 5% with all six. Churners do not pay more for the same service: within each internet type they pay slightly less, because they have fewer add-ons. So the problem looks like value for money, not price alone.
- **Fiber customers leave much more than DSL customers** (42% vs 19%), even though fiber is the premium product. Phone-only customers rarely leave (7%). The data cannot show why fiber churn is so high.

### Which customers are most at risk?

- **New month-to-month customers:** 55% leave in the first 6 months.
- **Month-to-month customers with internet and no add-ons:** 53.6% churn, double the average (670 customers).
- **Electronic check payers:** 45% churn, the highest of all payment methods in every contract type.

### How much revenue does churn cost?

- Customers who left paid **~$139K per month**, which is **30.5% of all monthly billing** (~$1.67M per year). They are 26.5% of customers but 30.5% of revenue, because they paid more on average.
- **Fiber customers account for 82% of this lost revenue (~$114K/month).** This makes the fiber churn gap the most expensive problem to solve.

![Churn rate by single driver](figures/q_single_driver_panel.png)

## Business Recommendations

| Priority | Target group | Customers | Churn | Lost revenue / month | Suggested action |
|---|---|---|---|---|---|
| 1 | New month-to-month customers (first 6 months) | 1,413 | 55% | ~$50K | Onboarding call, early rewards, discount for switching to an annual contract |
| 2 | Month-to-month + internet + no add-ons | 670 | 54% | ~$22K | Free trial of online security or tech support |
| 3 | Electronic check payers | 2,365 | 45% | ~$84K | Encourage a switch to automatic payment |
| 4 | Fiber optic customers | 3,096 | 42% | ~$114K | Investigate the cause (price or service quality?) before offering discounts |

*The groups overlap, so the rows should not be added up.* Each action should first be tested on a random part of the group (A/B test).

## Limitations

- The results show **correlation, not causation**. For example, loyal customers may simply choose longer contracts.
- Drivers overlap (contract, payment method, billing, internet type), so their separate effects can't be fully measured.
- There are no dates or reasons for leaving, so no trends over time and no explanation for the fiber churn gap.
- Revenue at risk is an estimate based on each customer's last monthly charge.

## Files

| File | Content |
|---|---|
| [01_data_cleaning.ipynb](01_data_cleaning.ipynb) | Data quality checks and cleaning |
| [02_churn_analysis.ipynb](02_churn_analysis.ipynb) | Business questions, revenue at risk, recommendations |
| [figures/](figures/) | Charts saved by the analysis |

**To run:** open `01_data_cleaning.ipynb` first (it downloads the data with `kagglehub` and saves `telco_clean.csv`), then run `02_churn_analysis.ipynb`.
