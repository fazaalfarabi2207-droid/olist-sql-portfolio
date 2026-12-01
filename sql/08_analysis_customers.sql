/* =============================================================================
   Script 08 : Customer analysis
   -----------------------------------------------------------------------------
   Q7   Customers and revenue by state
   Q8   Repeat purchase behaviour
   Q9   RFM segmentation (Recency, Frequency, Monetary)
   Q10  Monthly cohort retention
   A customer is identified by customer_unique_id (customer_id changes on
   every order). Scope: valid sales.
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE OlistEcommerce;
GO

/* ---------------------------------------------------------------------------
   Q7. Customers and revenue by state
   Techniques: GROUP BY, share of total, RANK()
--------------------------------------------------------------------------- */
SELECT
    RANK() OVER (ORDER BY SUM(product_revenue) DESC)                        AS revenue_rank,
    customer_state,
    COUNT(DISTINCT customer_unique_id)                                      AS customers,
    COUNT(*)                                                                AS orders,
    SUM(product_revenue)                                                    AS revenue,
    CAST(100.0 * SUM(product_revenue) / SUM(SUM(product_revenue)) OVER () AS DECIMAL(5,2)) AS revenue_share_pct,
    CAST(SUM(product_revenue) / COUNT(*) AS DECIMAL(10,2))                  AS avg_order_revenue,
    CAST(100.0 * SUM(freight_value) / NULLIF(SUM(product_revenue), 0) AS DECIMAL(5,2)) AS freight_to_revenue_pct
FROM rpt.vw_order_summary
WHERE is_valid_sale = 1
GROUP BY customer_state
ORDER BY revenue DESC;
GO

/* ---------------------------------------------------------------------------
   Q8. Repeat purchase behaviour
   Techniques: two-level aggregation, bucketing with CASE
--------------------------------------------------------------------------- */
WITH buckets AS (
    SELECT CASE WHEN orders = 1 THEN '1 order'
                WHEN orders = 2 THEN '2 orders'
                WHEN orders = 3 THEN '3 orders'
                ELSE '4+ orders' END AS order_bucket,
           CASE WHEN orders >= 4 THEN 4 ELSE orders END AS sort_key,
           product_revenue
    FROM rpt.vw_customer_summary
)
SELECT order_bucket,
       COUNT(*)                                                         AS customers,
       CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))   AS customers_pct,
       SUM(product_revenue)                                             AS revenue,
       CAST(100.0 * SUM(product_revenue) / SUM(SUM(product_revenue)) OVER () AS DECIMAL(5,2)) AS revenue_pct
FROM buckets
GROUP BY order_bucket, sort_key
ORDER BY sort_key;

/* Headline numbers */
SELECT COUNT(*)                                                         AS customers,
       SUM(CASE WHEN orders > 1 THEN 1 ELSE 0 END)                      AS repeat_customers,
       CAST(100.0 * SUM(CASE WHEN orders > 1 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS repeat_rate_pct,
       CAST(AVG(1.0 * orders) AS DECIMAL(5,3))                          AS avg_orders_per_customer,
       CAST(AVG(CASE WHEN orders > 1
                     THEN DATEDIFF(DAY, first_purchase_ts, last_purchase_ts) END * 1.0) AS DECIMAL(7,1))
                                                                         AS avg_days_first_to_last_order_repeaters
FROM rpt.vw_customer_summary;
GO

/* ---------------------------------------------------------------------------
   Q9. RFM segmentation
   - Recency  : days since last purchase, measured from the day after the last
                purchase in the data. Score 1-5 with NTILE (5 = most recent).
   - Frequency: number of orders. ~97% of customers bought once, so NTILE would
                split identical values at random; a rule-based score is used:
                1 order = 1, 2 = 3, 3+ = 5.
   - Monetary : product revenue, NTILE score 1-5 (5 = highest spend).
   Techniques: NTILE with deterministic tie-breaker, CASE segment rules
--------------------------------------------------------------------------- */
DECLARE @ref_date DATE = (SELECT DATEADD(DAY, 1, MAX(CAST(last_purchase_ts AS DATE)))
                          FROM rpt.vw_customer_summary);

WITH rfm_base AS (
    SELECT customer_unique_id,
           DATEDIFF(DAY, CAST(last_purchase_ts AS DATE), @ref_date) AS recency_days,
           orders                                                   AS frequency,
           product_revenue                                          AS monetary
    FROM rpt.vw_customer_summary
),
scored AS (
    SELECT *,
           NTILE(5) OVER (ORDER BY recency_days DESC, customer_unique_id) AS r_score,
           CASE WHEN frequency = 1 THEN 1 WHEN frequency = 2 THEN 3 ELSE 5 END AS f_score,
           NTILE(5) OVER (ORDER BY monetary, customer_unique_id)          AS m_score
    FROM rfm_base
),
segmented AS (
    SELECT *,
           CASE
               WHEN f_score >= 3 AND r_score >= 4                 THEN '1. Champions'
               WHEN f_score >= 3                                  THEN '2. Loyal (inactive lately)'
               WHEN r_score >= 4 AND m_score >= 4                 THEN '3. New high-value'
               WHEN r_score >= 4                                  THEN '4. New low-value'
               WHEN r_score = 3                                   THEN '5. Cooling down'
               WHEN m_score >= 4                                  THEN '6. At risk (high value)'
               ELSE                                                    '7. Hibernating'
           END AS segment
    FROM scored
)
SELECT segment,
       COUNT(*)                                                           AS customers,
       CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))     AS customers_pct,
       CAST(AVG(1.0 * recency_days) AS DECIMAL(7,1))                      AS avg_recency_days,
       CAST(AVG(1.0 * frequency) AS DECIMAL(5,2))                         AS avg_orders,
       CAST(AVG(monetary) AS DECIMAL(10,2))                               AS avg_revenue,
       SUM(monetary)                                                      AS total_revenue,
       CAST(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER () AS DECIMAL(5,2)) AS revenue_pct
FROM segmented
GROUP BY segment
ORDER BY segment;
GO

/* ---------------------------------------------------------------------------
   Q10. Monthly cohort retention
   Cohort = month of a customer's first purchase (2017-01 .. 2018-08).
   Retention month k = % of the cohort that bought again k months later.
   Techniques: cohort CTE, DATEDIFF(MONTH), pivot with conditional aggregation
--------------------------------------------------------------------------- */
WITH orders_v AS (
    SELECT customer_unique_id, purchase_month
    FROM rpt.vw_order_summary
    WHERE is_valid_sale = 1
),
first_month AS (
    SELECT customer_unique_id, MIN(purchase_month) AS cohort_month
    FROM orders_v
    GROUP BY customer_unique_id
),
activity AS (
    SELECT DISTINCT f.cohort_month,
           o.customer_unique_id,
           DATEDIFF(MONTH, f.cohort_month, o.purchase_month) AS month_number
    FROM orders_v o
    JOIN first_month f ON f.customer_unique_id = o.customer_unique_id
),
cohort AS (
    SELECT cohort_month,
           COUNT(DISTINCT CASE WHEN month_number = 0 THEN customer_unique_id END) AS cohort_size,
           COUNT(DISTINCT CASE WHEN month_number = 1 THEN customer_unique_id END) AS m1,
           COUNT(DISTINCT CASE WHEN month_number = 2 THEN customer_unique_id END) AS m2,
           COUNT(DISTINCT CASE WHEN month_number = 3 THEN customer_unique_id END) AS m3,
           COUNT(DISTINCT CASE WHEN month_number = 6 THEN customer_unique_id END) AS m6,
           COUNT(DISTINCT CASE WHEN month_number BETWEEN 1 AND 12 THEN customer_unique_id END) AS any_m1_m12
    FROM activity
    GROUP BY cohort_month
)
, observed AS (
    -- months of follow-up available up to the last complete month (2018-08);
    -- a retention cell is shown as NULL when it cannot be observed yet
    SELECT *, DATEDIFF(MONTH, cohort_month, '2018-08-01') AS months_observed
    FROM cohort
    WHERE cohort_month BETWEEN '2017-01-01' AND '2018-08-01'
)
SELECT CONVERT(CHAR(7), cohort_month, 120)                                                      AS cohort,
       months_observed,
       cohort_size,
       CASE WHEN months_observed >= 1  THEN CAST(100.0 * m1 / cohort_size AS DECIMAL(5,2)) END AS retention_m1_pct,
       CASE WHEN months_observed >= 2  THEN CAST(100.0 * m2 / cohort_size AS DECIMAL(5,2)) END AS retention_m2_pct,
       CASE WHEN months_observed >= 3  THEN CAST(100.0 * m3 / cohort_size AS DECIMAL(5,2)) END AS retention_m3_pct,
       CASE WHEN months_observed >= 6  THEN CAST(100.0 * m6 / cohort_size AS DECIMAL(5,2)) END AS retention_m6_pct,
       CASE WHEN months_observed >= 12 THEN CAST(100.0 * any_m1_m12 / cohort_size AS DECIMAL(5,2)) END AS returned_within_12m_pct
FROM observed
ORDER BY cohort_month;
GO
