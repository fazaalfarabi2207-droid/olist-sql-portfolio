/* =============================================================================
   Script 05 : Data quality checks
   -----------------------------------------------------------------------------
   Produces three result sets:
     1. Load reconciliation  : staging rows vs clean rows, conversion failures
     2. Data quality findings: anomalies found in the source data and how the
                               project handles each one
     3. Monthly coverage     : orders per month, used to choose the analysis
                               period (complete months only)
   Read-only: this script does not change any data.
============================================================================= */

USE OlistEcommerce;
GO

SET NOCOUNT ON;

/* ---------------------------------------------------------------------------
   1. LOAD RECONCILIATION
   status = PASS when every staged row arrived in the clean table and every
   non-empty staged value converted to its target type.
--------------------------------------------------------------------------- */
DROP TABLE IF EXISTS #recon;
CREATE TABLE #recon (
    check_id      VARCHAR(5),
    check_name    NVARCHAR(200),
    staging_value BIGINT,
    clean_value   BIGINT
);

INSERT INTO #recon
SELECT 'L01', N'Rows: customers',      (SELECT COUNT(*) FROM stg.customers),      (SELECT COUNT(*) FROM olist.customers)
UNION ALL SELECT 'L02', N'Rows: sellers',        (SELECT COUNT(*) FROM stg.sellers),        (SELECT COUNT(*) FROM olist.sellers)
UNION ALL SELECT 'L03', N'Rows: products',       (SELECT COUNT(*) FROM stg.products),       (SELECT COUNT(*) FROM olist.products)
UNION ALL SELECT 'L04', N'Rows: orders',         (SELECT COUNT(*) FROM stg.orders),         (SELECT COUNT(*) FROM olist.orders)
UNION ALL SELECT 'L05', N'Rows: order_items',    (SELECT COUNT(*) FROM stg.order_items),    (SELECT COUNT(*) FROM olist.order_items)
UNION ALL SELECT 'L06', N'Rows: order_payments', (SELECT COUNT(*) FROM stg.order_payments), (SELECT COUNT(*) FROM olist.order_payments)
UNION ALL SELECT 'L07', N'Rows: order_reviews',  (SELECT COUNT(*) FROM stg.order_reviews),  (SELECT COUNT(*) FROM olist.order_reviews)
UNION ALL SELECT 'L08', N'Rows: category translation (source rows vs rows from source file)',
          (SELECT COUNT(*) FROM stg.product_category_translation),
          (SELECT COUNT(*) FROM olist.product_category_translation WHERE is_added_by_project = 0)
UNION ALL SELECT 'L09', N'Non-empty values: orders.order_approved_at',
          (SELECT COUNT(*) FROM stg.orders WHERE NULLIF(TRIM(REPLACE(order_approved_at, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(order_approved_ts) FROM olist.orders)
UNION ALL SELECT 'L10', N'Non-empty values: orders.order_delivered_carrier_date',
          (SELECT COUNT(*) FROM stg.orders WHERE NULLIF(TRIM(REPLACE(order_delivered_carrier_date, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(order_delivered_carrier_ts) FROM olist.orders)
UNION ALL SELECT 'L11', N'Non-empty values: orders.order_delivered_customer_date',
          (SELECT COUNT(*) FROM stg.orders WHERE NULLIF(TRIM(REPLACE(order_delivered_customer_date, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(order_delivered_customer_ts) FROM olist.orders)
UNION ALL SELECT 'L12', N'Non-empty values: products.product_weight_g',
          (SELECT COUNT(*) FROM stg.products WHERE NULLIF(TRIM(REPLACE(product_weight_g, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(product_weight_g) FROM olist.products)
UNION ALL SELECT 'L13', N'Non-empty values: products.product_photos_qty',
          (SELECT COUNT(*) FROM stg.products WHERE NULLIF(TRIM(REPLACE(product_photos_qty, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(product_photos_qty) FROM olist.products)
UNION ALL SELECT 'L14', N'Non-empty values: order_reviews.review_comment_message',
          (SELECT COUNT(*) FROM stg.order_reviews
            WHERE NULLIF(TRIM(REPLACE(REPLACE(review_comment_message, CHAR(13), N''), CHAR(10), N'')), N'') IS NOT NULL),
          (SELECT COUNT(review_comment_message) FROM olist.order_reviews);

SELECT check_id, check_name, staging_value, clean_value,
       CASE WHEN staging_value = clean_value THEN 'PASS' ELSE 'FAIL' END AS status
FROM #recon
ORDER BY check_id;

/* ---------------------------------------------------------------------------
   2. DATA QUALITY FINDINGS
--------------------------------------------------------------------------- */
DROP TABLE IF EXISTS #dq;
CREATE TABLE #dq (
    check_id     VARCHAR(5),
    area         NVARCHAR(30),
    finding      NVARCHAR(200),
    result       BIGINT,
    handling     NVARCHAR(300)
);

/* --- Keys and relationships --- */
INSERT INTO #dq
SELECT 'K01', N'Keys', N'review_id values reused for more than one order',
       COUNT(*), N'Primary key of olist.order_reviews is (review_id, order_id)'
FROM (SELECT review_id FROM olist.order_reviews GROUP BY review_id HAVING COUNT(*) > 1) x;

INSERT INTO #dq
SELECT 'K02', N'Keys', N'Orders with more than one review',
       COUNT(*), N'rpt.vw_order_summary keeps the most recent review per order'
FROM (SELECT order_id FROM olist.order_reviews GROUP BY order_id HAVING COUNT(*) > 1) x;

INSERT INTO #dq
SELECT 'K03', N'Keys', N'Orders with no review',
       COUNT(*), N'review_score is NULL; excluded from review averages'
FROM olist.orders o
WHERE NOT EXISTS (SELECT 1 FROM olist.order_reviews r WHERE r.order_id = o.order_id);

INSERT INTO #dq
SELECT 'K04', N'Keys', N'Orders with no items (mostly canceled/unavailable)',
       COUNT(*), N'Revenue = 0; canceled/unavailable orders are excluded from sales analysis'
FROM olist.orders o
WHERE NOT EXISTS (SELECT 1 FROM olist.order_items i WHERE i.order_id = o.order_id);

INSERT INTO #dq
SELECT 'K05', N'Keys', N'Orders with no payment record',
       COUNT(*), N'Kept; payment_value is NULL for that order'
FROM olist.orders o
WHERE NOT EXISTS (SELECT 1 FROM olist.order_payments p WHERE p.order_id = o.order_id);

INSERT INTO #dq
SELECT 'K06', N'Keys', N'Customers (customer_unique_id) with more than one order',
       COUNT(*), N'customer_id is per order; customer_unique_id is used for customer analysis'
FROM (SELECT c.customer_unique_id
      FROM olist.orders o JOIN olist.customers c ON c.customer_id = o.customer_id
      GROUP BY c.customer_unique_id HAVING COUNT(*) > 1) x;

/* --- Products --- */
INSERT INTO #dq
SELECT 'P01', N'Products', N'Products with no category',
       COUNT(*), N'Shown as "unknown" in category analysis'
FROM olist.products WHERE category_name_pt IS NULL;

INSERT INTO #dq
SELECT 'P02', N'Products', N'Categories missing from the translation file (added by project)',
       COUNT(*), N'Added to olist.product_category_translation with is_added_by_project = 1'
FROM olist.product_category_translation WHERE is_added_by_project = 1;

INSERT INTO #dq
SELECT 'P03', N'Products', N'Products with weight = 0 g',
       COUNT(*), N'Kept as reported; not used in the analysis'
FROM olist.products WHERE product_weight_g = 0;

/* --- Order timeline logic --- */
INSERT INTO #dq
SELECT 'T01', N'Timeline', N'Status "delivered" but no customer delivery date',
       COUNT(*), N'Excluded from delivery-time metrics (is_delivered = 0)'
FROM olist.orders WHERE order_status = 'delivered' AND order_delivered_customer_ts IS NULL;

INSERT INTO #dq
SELECT 'T02', N'Timeline', N'Status "canceled" but has a customer delivery date',
       COUNT(*), N'Treated as canceled (status wins)'
FROM olist.orders WHERE order_status = 'canceled' AND order_delivered_customer_ts IS NOT NULL;

INSERT INTO #dq
SELECT 'T03', N'Timeline', N'Carrier pickup recorded before the purchase time',
       COUNT(*), N'Kept; carrier timestamp is not used in KPIs'
FROM olist.orders WHERE order_delivered_carrier_ts < order_purchase_ts;

INSERT INTO #dq
SELECT 'T04', N'Timeline', N'Delivered to customer before carrier pickup',
       COUNT(*), N'Kept; delivery time is measured purchase -> customer'
FROM olist.orders WHERE order_delivered_customer_ts < order_delivered_carrier_ts;

INSERT INTO #dq
SELECT 'T05', N'Timeline', N'Approval recorded before purchase',
       COUNT(*), N'None expected'
FROM olist.orders WHERE order_approved_ts < order_purchase_ts;

/* --- Money --- */
INSERT INTO #dq
SELECT 'M01', N'Money', N'Orders where payments differ from items + freight by more than 0.01',
       COUNT(*), N'Expected (installment interest, vouchers). Revenue uses order_items.price'
FROM (
    SELECT o.order_id,
           (SELECT SUM(i.price + i.freight_value) FROM olist.order_items i    WHERE i.order_id = o.order_id) AS items_total,
           (SELECT SUM(p.payment_value)           FROM olist.order_payments p WHERE p.order_id = o.order_id) AS paid_total
    FROM olist.orders o
) x
WHERE items_total IS NOT NULL AND paid_total IS NOT NULL
  AND ABS(items_total - paid_total) > 0.01;

INSERT INTO #dq
SELECT 'M02', N'Money', N'Payment rows with value 0 (vouchers / not_defined)',
       COUNT(*), N'Kept; they do not affect totals'
FROM olist.order_payments WHERE payment_value = 0;

INSERT INTO #dq
SELECT 'M03', N'Money', N'Payment rows with 0 installments',
       COUNT(*), N'Kept; treated as a single payment in installment buckets'
FROM olist.order_payments WHERE payment_installments = 0;

INSERT INTO #dq
SELECT 'M04', N'Money', N'Payment rows with type "not_defined"',
       COUNT(*), N'Kept; shown separately in payment analysis'
FROM olist.order_payments WHERE payment_type = 'not_defined';

/* --- Geography --- */
INSERT INTO #dq
SELECT 'G01', N'Geography', N'Raw geolocation rows that are exact duplicates',
       COUNT(*) - (SELECT COUNT(*) FROM (SELECT DISTINCT * FROM stg.geolocation) d),
       N'Removed before aggregating to one row per zip prefix'
FROM stg.geolocation;

INSERT INTO #dq
SELECT 'G02', N'Geography', N'Raw geolocation rows outside Brazil''s bounding box',
       COUNT(*), N'Dropped'
FROM stg.geolocation
WHERE TRY_CONVERT(FLOAT, geolocation_lat) NOT BETWEEN -33.75 AND 5.27
   OR TRY_CONVERT(FLOAT, geolocation_lng) NOT BETWEEN -73.99 AND -34.79;

INSERT INTO #dq
SELECT 'G03', N'Geography', N'Customer zip prefixes with no coordinates',
       COUNT(DISTINCT c.zip_code_prefix), N'Coordinates NULL for those customers (LEFT JOIN)'
FROM olist.customers c
WHERE NOT EXISTS (SELECT 1 FROM olist.geolocation_zip g WHERE g.zip_code_prefix = c.zip_code_prefix);

INSERT INTO #dq
SELECT 'G04', N'Geography', N'Seller zip prefixes with no coordinates',
       COUNT(DISTINCT s.zip_code_prefix), N'Coordinates NULL for those sellers (LEFT JOIN)'
FROM olist.sellers s
WHERE NOT EXISTS (SELECT 1 FROM olist.geolocation_zip g WHERE g.zip_code_prefix = s.zip_code_prefix);

INSERT INTO #dq
SELECT 'G05', N'Geography', N'Seller city values changed by cleaning rule R4',
       COUNT(*), N'Original kept in olist.sellers.city_raw'
FROM olist.sellers
WHERE city IS NULL
   OR city <> LOWER(city_raw) COLLATE Latin1_General_CS_AS;

SELECT check_id, area, finding, result, handling
FROM #dq
ORDER BY check_id;

/* Detail: the seller city corrections, so every change can be reviewed. */
SELECT seller_id, state, city_raw, city AS city_clean
FROM olist.sellers
WHERE city IS NULL
   OR city <> LOWER(city_raw) COLLATE Latin1_General_CS_AS
ORDER BY state, city_raw;

/* ---------------------------------------------------------------------------
   3. MONTHLY COVERAGE
   2016 and Sep-Oct 2018 have very few orders. Trend analyses therefore use
   the 20 complete months from 2017-01 to 2018-08.
--------------------------------------------------------------------------- */
WITH m AS (
    SELECT DATEFROMPARTS(YEAR(order_purchase_ts), MONTH(order_purchase_ts), 1) AS purchase_month
    FROM olist.orders
)
SELECT CONVERT(CHAR(7), purchase_month, 120) AS purchase_month,
       COUNT(*)                              AS orders,
       CASE WHEN purchase_month BETWEEN '2017-01-01' AND '2018-08-01'
            THEN 'in trend period' ELSE 'excluded from trends (incomplete month)' END AS trend_scope
FROM m
GROUP BY purchase_month
ORDER BY m.purchase_month;

DROP TABLE IF EXISTS #recon;
DROP TABLE IF EXISTS #dq;
GO
