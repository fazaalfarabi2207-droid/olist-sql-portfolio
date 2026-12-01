/* =============================================================================
   Script 10 : Seller and payment analysis
   -----------------------------------------------------------------------------
   Q16  Top 10 sellers by revenue, with service quality
   Q17  Seller revenue concentration (top 1% / 5% / 10% / 20% of sellers)
   Q18  Sellers by state: where the supply is vs where the demand is
   Q19  Payment methods
   Q20  Credit-card installments vs order value
   Scope: valid sales.
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE OlistEcommerce;
GO

/* ---------------------------------------------------------------------------
   Q16. Top 10 sellers by revenue
   Late % and review are measured per order (DISTINCT seller-order pairs), so
   an order with 3 items from one seller is counted once.
   Techniques: two CTE grains joined, DENSE_RANK()
--------------------------------------------------------------------------- */
WITH seller_items AS (
    SELECT seller_id, seller_state,
           COUNT(*)                 AS items_sold,
           COUNT(DISTINCT order_id) AS orders,
           COUNT(DISTINCT category) AS categories,
           SUM(price)               AS revenue
    FROM rpt.vw_order_items_enriched
    WHERE is_valid_sale = 1
    GROUP BY seller_id, seller_state
),
seller_orders AS (
    SELECT seller_id,
           AVG(1.0 * is_late)      AS late_rate,
           AVG(1.0 * review_score) AS avg_review_score
    FROM (SELECT DISTINCT seller_id, order_id, is_late, review_score
          FROM rpt.vw_order_items_enriched
          WHERE is_valid_sale = 1) d
    GROUP BY seller_id
)
SELECT TOP (10)
    DENSE_RANK() OVER (ORDER BY i.revenue DESC)                     AS revenue_rank,
    i.seller_id,
    i.seller_state,
    i.orders,
    i.items_sold,
    i.revenue,
    CAST(100.0 * i.revenue / SUM(i.revenue) OVER () AS DECIMAL(5,2)) AS revenue_share_pct,
    i.categories,
    CAST(100.0 * o.late_rate AS DECIMAL(5,2))                       AS late_pct,
    CAST(o.avg_review_score AS DECIMAL(4,2))                        AS avg_review_score
FROM seller_items i
JOIN seller_orders o ON o.seller_id = i.seller_id
ORDER BY i.revenue DESC;
GO

/* ---------------------------------------------------------------------------
   Q17. Seller revenue concentration
   Techniques: ROW_NUMBER() / COUNT() OVER () to build percentiles,
               cumulative share at fixed thresholds
--------------------------------------------------------------------------- */
WITH seller_rev AS (
    SELECT seller_id, SUM(price) AS revenue
    FROM rpt.vw_order_items_enriched
    WHERE is_valid_sale = 1
    GROUP BY seller_id
),
ranked AS (
    SELECT seller_id, revenue,
           ROW_NUMBER() OVER (ORDER BY revenue DESC, seller_id) AS rn,
           COUNT(*)     OVER ()                                 AS n_sellers,
           SUM(revenue) OVER ()                                 AS total_revenue
    FROM seller_rev
),
thresholds AS (
    SELECT pct FROM (VALUES (1), (5), (10), (20), (50)) AS v(pct)
)
SELECT
    CONCAT('Top ', t.pct, '% of sellers')                                    AS seller_group,
    COUNT(r.seller_id)                                                       AS sellers,
    SUM(r.revenue)                                                           AS revenue,
    CAST(100.0 * SUM(r.revenue) / MAX(r.total_revenue) AS DECIMAL(5,2))      AS revenue_share_pct
FROM thresholds t
JOIN ranked r ON r.rn <= CEILING(r.n_sellers * t.pct / 100.0)
GROUP BY t.pct
ORDER BY t.pct;
GO

/* ---------------------------------------------------------------------------
   Q18. Supply vs demand by state
   Share of sellers' revenue (where goods ship FROM) vs share of customers'
   revenue (where goods ship TO).
   Techniques: two aggregations combined with FULL OUTER JOIN
--------------------------------------------------------------------------- */
WITH supply AS (
    SELECT seller_state AS state,
           COUNT(DISTINCT seller_id) AS sellers,
           SUM(price)                AS revenue_sold
    FROM rpt.vw_order_items_enriched
    WHERE is_valid_sale = 1
    GROUP BY seller_state
),
demand AS (
    SELECT customer_state AS state,
           COUNT(DISTINCT customer_unique_id) AS customers,
           SUM(price)                         AS revenue_bought
    FROM rpt.vw_order_items_enriched
    WHERE is_valid_sale = 1
    GROUP BY customer_state
)
SELECT
    COALESCE(s.state, d.state)                                                        AS state,
    COALESCE(s.sellers, 0)                                                            AS sellers,
    COALESCE(d.customers, 0)                                                          AS customers,
    CAST(100.0 * COALESCE(s.revenue_sold, 0)   / SUM(s.revenue_sold)   OVER () AS DECIMAL(5,2)) AS share_of_sales_pct,
    CAST(100.0 * COALESCE(d.revenue_bought, 0) / SUM(d.revenue_bought) OVER () AS DECIMAL(5,2)) AS share_of_purchases_pct
FROM supply s
FULL OUTER JOIN demand d ON d.state = s.state
ORDER BY share_of_purchases_pct DESC;
GO

/* ---------------------------------------------------------------------------
   Q19. Payment methods
   Payment rows are joined to valid-sale orders. One order can use more than
   one method (e.g. credit card + voucher), so "orders" counts orders that
   used the method at least once.
--------------------------------------------------------------------------- */
SELECT
    p.payment_type,
    COUNT(*)                                                               AS payment_rows,
    COUNT(DISTINCT p.order_id)                                             AS orders,
    SUM(p.payment_value)                                                   AS payment_value,
    CAST(100.0 * SUM(p.payment_value) / SUM(SUM(p.payment_value)) OVER () AS DECIMAL(5,2)) AS value_share_pct,
    CAST(AVG(p.payment_value) AS DECIMAL(10,2))                            AS avg_payment_value,
    CAST(AVG(1.0 * p.payment_installments) AS DECIMAL(5,2))                AS avg_installments
FROM olist.order_payments p
JOIN rpt.vw_order_summary o ON o.order_id = p.order_id
WHERE o.is_valid_sale = 1
GROUP BY p.payment_type
ORDER BY payment_value DESC;
GO

/* ---------------------------------------------------------------------------
   Q20. Credit-card installments vs order value
   Orders whose main payment type is credit card.
--------------------------------------------------------------------------- */
WITH cc AS (
    SELECT order_value,
           CASE WHEN max_installments <= 1 THEN '1. single payment'
                WHEN max_installments <= 3 THEN '2. 2-3 installments'
                WHEN max_installments <= 6 THEN '3. 4-6 installments'
                WHEN max_installments <= 9 THEN '4. 7-9 installments'
                ELSE                            '5. 10+ installments' END AS installment_bucket
    FROM rpt.vw_order_summary
    WHERE is_valid_sale = 1
      AND main_payment_type = 'credit_card'
)
SELECT installment_bucket,
       COUNT(*)                                                        AS orders,
       CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))  AS orders_pct,
       CAST(AVG(order_value) AS DECIMAL(10,2))                         AS avg_order_value,
       SUM(order_value)                                                AS total_order_value
FROM cc
GROUP BY installment_bucket
ORDER BY installment_bucket;
GO
