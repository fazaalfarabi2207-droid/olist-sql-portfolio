/* =============================================================================
   Script 03 : Create the clean, typed tables (schema olist)
   -----------------------------------------------------------------------------
   Design notes
   - Hash IDs are always 32 characters -> CHAR(32).
   - Zip code prefixes keep their leading zero ("01037") -> CHAR(5), not INT.
   - Money -> DECIMAL(10,2); timestamps -> DATETIME2(0); date-only -> DATE.
   - Primary keys follow the real grain of each file:
       order_items    : one row per (order_id, order_item_id)
       order_payments : one row per (order_id, payment_sequential)
       order_reviews  : review_id is NOT unique in the source (789 review_ids are
                        reused across orders), so the key is (review_id, order_id)
   - Geolocation has ~1M rows with many duplicates per zip prefix. It is stored
     here aggregated to one row per zip prefix (see script 04).
   - The rpt views are dropped first because they depend on these tables.
   This script is safe to re-run (it drops and recreates the tables).
============================================================================= */

USE OlistEcommerce;
GO

/* Drop dependent views, then child tables before parent tables. */
DROP VIEW  IF EXISTS rpt.vw_customer_summary;
DROP VIEW  IF EXISTS rpt.vw_order_items_enriched;
DROP VIEW  IF EXISTS rpt.vw_order_summary;
DROP TABLE IF EXISTS olist.order_reviews;
DROP TABLE IF EXISTS olist.order_payments;
DROP TABLE IF EXISTS olist.order_items;
DROP TABLE IF EXISTS olist.orders;
DROP TABLE IF EXISTS olist.products;
DROP TABLE IF EXISTS olist.product_category_translation;
DROP TABLE IF EXISTS olist.sellers;
DROP TABLE IF EXISTS olist.customers;
DROP TABLE IF EXISTS olist.geolocation_zip;
GO

CREATE TABLE olist.geolocation_zip (
    zip_code_prefix  CHAR(5)       NOT NULL,
    latitude         DECIMAL(9,6)  NOT NULL,
    longitude        DECIMAL(9,6)  NOT NULL,
    city             NVARCHAR(100) NULL,
    state            CHAR(2)       NULL,
    source_points    INT           NOT NULL,   -- distinct coordinates averaged
    CONSTRAINT PK_geolocation_zip PRIMARY KEY (zip_code_prefix)
);

CREATE TABLE olist.customers (
    customer_id         CHAR(32)      NOT NULL,   -- one per order
    customer_unique_id  CHAR(32)      NOT NULL,   -- the real person
    zip_code_prefix     CHAR(5)       NOT NULL,
    city                NVARCHAR(100) NOT NULL,
    state               CHAR(2)       NOT NULL,
    CONSTRAINT PK_customers PRIMARY KEY (customer_id)
);

CREATE TABLE olist.sellers (
    seller_id        CHAR(32)      NOT NULL,
    zip_code_prefix  CHAR(5)       NOT NULL,
    city             NVARCHAR(100) NULL,       -- cleaned; raw value kept below
    city_raw         NVARCHAR(150) NOT NULL,
    state            CHAR(2)       NOT NULL,
    CONSTRAINT PK_sellers PRIMARY KEY (seller_id)
);

CREATE TABLE olist.product_category_translation (
    category_name_pt  NVARCHAR(100) NOT NULL,
    category_name_en  NVARCHAR(100) NOT NULL,
    is_added_by_project BIT         NOT NULL DEFAULT (0),  -- 1 = missing in source file
    CONSTRAINT PK_product_category_translation PRIMARY KEY (category_name_pt)
);

CREATE TABLE olist.products (
    product_id                  CHAR(32)      NOT NULL,
    category_name_pt            NVARCHAR(100) NULL,      -- 610 products have no category
    product_name_length         SMALLINT      NULL,
    product_description_length  SMALLINT      NULL,
    product_photos_qty          SMALLINT      NULL,
    product_weight_g            INT           NULL,
    product_length_cm           SMALLINT      NULL,
    product_height_cm           SMALLINT      NULL,
    product_width_cm            SMALLINT      NULL,
    CONSTRAINT PK_products PRIMARY KEY (product_id),
    CONSTRAINT FK_products_category FOREIGN KEY (category_name_pt)
        REFERENCES olist.product_category_translation (category_name_pt)
);

CREATE TABLE olist.orders (
    order_id                       CHAR(32)     NOT NULL,
    customer_id                    CHAR(32)     NOT NULL,
    order_status                   VARCHAR(20)  NOT NULL,
    order_purchase_ts              DATETIME2(0) NOT NULL,
    order_approved_ts              DATETIME2(0) NULL,
    order_delivered_carrier_ts     DATETIME2(0) NULL,
    order_delivered_customer_ts    DATETIME2(0) NULL,
    order_estimated_delivery_date  DATE         NOT NULL,
    CONSTRAINT PK_orders PRIMARY KEY (order_id),
    CONSTRAINT UQ_orders_customer UNIQUE (customer_id),
    CONSTRAINT FK_orders_customers FOREIGN KEY (customer_id)
        REFERENCES olist.customers (customer_id),
    CONSTRAINT CK_orders_status CHECK (order_status IN
        ('created', 'approved', 'invoiced', 'processing', 'shipped',
         'delivered', 'canceled', 'unavailable'))
);

CREATE TABLE olist.order_items (
    order_id             CHAR(32)      NOT NULL,
    order_item_id        TINYINT       NOT NULL,   -- 1..n inside an order
    product_id           CHAR(32)      NOT NULL,
    seller_id            CHAR(32)      NOT NULL,
    shipping_limit_ts    DATETIME2(0)  NOT NULL,
    price                DECIMAL(10,2) NOT NULL,
    freight_value        DECIMAL(10,2) NOT NULL,
    CONSTRAINT PK_order_items PRIMARY KEY (order_id, order_item_id),
    CONSTRAINT FK_order_items_orders   FOREIGN KEY (order_id)   REFERENCES olist.orders (order_id),
    CONSTRAINT FK_order_items_products FOREIGN KEY (product_id) REFERENCES olist.products (product_id),
    CONSTRAINT FK_order_items_sellers  FOREIGN KEY (seller_id)  REFERENCES olist.sellers (seller_id),
    CONSTRAINT CK_order_items_amounts  CHECK (price >= 0 AND freight_value >= 0)
);

CREATE TABLE olist.order_payments (
    order_id              CHAR(32)      NOT NULL,
    payment_sequential    TINYINT       NOT NULL,
    payment_type          VARCHAR(20)   NOT NULL,
    payment_installments  TINYINT       NOT NULL,
    payment_value         DECIMAL(10,2) NOT NULL,
    CONSTRAINT PK_order_payments PRIMARY KEY (order_id, payment_sequential),
    CONSTRAINT FK_order_payments_orders FOREIGN KEY (order_id) REFERENCES olist.orders (order_id),
    CONSTRAINT CK_order_payments_value CHECK (payment_value >= 0)
);

CREATE TABLE olist.order_reviews (
    review_id             CHAR(32)       NOT NULL,
    order_id              CHAR(32)       NOT NULL,
    review_score          TINYINT        NOT NULL,
    review_comment_title  NVARCHAR(100)  NULL,
    review_comment_message NVARCHAR(1000) NULL,
    review_creation_date  DATE           NOT NULL,
    review_answer_ts      DATETIME2(0)   NOT NULL,
    CONSTRAINT PK_order_reviews PRIMARY KEY (review_id, order_id),
    CONSTRAINT FK_order_reviews_orders FOREIGN KEY (order_id) REFERENCES olist.orders (order_id),
    CONSTRAINT CK_order_reviews_score CHECK (review_score BETWEEN 1 AND 5)
);
GO

/* Supporting indexes for the joins and filters used in the analysis. */
CREATE INDEX IX_customers_unique      ON olist.customers (customer_unique_id);
CREATE INDEX IX_orders_purchase       ON olist.orders (order_purchase_ts) INCLUDE (order_status, customer_id);
CREATE INDEX IX_order_items_product   ON olist.order_items (product_id) INCLUDE (price, freight_value);
CREATE INDEX IX_order_items_seller    ON olist.order_items (seller_id)  INCLUDE (price, freight_value);
CREATE INDEX IX_order_reviews_order   ON olist.order_reviews (order_id) INCLUDE (review_score, review_creation_date);
CREATE INDEX IX_products_category     ON olist.products (category_name_pt);
GO

SELECT t.name AS table_name,
       (SELECT COUNT(*) FROM sys.columns c WHERE c.object_id = t.object_id)                     AS columns,
       (SELECT COUNT(*) FROM sys.foreign_keys f WHERE f.parent_object_id = t.object_id)           AS foreign_keys
FROM sys.tables t
WHERE t.schema_id = SCHEMA_ID(N'olist')
ORDER BY t.name;
GO
