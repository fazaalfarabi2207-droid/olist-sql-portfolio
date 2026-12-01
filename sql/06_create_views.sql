/* =============================================================================
   Script 06 : Reporting views (schema rpt)
   -----------------------------------------------------------------------------
   rpt.vw_order_summary        one row per order  (the main analysis table)
   rpt.vw_order_items_enriched one row per order item, with category/seller
   rpt.vw_customer_summary     one row per real customer (customer_unique_id)

   Why aggregate items and payments separately?
   An order can have several items AND several payments. Joining both tables
   directly to orders multiplies rows (2 items x 2 payments = 4 rows) and
   double-counts revenue. Each child table is therefore aggregated to one row
   per order first, then joined.

   Definitions used everywhere in the analysis
   - Valid sale    : status is not 'canceled' or 'unavailable' AND the order
                     has at least one item.
   - Product revenue: SUM(order_items.price)        (excludes freight)
   - Order value    : product revenue + freight     (what the customer paid
                      for goods and shipping, before interest/vouchers)
   - Delivered     : status 'delivered' with a customer delivery timestamp.
   - Late          : delivery date > estimated delivery date (delivered only).
   - Review score  : most recent review of the order.
============================================================================= */

USE OlistEcommerce;
GO

CREATE OR ALTER VIEW rpt.vw_order_summary
AS
WITH items AS (
    SELECT order_id,
           COUNT(*)                  AS item_count,
           COUNT(DISTINCT seller_id) AS seller_count,
           SUM(price)                AS product_revenue,
           SUM(freight_value)        AS freight_value
    FROM olist.order_items
    GROUP BY order_id
),
payments AS (
    SELECT order_id,
           SUM(payment_value)        AS payment_value,
           COUNT(*)                  AS payment_count,
           MAX(payment_installments) AS max_installments
    FROM olist.order_payments
    GROUP BY order_id
),
main_payment AS (                       -- payment type that paid the largest amount
    SELECT order_id, payment_type,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY payment_value DESC, payment_sequential) AS rn
    FROM olist.order_payments
),
last_review AS (                        -- most recent review per order
    SELECT order_id, review_score,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY review_creation_date DESC, review_answer_ts DESC, review_id) AS rn
    FROM olist.order_reviews
),
base AS (
    SELECT
        o.order_id,
        o.customer_id,
        c.customer_unique_id,
        c.city  AS customer_city,
        c.state AS customer_state,
        o.order_status,
        o.order_purchase_ts,
        o.order_approved_ts,
        o.order_delivered_carrier_ts,
        o.order_delivered_customer_ts,
        o.order_estimated_delivery_date,
        COALESCE(i.item_count, 0)      AS item_count,
        COALESCE(i.seller_count, 0)    AS seller_count,
        COALESCE(i.product_revenue, 0) AS product_revenue,
        COALESCE(i.freight_value, 0)   AS freight_value,
        p.payment_value,
        p.payment_count,
        p.max_installments,
        mp.payment_type                AS main_payment_type,
        r.review_score,
        CASE WHEN o.order_status = 'delivered' AND o.order_delivered_customer_ts IS NOT NULL
             THEN 1 ELSE 0 END         AS is_delivered
    FROM olist.orders o
    JOIN olist.customers c   ON c.customer_id = o.customer_id
    LEFT JOIN items i        ON i.order_id = o.order_id
    LEFT JOIN payments p     ON p.order_id = o.order_id
    LEFT JOIN main_payment mp ON mp.order_id = o.order_id AND mp.rn = 1
    LEFT JOIN last_review r  ON r.order_id = o.order_id AND r.rn = 1
)
SELECT
    b.order_id,
    b.customer_id,
    b.customer_unique_id,
    b.customer_city,
    b.customer_state,
    b.order_status,
    CASE WHEN b.order_status NOT IN ('canceled', 'unavailable') AND b.item_count > 0
         THEN 1 ELSE 0 END                                              AS is_valid_sale,
    b.order_purchase_ts,
    CAST(b.order_purchase_ts AS DATE)                                   AS purchase_date,
    DATEFROMPARTS(YEAR(b.order_purchase_ts), MONTH(b.order_purchase_ts), 1) AS purchase_month,
    b.order_approved_ts,
    b.order_delivered_carrier_ts,
    b.order_delivered_customer_ts,
    b.order_estimated_delivery_date,
    b.item_count,
    b.seller_count,
    b.product_revenue,
    b.freight_value,
    b.product_revenue + b.freight_value                                 AS order_value,
    b.payment_value,
    b.payment_count,
    b.max_installments,
    b.main_payment_type,
    b.review_score,
    b.is_delivered,
    CASE WHEN b.is_delivered = 1
         THEN CAST(DATEDIFF(MINUTE, b.order_purchase_ts, b.order_delivered_customer_ts) / 1440.0 AS DECIMAL(7,2))
    END                                                                 AS delivery_days,
    DATEDIFF(DAY, CAST(b.order_purchase_ts AS DATE), b.order_estimated_delivery_date) AS estimated_days,
    CASE WHEN b.is_delivered = 1
         THEN DATEDIFF(DAY, b.order_estimated_delivery_date, CAST(b.order_delivered_customer_ts AS DATE))
    END                                                                 AS delay_days,   -- > 0 = late
    CASE WHEN b.is_delivered = 1
         THEN CASE WHEN CAST(b.order_delivered_customer_ts AS DATE) > b.order_estimated_delivery_date
                   THEN 1 ELSE 0 END
    END                                                                 AS is_late       -- NULL if not delivered
FROM base b;
GO

CREATE OR ALTER VIEW rpt.vw_order_items_enriched
AS
SELECT
    i.order_id,
    i.order_item_id,
    i.product_id,
    i.seller_id,
    i.price,
    i.freight_value,
    COALESCE(t.category_name_en, N'unknown') AS category,
    p.category_name_pt,
    s.state             AS seller_state,
    s.city              AS seller_city,
    os.customer_unique_id,
    os.customer_state,
    os.order_status,
    os.is_valid_sale,
    os.order_purchase_ts,
    os.purchase_month,
    os.is_delivered,
    os.is_late,
    os.delivery_days,
    os.review_score
FROM olist.order_items i
JOIN olist.products p                         ON p.product_id = i.product_id
LEFT JOIN olist.product_category_translation t ON t.category_name_pt = p.category_name_pt
JOIN olist.sellers s                          ON s.seller_id = i.seller_id
JOIN rpt.vw_order_summary os                  ON os.order_id = i.order_id;
GO

CREATE OR ALTER VIEW rpt.vw_customer_summary
AS
WITH v AS (
    SELECT * FROM rpt.vw_order_summary WHERE is_valid_sale = 1
),
latest AS (                              -- location from the customer's latest order
    SELECT customer_unique_id, customer_state, customer_city,
           ROW_NUMBER() OVER (PARTITION BY customer_unique_id
                              ORDER BY order_purchase_ts DESC, order_id) AS rn
    FROM v
)
SELECT
    v.customer_unique_id,
    l.customer_state,
    l.customer_city,
    COUNT(*)                                      AS orders,
    SUM(v.product_revenue)                        AS product_revenue,
    SUM(v.order_value)                            AS order_value,
    MIN(v.order_purchase_ts)                      AS first_purchase_ts,
    MAX(v.order_purchase_ts)                      AS last_purchase_ts,
    CAST(AVG(CAST(v.review_score AS DECIMAL(4,2))) AS DECIMAL(4,2)) AS avg_review_score
FROM v
JOIN latest l ON l.customer_unique_id = v.customer_unique_id AND l.rn = 1
GROUP BY v.customer_unique_id, l.customer_state, l.customer_city;
GO

/* Quick sanity check: the three views and their row counts. */
SELECT N'rpt.vw_order_summary' AS view_name, COUNT(*) AS row_count FROM rpt.vw_order_summary
UNION ALL SELECT N'rpt.vw_order_items_enriched', COUNT(*) FROM rpt.vw_order_items_enriched
UNION ALL SELECT N'rpt.vw_customer_summary',     COUNT(*) FROM rpt.vw_customer_summary;
GO
