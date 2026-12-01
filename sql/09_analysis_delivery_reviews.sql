/* =============================================================================
   Script 09 : Delivery performance and customer satisfaction
   -----------------------------------------------------------------------------
   Q11  Delivery KPIs: actual vs promised delivery time
   Q12  Delivery performance by customer state
   Q13  Late vs on-time deliveries: impact on review score
   Q14  Delay buckets vs review score (how much does each day late cost?)
   Q15  Monthly late-delivery rate and review score
   Scope: delivered orders (status 'delivered' with a delivery timestamp).
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE OlistEcommerce;
GO

/* ---------------------------------------------------------------------------
   Q11. Delivery KPIs
   Techniques: PERCENTILE_CONT (median) as a window function + DISTINCT
--------------------------------------------------------------------------- */
WITH d AS (
    SELECT delivery_days, estimated_days, delay_days, is_late
    FROM rpt.vw_order_summary
    WHERE is_delivered = 1
)
SELECT DISTINCT
    COUNT(*)                          OVER ()                                         AS delivered_orders,
    CAST(AVG(delivery_days)           OVER () AS DECIMAL(5,1))                        AS avg_delivery_days,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days) OVER () AS DECIMAL(5,1)) AS median_delivery_days,
    CAST(PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delivery_days) OVER () AS DECIMAL(5,1)) AS p90_delivery_days,
    CAST(AVG(1.0 * estimated_days)    OVER () AS DECIMAL(5,1))                        AS avg_promised_days,
    CAST(AVG(-1.0 * delay_days)       OVER () AS DECIMAL(5,1))                        AS avg_days_before_promise,
    CAST(100.0 * AVG(1.0 * is_late)   OVER () AS DECIMAL(5,2))                        AS late_pct
FROM d;
GO

/* ---------------------------------------------------------------------------
   Q12. Delivery performance by customer state
   Techniques: GROUP BY + HAVING, median per group via PERCENTILE_CONT
--------------------------------------------------------------------------- */
WITH d AS (
    SELECT customer_state, delivery_days, estimated_days, is_late, review_score, freight_value, product_revenue
    FROM rpt.vw_order_summary
    WHERE is_delivered = 1
),
medians AS (
    SELECT DISTINCT customer_state,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days)
               OVER (PARTITION BY customer_state) AS median_delivery_days
    FROM d
)
SELECT
    d.customer_state,
    COUNT(*)                                                         AS delivered_orders,
    CAST(AVG(d.delivery_days) AS DECIMAL(5,1))                       AS avg_delivery_days,
    CAST(MAX(m.median_delivery_days) AS DECIMAL(5,1))                AS median_delivery_days,
    CAST(AVG(1.0 * d.estimated_days) AS DECIMAL(5,1))                AS avg_promised_days,
    CAST(100.0 * AVG(1.0 * d.is_late) AS DECIMAL(5,2))               AS late_pct,
    CAST(AVG(1.0 * d.review_score) AS DECIMAL(4,2))                  AS avg_review_score,
    CAST(100.0 * SUM(d.freight_value) / NULLIF(SUM(d.product_revenue), 0) AS DECIMAL(5,2)) AS freight_to_revenue_pct
FROM d
JOIN medians m ON m.customer_state = d.customer_state
GROUP BY d.customer_state
HAVING COUNT(*) >= 30
ORDER BY avg_delivery_days DESC;
GO

/* ---------------------------------------------------------------------------
   Q13. Late vs on-time: impact on review score
   Techniques: grouped comparison, score distribution with conditional sums
--------------------------------------------------------------------------- */
SELECT
    CASE is_late WHEN 1 THEN 'Late' ELSE 'On time / early' END                AS delivery_outcome,
    COUNT(*)                                                                  AS orders_with_review,
    CAST(AVG(1.0 * review_score) AS DECIMAL(4,2))                             AS avg_review_score,
    CAST(100.0 * SUM(CASE WHEN review_score <= 2 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS low_score_1_2_pct,
    CAST(100.0 * SUM(CASE WHEN review_score = 5  THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS five_star_pct
FROM rpt.vw_order_summary
WHERE is_delivered = 1
  AND review_score IS NOT NULL
GROUP BY is_late
ORDER BY is_late;
GO

/* ---------------------------------------------------------------------------
   Q14. Delay buckets vs review score
   delay_days = delivery date - promised date (negative = early)
   Techniques: CASE bucketing with an explicit sort key
--------------------------------------------------------------------------- */
WITH b AS (
    SELECT review_score,
           CASE WHEN delay_days <= -15 THEN '01. 15+ days early'
                WHEN delay_days <= -8  THEN '02. 8-14 days early'
                WHEN delay_days <= -1  THEN '03. 1-7 days early'
                WHEN delay_days =  0   THEN '04. on the promised day'
                WHEN delay_days <=  3  THEN '05. 1-3 days late'
                WHEN delay_days <=  7  THEN '06. 4-7 days late'
                WHEN delay_days <= 14  THEN '07. 8-14 days late'
                ELSE                        '08. 15+ days late' END AS delay_bucket
    FROM rpt.vw_order_summary
    WHERE is_delivered = 1
      AND review_score IS NOT NULL
)
SELECT delay_bucket,
       COUNT(*)                                                                  AS orders,
       CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))            AS orders_pct,
       CAST(AVG(1.0 * review_score) AS DECIMAL(4,2))                             AS avg_review_score,
       CAST(100.0 * SUM(CASE WHEN review_score <= 2 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS low_score_1_2_pct
FROM b
GROUP BY delay_bucket
ORDER BY delay_bucket;
GO

/* ---------------------------------------------------------------------------
   Q15. Monthly late-delivery rate and average review (2017-01 .. 2018-08)
   Techniques: monthly trend of two KPIs side by side
--------------------------------------------------------------------------- */
SELECT
    CONVERT(CHAR(7), purchase_month, 120)                 AS purchase_month,
    COUNT(*)                                              AS delivered_orders,
    CAST(AVG(delivery_days) AS DECIMAL(5,1))              AS avg_delivery_days,
    CAST(100.0 * AVG(1.0 * is_late) AS DECIMAL(5,2))      AS late_pct,
    CAST(AVG(1.0 * review_score) AS DECIMAL(4,2))         AS avg_review_score
FROM rpt.vw_order_summary
WHERE is_delivered = 1
  AND purchase_month BETWEEN '2017-01-01' AND '2018-08-01'
GROUP BY purchase_month
ORDER BY purchase_month;
GO
