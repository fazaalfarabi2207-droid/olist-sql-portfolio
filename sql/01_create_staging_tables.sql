/* =============================================================================
   Script 01 : Create staging tables (schema stg)
   -----------------------------------------------------------------------------
   Why a staging layer?
   - The CSV files contain mixed quoting, empty strings, Windows line breaks and
     free-text review comments. Loading everything as text first means the
     import never fails because of a bad value.
   - Type conversion and cleaning happen later in script 04, where every rule
     is visible and can be checked.
   Column order MUST match the column order in each CSV file.
   This script is safe to re-run (tables are dropped and recreated).
============================================================================= */

USE OlistEcommerce;
GO

DROP TABLE IF EXISTS stg.customers;
DROP TABLE IF EXISTS stg.geolocation;
DROP TABLE IF EXISTS stg.order_items;
DROP TABLE IF EXISTS stg.order_payments;
DROP TABLE IF EXISTS stg.order_reviews;
DROP TABLE IF EXISTS stg.orders;
DROP TABLE IF EXISTS stg.products;
DROP TABLE IF EXISTS stg.sellers;
DROP TABLE IF EXISTS stg.product_category_translation;
GO

-- olist_customers_dataset.csv (99,441 rows)
CREATE TABLE stg.customers (
    customer_id               NVARCHAR(50)  NULL,
    customer_unique_id        NVARCHAR(50)  NULL,
    customer_zip_code_prefix  NVARCHAR(20)  NULL,
    customer_city             NVARCHAR(150) NULL,
    customer_state            NVARCHAR(20)  NULL
);

-- olist_geolocation_dataset.csv (1,000,163 rows)
CREATE TABLE stg.geolocation (
    geolocation_zip_code_prefix NVARCHAR(20)  NULL,
    geolocation_lat             NVARCHAR(50)  NULL,
    geolocation_lng             NVARCHAR(50)  NULL,
    geolocation_city            NVARCHAR(150) NULL,
    geolocation_state           NVARCHAR(20)  NULL
);

-- olist_order_items_dataset.csv (112,650 rows)
CREATE TABLE stg.order_items (
    order_id             NVARCHAR(50) NULL,
    order_item_id        NVARCHAR(20) NULL,
    product_id           NVARCHAR(50) NULL,
    seller_id            NVARCHAR(50) NULL,
    shipping_limit_date  NVARCHAR(50) NULL,
    price                NVARCHAR(50) NULL,
    freight_value        NVARCHAR(50) NULL
);

-- olist_order_payments_dataset.csv (103,886 rows)
CREATE TABLE stg.order_payments (
    order_id              NVARCHAR(50) NULL,
    payment_sequential    NVARCHAR(20) NULL,
    payment_type          NVARCHAR(50) NULL,
    payment_installments  NVARCHAR(20) NULL,
    payment_value         NVARCHAR(50) NULL
);

-- olist_order_reviews_dataset.csv (99,224 rows, comments may contain line breaks)
CREATE TABLE stg.order_reviews (
    review_id                NVARCHAR(50)   NULL,
    order_id                 NVARCHAR(50)   NULL,
    review_score             NVARCHAR(20)   NULL,
    review_comment_title     NVARCHAR(500)  NULL,
    review_comment_message   NVARCHAR(4000) NULL,
    review_creation_date     NVARCHAR(50)   NULL,
    review_answer_timestamp  NVARCHAR(50)   NULL
);

-- olist_orders_dataset.csv (99,441 rows)
CREATE TABLE stg.orders (
    order_id                       NVARCHAR(50) NULL,
    customer_id                    NVARCHAR(50) NULL,
    order_status                   NVARCHAR(50) NULL,
    order_purchase_timestamp       NVARCHAR(50) NULL,
    order_approved_at              NVARCHAR(50) NULL,
    order_delivered_carrier_date   NVARCHAR(50) NULL,
    order_delivered_customer_date  NVARCHAR(50) NULL,
    order_estimated_delivery_date  NVARCHAR(50) NULL
);

-- olist_products_dataset.csv (32,951 rows)
-- NOTE: "lenght" is misspelled in the original file; it is fixed in olist.products.
CREATE TABLE stg.products (
    product_id                  NVARCHAR(50)  NULL,
    product_category_name       NVARCHAR(150) NULL,
    product_name_lenght         NVARCHAR(20)  NULL,
    product_description_lenght  NVARCHAR(20)  NULL,
    product_photos_qty          NVARCHAR(20)  NULL,
    product_weight_g            NVARCHAR(20)  NULL,
    product_length_cm           NVARCHAR(20)  NULL,
    product_height_cm           NVARCHAR(20)  NULL,
    product_width_cm            NVARCHAR(20)  NULL
);

-- olist_sellers_dataset.csv (3,095 rows)
CREATE TABLE stg.sellers (
    seller_id               NVARCHAR(50)  NULL,
    seller_zip_code_prefix  NVARCHAR(20)  NULL,
    seller_city             NVARCHAR(150) NULL,
    seller_state            NVARCHAR(20)  NULL
);

-- product_category_name_translation.csv (71 rows)
CREATE TABLE stg.product_category_translation (
    product_category_name          NVARCHAR(150) NULL,
    product_category_name_english  NVARCHAR(150) NULL
);
GO

SELECT s.name AS schema_name, t.name AS table_name,
       (SELECT COUNT(*) FROM sys.columns c WHERE c.object_id = t.object_id) AS column_count
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE s.name = N'stg'
ORDER BY t.name;
GO
