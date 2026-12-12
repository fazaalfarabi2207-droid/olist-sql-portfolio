# Brazilian E-Commerce Analysis with SQL Server (Olist)

End-to-end SQL project on ~100,000 real, anonymized orders from **Olist**, a Brazilian e-commerce marketplace that connects small sellers to large online channels (2016–2018).
The project covers the full analyst workflow in **T-SQL / SQL Server**: raw CSV import, data cleaning, a relational model with keys and constraints, documented data quality checks, reusable reporting views, and 20 business questions answered with SQL.

**Author:** Faza Al-Farabi, Statistics, Universitas Syiah Kuala, fazaalfarabi2207@gmail.com, www.linkedin.com/in/faza-al-farabi-4537a4393

**Tools:** Microsoft SQL Server 2017+ · SQL Server Management Studio (SSMS) · T-SQL · Apache ECharts (dashboard)

---

## Interactive dashboard

**[Open the live dashboard →](https://fazaalfarabi2207-droid.github.io/olist-sql-portfolio/)**

[![Olist dashboard](images/dashboard/dashboard_sales.png)](https://fazaalfarabi2207-droid.github.io/olist-sql-portfolio/)

Three pages built on the project's reporting views: **Sales overview** (revenue trend, revenue by state, top categories, payment methods), **Delivery & reviews** (review score by delivery timing, star-rating mix, late-delivery rate by month, service level by state) and **Customers & sellers** (RFM segments, seller concentration, supply vs demand by state, category 80/20 curve). Filter by period and customer state (or click a state on the map), switch any card between chart and table, and use light or dark mode. Every card subtitle is recalculated for the current filter.

<details>
<summary>More screenshots</summary>

![Delivery & reviews](images/dashboard/dashboard_delivery.png)

![Customers & sellers](images/dashboard/dashboard_customers.png)

![Dark mode](images/dashboard/dashboard_sales_dark.png)

</details>

The dashboard is a static page in [`docs/`](docs/index.html) (HTML, CSS and [Apache ECharts](https://echarts.apache.org/)), published with GitHub Pages. Its data file holds pre-aggregated tables built with the same definitions as the reporting views in `sql/06`, so every headline number matches the SQL analysis.

## Business questions

| Area | Questions answered |
|---|---|
| Sales | How fast is the business growing? Which months peak? Which categories drive revenue? When do customers buy? |
| Customers | Where are customers? How many come back? Which RFM segments hold the revenue? How do monthly cohorts retain? |
| Delivery & satisfaction | How long does delivery take vs. the promise? Which states are underserved? How much does a late delivery hurt the review score? |
| Sellers & payments | How concentrated is revenue among sellers? Where is supply vs. demand? How do customers pay, and how do installments relate to basket size? |

## Key findings

> All figures come from the queries in `sql/07`–`sql/10`. Revenue = product price (excluding freight) of valid sales (orders not canceled/unavailable). Currency: BRL.

**1. The business more than doubled in a year.**
Valid orders: **98,199** from **94,983** customers, product revenue **BRL 13.49M**.
January–August 2018 revenue was **+138%** vs. the same months of 2017 (BRL 3.08M → 7.34M), driven by order volume (+137%), while the average order stayed flat (~BRL 137).
Revenue peaked in **November 2017 (Black Friday, BRL 1.00M, +52% MoM)**, then plateaued in 2018 and slipped **14.5%** from May to August 2018.

![Monthly revenue](images/monthly_revenue.png)

**2. Late delivery is the strongest driver of bad reviews.**
Orders arrive on average in **12.6 days** (median 10.2) against a promise of **24.4 days**, so most arrive early, yet **6.8%** still arrive late.
Late orders average **2.27 stars vs. 4.29** for on-time ones, and **62%** of late orders get a 1–2 star review (vs. 9%). Being only 4–7 days late already drops the average to 2.10.
The late rate jumped to **12.4% in November 2017** (Black Friday) and to **14.1% and 19.0% in February and March 2018**, when the average review fell to 3.81. It was back to 1.2% by June 2018.

![Delay vs review](images/delay_vs_review.png)

**3. Supply sits in São Paulo; the north and northeast wait longer and pay more freight.**
São Paulo sellers make **64%** of all sales but SP customers make only **38%** of purchases. Customers in SP get orders in **8.8 days**; in Roraima (RR) it takes **29.4 days**, and freight equals up to **28.6%** of the product value (vs. 13.8% in SP).
Large markets also have service gaps: Rio de Janeiro (13% of revenue) has a **12.1%** late rate, and Alagoas (AL) **21.4%**.

![Delivery by state](images/delivery_by_state.png)

**4. Almost every customer buys once.**
Only **3.0%** of customers ever placed a second order, and repeat customers bring just **5.6%** of revenue. Month-1 retention is **below 1%** in every cohort.
RFM segmentation shows where the value is: *New high-value* (15.5% of customers, 29.2% of revenue) and *At risk – high value* (14.8% of customers, 28.9% of revenue).

![RFM segments](images/rfm_segments.png)

**5. Revenue is concentrated in a few categories and sellers.**
**18 of 74 categories** (24%) produce 80% of revenue; the top three are health & beauty (9.3%), watches & gifts (8.9%) and bed/bath/table (7.7%).
The top **1% of sellers (31)** generate **26%** of revenue and the top 20% generate **83%**.

![Top categories](images/top_categories.png)

**6. Installments enable bigger baskets.**
Credit card pays **78.5%** of the value (boleto 18.0%). Two-thirds of card orders use installments, and orders paid in 10+ installments average **BRL 411** vs. **BRL 101** for single payments.

## Recommendations

1. **Protect the delivery promise before peak season.** Plan carrier capacity from November to March, and monitor the late rate weekly, since every late day costs review points. Start with Rio de Janeiro (high volume, 12% late) and the northeast routes (AL, MA, SE, CE).
2. **Build a second-purchase program.** With 97% one-time buyers, a post-delivery campaign aimed at the *New high-value* and *At risk – high value* segments (~30% of customers, ~58% of revenue) has the largest upside.
3. **Recruit sellers outside São Paulo**, especially in the northeast, to cut freight cost and delivery time for underserved states.
4. **Focus category management on the 18 core categories**, and investigate low-satisfaction categories such as office furniture (average review 3.62).
5. **Keep installment offers for high-ticket categories**, where they are linked to baskets 4× larger.

These are descriptive findings. For example, late delivery and low reviews are strongly associated, but this analysis does not prove causation.

---

## Data model

Nine CSV files are loaded into a staging layer, cleaned into eight related tables plus one geolocation lookup, and exposed through three reporting views.

```mermaid
erDiagram
    CUSTOMERS ||--|| ORDERS : "places"
    ORDERS ||--o{ ORDER_ITEMS : "contains"
    ORDERS ||--o{ ORDER_PAYMENTS : "paid by"
    ORDERS ||--o{ ORDER_REVIEWS : "reviewed in"
    PRODUCTS ||--o{ ORDER_ITEMS : "sold as"
    SELLERS ||--o{ ORDER_ITEMS : "ships"
    PRODUCT_CATEGORY_TRANSLATION |o--o{ PRODUCTS : "names"
    GEOLOCATION_ZIP |o--o{ CUSTOMERS : "locates by zip"
    GEOLOCATION_ZIP |o--o{ SELLERS : "locates by zip"

    CUSTOMERS {
        char customer_id PK
        char customer_unique_id
        char zip_code_prefix
        char state
    }
    ORDERS {
        char order_id PK
        char customer_id FK
        varchar order_status
        datetime2 order_purchase_ts
        datetime2 order_delivered_customer_ts
        date order_estimated_delivery_date
    }
    ORDER_ITEMS {
        char order_id PK
        tinyint order_item_id PK
        char product_id FK
        char seller_id FK
        decimal price
        decimal freight_value
    }
    ORDER_PAYMENTS {
        char order_id PK
        tinyint payment_sequential PK
        varchar payment_type
        tinyint payment_installments
        decimal payment_value
    }
    ORDER_REVIEWS {
        char review_id PK
        char order_id PK
        tinyint review_score
    }
    PRODUCTS {
        char product_id PK
        nvarchar category_name_pt FK
    }
    SELLERS {
        char seller_id PK
        char zip_code_prefix
        char state
    }
    PRODUCT_CATEGORY_TRANSLATION {
        nvarchar category_name_pt PK
        nvarchar category_name_en
    }
    GEOLOCATION_ZIP {
        char zip_code_prefix PK
        decimal latitude
        decimal longitude
    }
```

The geolocation lookup is joined on zip prefix without a foreign key, because 158 customer zip prefixes have no coordinates. Full column descriptions are in [`docs/data_dictionary.md`](docs/data_dictionary.md).

## Pipeline

| Step | Script | What it does |
|---|---|---|
| 0 | `00_create_database.sql` | Version check (SQL Server 2017+), database `OlistEcommerce`, schemas `stg` / `olist` / `rpt` |
| 1 | `01_create_staging_tables.sql` | Text-only staging tables that mirror each CSV |
| 2 | `02_load_staging.sql` | `BULK INSERT` of all 9 files (RFC-4180 CSV, UTF-8) with a row-count check per file |
| 3 | `03_create_clean_tables.sql` | Typed tables with primary keys, foreign keys, CHECK constraints and indexes |
| 4 | `04_transform_load.sql` | Cleaning + type conversion in one transaction (7 documented rules) |
| 5 | `05_data_quality_checks.sql` | Load reconciliation, 23 data quality findings, monthly coverage |
| 6 | `06_create_views.sql` | `vw_order_summary`, `vw_order_items_enriched`, `vw_customer_summary` |
| 7–10 | `07`–`10_analysis_*.sql` | 20 business questions (sales, customers, delivery, sellers, payments) |

## Data quality highlights

All 9 files reconcile 100% between staging and clean tables, with zero type-conversion failures. Issues found and handled include:

- `review_id` is **not unique**: 789 IDs are reused across orders, so the key is `(review_id, order_id)`. 547 orders have two or more reviews, and the latest is used.
- **261,831 exact duplicate** geolocation rows and 42 points outside Brazil were removed. The data was reduced to one coordinate per zip prefix.
- 2 categories were missing from the translation file, and 610 products have no category.
- Timeline anomalies were detected: 8 orders are "delivered" without a delivery date, and 23 orders were delivered before carrier pickup.
- Messy seller cities (for example `"vendas@creditparts.com.br"` and `"sp / sp"`) were cleaned with a documented rule. The raw value is kept.

Full report: [`docs/data_quality_report.md`](docs/data_quality_report.md)

## SQL techniques demonstrated

| Technique | Where |
|---|---|
| Staging → clean ELT, `BULK INSERT`, dynamic SQL, `TRY…CATCH`, transactions | 02, 04 |
| Data types, PK / FK / UNIQUE / CHECK constraints, covering indexes | 03 |
| `TRY_CONVERT`, `TRANSLATE`, string cleaning, correlated `VALUES` subquery to find the first separator | 04 |
| Avoiding join fan-out by pre-aggregating child tables | 06 |
| CTEs, `CASE` bucketing, conditional aggregation (pivot) | 07–10 |
| Window functions: `LAG`, running totals, moving averages, `RANK`, `DENSE_RANK`, `ROW_NUMBER`, `NTILE` | 07, 08, 10 |
| `PERCENTILE_CONT` (median, p90) | 09 |
| Pareto / cumulative share, cohort retention, RFM segmentation | 07, 08, 10 |
| `FULL OUTER JOIN` to compare supply and demand | 10 |

## Repository structure

```
olist-sql-portfolio/
├── README.md
├── HOW_TO_RUN.md              step-by-step guide (Bahasa Indonesia)
├── sql/                       00 → 10, run in order
├── docs/
│   ├── index.html             interactive dashboard (GitHub Pages)
│   ├── assets/                dashboard code, styles and pre-aggregated data
│   ├── preview.png            link-preview image
│   ├── data_dictionary.md
│   └── data_quality_report.md
├── images/                    charts used in this README (dashboard/ = dashboard screenshots)
└── data/README.md             where to download the CSV files (not committed)
```

## How to run

1. Download the dataset from Kaggle: [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce).
2. Copy the 9 CSV files to `C:\olist_data\`, or edit `@DataPath` in `sql/02_load_staging.sql`.
3. Open each script in SSMS and run it in order from `00` to `10`.

Detailed instructions, expected results at each step and troubleshooting are in [`HOW_TO_RUN.md`](HOW_TO_RUN.md).

## Dataset & license

Data: *Brazilian E-Commerce Public Dataset by Olist*, published on Kaggle under **CC BY-NC-SA 4.0**. Olist anonymized the data; company and partner names in the reviews were replaced. The CSV files are not included in this repository.
