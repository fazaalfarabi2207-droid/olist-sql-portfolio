/* =============================================================================
   Script 07 : Sales analysis
   -----------------------------------------------------------------------------
   Q1  Business KPIs at a glance
   Q2  Monthly revenue trend, MoM growth, running total, 3-month moving average
   Q3  Year-over-year: Jan-Aug 2017 vs Jan-Aug 2018
   Q4  Top 15 product categories by revenue
   Q5  Pareto: how many categories make 80% of revenue?
   Q6  When do customers buy? Day of week x time of day
   Scope: valid sales (see script 06). Trend queries use 2017-01 .. 2018-08,
   the 20 complete months in the data. Currency: Brazilian real (BRL).
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE OlistEcommerce;
GO

/* ---------------------------------------------------------------------------
   Q1. Business KPIs at a glance
   Techniques: aggregation over a pre-aggregated order view (no fan-out)
--------------------------------------------------------------------------- */
SELECT
    COUNT(*)                                              AS orders,
    COUNT(DISTINCT customer_unique_id)                    AS customers,
    SUM(product_revenue)                                  AS product_revenue,
    SUM(freight_value)                                    AS freight_revenue,
    SUM(order_value)                                      AS order_value_total,
    CAST(SUM(product_revenue) / COUNT(*) AS DECIMAL(10,2)) AS avg_order_revenue,
    CAST(AVG(1.0 * item_count) AS DECIMAL(5,2))           AS avg_items_per_order,
    CAST(AVG(1.0 * review_score) AS DECIMAL(4,2))         AS avg_review_score,
    CAST(AVG(delivery_days) AS DECIMAL(5,1))              AS avg_delivery_days,
    CAST(100.0 * AVG(1.0 * is_late) AS DECIMAL(5,2))      AS late_delivery_pct,
    MIN(purchase_date)                                    AS first_purchase,
    MAX(purchase_date)                                    AS last_purchase
FROM rpt.vw_order_summary
WHERE is_valid_sale = 1;
GO

/* ---------------------------------------------------------------------------
   Q2. Monthly revenue trend (2017-01 .. 2018-08)
   Techniques: CTE, LAG, running SUM() OVER, moving AVG() OVER (window frame)
--------------------------------------------------------------------------- */
WITH monthly AS (
    SELECT purchase_month,
           COUNT(*)                           AS orders,
           COUNT(DISTINCT customer_unique_id) AS customers,
           SUM(product_revenue)               AS revenue
    FROM rpt.vw_order_summary
    WHERE is_valid_sale = 1
      AND purchase_month BETWEEN '2017-01-01' AND '2018-08-01'
    GROUP BY purchase_month
)
SELECT
    CONVERT(CHAR(7), purchase_month, 120)                          AS [month],
    orders,
    customers,
    revenue,
    CAST(revenue / orders AS DECIMAL(10,2))                        AS avg_order_revenue,
    LAG(revenue) OVER (ORDER BY purchase_month)                    AS prev_month_revenue,
    CAST(100.0 * (revenue - LAG(revenue) OVER (ORDER BY purchase_month))
         / NULLIF(LAG(revenue) OVER (ORDER BY purchase_month), 0) AS DECIMAL(7,2)) AS mom_growth_pct,
    SUM(revenue) OVER (ORDER BY purchase_month ROWS UNBOUNDED PRECEDING)          AS running_revenue,
    CAST(AVG(revenue) OVER (ORDER BY purchase_month
                            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS DECIMAL(12,2)) AS moving_avg_3m
FROM monthly
ORDER BY purchase_month;
GO

/* ---------------------------------------------------------------------------
   Q3. Year-over-year: January-August 2017 vs January-August 2018
   Techniques: conditional aggregation (pivot years into columns)
--------------------------------------------------------------------------- */
WITH yearly AS (
    SELECT YEAR(purchase_month)               AS yr,
           COUNT(*)                           AS orders,
           COUNT(DISTINCT customer_unique_id) AS customers,
           SUM(product_revenue)               AS revenue
    FROM rpt.vw_order_summary
    WHERE is_valid_sale = 1
      AND MONTH(purchase_month) BETWEEN 1 AND 8
      AND YEAR(purchase_month) IN (2017, 2018)
    GROUP BY YEAR(purchase_month)
),
pivoted AS (
    SELECT
        SUM(CASE WHEN yr = 2017 THEN orders    END) AS orders_2017,
        SUM(CASE WHEN yr = 2018 THEN orders    END) AS orders_2018,
        SUM(CASE WHEN yr = 2017 THEN customers END) AS customers_2017,
        SUM(CASE WHEN yr = 2018 THEN customers END) AS customers_2018,
        SUM(CASE WHEN yr = 2017 THEN revenue   END) AS revenue_2017,
        SUM(CASE WHEN yr = 2018 THEN revenue   END) AS revenue_2018
    FROM yearly
)
SELECT
    orders_2017, orders_2018,
    CAST(100.0 * (orders_2018 - orders_2017) / orders_2017 AS DECIMAL(7,2))          AS orders_growth_pct,
    customers_2017, customers_2018,
    CAST(100.0 * (customers_2018 - customers_2017) / customers_2017 AS DECIMAL(7,2)) AS customers_growth_pct,
    revenue_2017, revenue_2018,
    CAST(100.0 * (revenue_2018 - revenue_2017) / revenue_2017 AS DECIMAL(7,2))       AS revenue_growth_pct,
    CAST(revenue_2017 / orders_2017 AS DECIMAL(10,2))                                AS aov_2017,
    CAST(revenue_2018 / orders_2018 AS DECIMAL(10,2))                                AS aov_2018
FROM pivoted;
GO

/* ---------------------------------------------------------------------------
   Q4. Top 15 product categories by revenue
   Techniques: RANK(), share of total with SUM() OVER (), DISTINCT order grain
               for the review average (one review per order, not per item)
--------------------------------------------------------------------------- */
WITH cat AS (
    SELECT category,
           COUNT(DISTINCT order_id) AS orders,
           COUNT(*)                 AS items_sold,
           SUM(price)               AS revenue,
           AVG(price)               AS avg_item_price
    FROM rpt.vw_order_items_enriched
    WHERE is_valid_sale = 1
    GROUP BY category
),
cat_reviews AS (
    SELECT category, AVG(1.0 * review_score) AS avg_review_score
    FROM (SELECT DISTINCT category, order_id, review_score
          FROM rpt.vw_order_items_enriched
          WHERE is_valid_sale = 1) d
    GROUP BY category
)
SELECT TOP (15)
    RANK() OVER (ORDER BY c.revenue DESC)                          AS revenue_rank,
    c.category,
    c.orders,
    c.items_sold,
    c.revenue,
    CAST(100.0 * c.revenue / SUM(c.revenue) OVER () AS DECIMAL(5,2)) AS revenue_share_pct,
    CAST(c.avg_item_price AS DECIMAL(10,2))                        AS avg_item_price,
    CAST(r.avg_review_score AS DECIMAL(4,2))                       AS avg_review_score
FROM cat c
JOIN cat_reviews r ON r.category = c.category
ORDER BY c.revenue DESC;
GO

/* ---------------------------------------------------------------------------
   Q5. Pareto (80/20) of product categories
   Techniques: cumulative SUM() OVER (ORDER BY ...), COUNT() OVER ()
--------------------------------------------------------------------------- */
WITH cat AS (
    SELECT category, SUM(price) AS revenue
    FROM rpt.vw_order_items_enriched
    WHERE is_valid_sale = 1
    GROUP BY category
),
ranked AS (
    SELECT category,
           revenue,
           ROW_NUMBER() OVER (ORDER BY revenue DESC, category)                         AS rn,
           SUM(revenue) OVER (ORDER BY revenue DESC, category ROWS UNBOUNDED PRECEDING) AS cumulative_revenue,
           SUM(revenue) OVER ()                                                         AS total_revenue,
           COUNT(*)     OVER ()                                                         AS total_categories
    FROM cat
)
SELECT rn AS category_rank,
       category,
       revenue,
       CAST(100.0 * cumulative_revenue / total_revenue AS DECIMAL(5,2)) AS cumulative_share_pct,
       CASE WHEN cumulative_revenue - revenue < 0.80 * total_revenue
            THEN 'core 80%' ELSE 'long tail' END                        AS pareto_group
FROM ranked
ORDER BY rn;

/* Summary line of the Pareto analysis */
WITH cat AS (
    SELECT category, SUM(price) AS revenue
    FROM rpt.vw_order_items_enriched
    WHERE is_valid_sale = 1
    GROUP BY category
),
ranked AS (
    SELECT revenue,
           SUM(revenue) OVER (ORDER BY revenue DESC, category ROWS UNBOUNDED PRECEDING) AS cumulative_revenue,
           SUM(revenue) OVER () AS total_revenue,
           COUNT(*)     OVER () AS total_categories
    FROM cat
)
SELECT SUM(CASE WHEN cumulative_revenue - revenue < 0.80 * total_revenue THEN 1 ELSE 0 END) AS categories_for_80pct_revenue,
       MAX(total_categories)                                                                 AS total_categories,
       CAST(100.0 * SUM(CASE WHEN cumulative_revenue - revenue < 0.80 * total_revenue THEN 1 ELSE 0 END)
            / MAX(total_categories) AS DECIMAL(5,2))                                         AS pct_of_categories
FROM ranked;
GO

/* ---------------------------------------------------------------------------
   Q6. When do customers buy? Day of week x time of day
   Techniques: language-independent weekday (1900-01-01 was a Monday),
               CHOOSE(), pivot with conditional aggregation
--------------------------------------------------------------------------- */
WITH t AS (
    SELECT DATEDIFF(DAY, '19000101', purchase_date) % 7 AS dow,          -- 0 = Monday
           DATEPART(HOUR, order_purchase_ts)            AS hr,
           product_revenue
    FROM rpt.vw_order_summary
    WHERE is_valid_sale = 1
)
SELECT
    dow + 1                                                              AS day_number,
    CHOOSE(dow + 1, 'Monday', 'Tuesday', 'Wednesday', 'Thursday',
                    'Friday', 'Saturday', 'Sunday')                      AS day_of_week,
    SUM(CASE WHEN hr BETWEEN 0  AND 5  THEN 1 ELSE 0 END)                AS night_00_05,
    SUM(CASE WHEN hr BETWEEN 6  AND 11 THEN 1 ELSE 0 END)                AS morning_06_11,
    SUM(CASE WHEN hr BETWEEN 12 AND 17 THEN 1 ELSE 0 END)                AS afternoon_12_17,
    SUM(CASE WHEN hr BETWEEN 18 AND 23 THEN 1 ELSE 0 END)                AS evening_18_23,
    COUNT(*)                                                             AS total_orders,
    CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))       AS share_of_orders_pct,
    SUM(product_revenue)                                                 AS revenue
FROM t
GROUP BY dow
ORDER BY dow;
GO
