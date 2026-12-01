/* =============================================================================
   Script 04 : Clean, convert and load staging -> olist (typed tables)
   -----------------------------------------------------------------------------
   Cleaning rules applied (all documented in docs/data_quality_report.md)
   R1  Every text value: remove CR/LF left by the CSV line endings, trim spaces,
       turn empty strings into NULL.
   R2  Dates use ISO style 120 (yyyy-mm-dd hh:mi:ss). Date-only columns
       (estimated delivery, review creation) are stored as DATE.
   R3  Money is stored as DECIMAL(10,2).
   R4  Seller city: lower-case, accents removed, text after "/", "\", "," or
       " - " removed ("auriflama/sp" -> "auriflama"). Values that are not a
       city (an e-mail address, a number, the state code "sp", the
       abbreviation "sbc") are replaced by the most frequent city of the
       seller's zip prefix in the geolocation data. The raw value is kept
       in olist.sellers.city_raw.
   R5  Two product categories used by products are missing from the
       translation file; they are added with an English name and flagged
       (is_added_by_project = 1). Products with no category keep NULL.
   R6  Review comments: line breaks replaced by a single space.
   R7  Geolocation: exact duplicates removed, points outside Brazil's
       bounding box dropped, then ONE row per zip prefix with the average
       coordinate and the most frequent city/state.
   The whole load runs in one transaction: either every table loads or none.
   This script is safe to re-run.
============================================================================= */

USE OlistEcommerce;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    /* ---------------------------------------------------------------------
       0. Empty the clean tables (children first because of foreign keys)
    --------------------------------------------------------------------- */
    DELETE FROM olist.order_reviews;
    DELETE FROM olist.order_payments;
    DELETE FROM olist.order_items;
    DELETE FROM olist.orders;
    DELETE FROM olist.products;
    DELETE FROM olist.product_category_translation;
    DELETE FROM olist.sellers;
    DELETE FROM olist.customers;
    DELETE FROM olist.geolocation_zip;

    /* ---------------------------------------------------------------------
       1. Geolocation -> one row per zip prefix (R1, R7)
    --------------------------------------------------------------------- */
    WITH geo AS (
        SELECT
            zip   = NULLIF(TRIM(REPLACE(REPLACE(geolocation_zip_code_prefix, CHAR(13), N''), CHAR(10), N'')), N''),
            lat   = TRY_CONVERT(FLOAT, TRIM(REPLACE(REPLACE(geolocation_lat, CHAR(13), N''), CHAR(10), N''))),
            lng   = TRY_CONVERT(FLOAT, TRIM(REPLACE(REPLACE(geolocation_lng, CHAR(13), N''), CHAR(10), N''))),
            city  = NULLIF(TRANSLATE(LOWER(TRIM(REPLACE(REPLACE(REPLACE(geolocation_city, CHAR(13), N''), CHAR(10), N''), N'´', N''''))),
                                     N'áàâãäéèêëíìîïóòôõöúùûüçñ', N'aaaaaeeeeiiiiooooouuuucn'), N''),
            state = NULLIF(UPPER(TRIM(REPLACE(REPLACE(geolocation_state, CHAR(13), N''), CHAR(10), N''))), N'')
        FROM stg.geolocation
    ),
    valid AS (                                   -- Brazil bounding box
        SELECT zip, lat, lng, city, state
        FROM geo
        WHERE zip IS NOT NULL
          AND lat BETWEEN -33.75 AND 5.27
          AND lng BETWEEN -73.99 AND -34.79
    ),
    coords AS (                                  -- exact duplicate points removed
        SELECT DISTINCT zip, lat, lng FROM valid
    ),
    place_rank AS (                              -- most frequent city/state per zip
        SELECT zip, city, state,
               ROW_NUMBER() OVER (PARTITION BY zip ORDER BY COUNT(*) DESC, city, state) AS rn
        FROM valid
        GROUP BY zip, city, state
    )
    INSERT INTO olist.geolocation_zip (zip_code_prefix, latitude, longitude, city, state, source_points)
    SELECT c.zip,
           CAST(AVG(c.lat) AS DECIMAL(9,6)),
           CAST(AVG(c.lng) AS DECIMAL(9,6)),
           p.city,
           p.state,
           COUNT(*)
    FROM coords c
    JOIN place_rank p ON p.zip = c.zip AND p.rn = 1
    GROUP BY c.zip, p.city, p.state;

    /* ---------------------------------------------------------------------
       2. Customers (R1)
    --------------------------------------------------------------------- */
    INSERT INTO olist.customers (customer_id, customer_unique_id, zip_code_prefix, city, state)
    SELECT
        TRIM(REPLACE(REPLACE(customer_id,              CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(customer_unique_id,       CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(customer_zip_code_prefix, CHAR(13), N''), CHAR(10), N'')),
        LOWER(TRIM(REPLACE(REPLACE(customer_city,      CHAR(13), N''), CHAR(10), N''))),
        UPPER(TRIM(REPLACE(REPLACE(customer_state,     CHAR(13), N''), CHAR(10), N'')))
    FROM stg.customers;

    /* ---------------------------------------------------------------------
       3. Sellers (R1, R4)
    --------------------------------------------------------------------- */
    WITH s AS (
        SELECT
            seller_id = TRIM(REPLACE(REPLACE(seller_id,              CHAR(13), N''), CHAR(10), N'')),
            zip       = TRIM(REPLACE(REPLACE(seller_zip_code_prefix, CHAR(13), N''), CHAR(10), N'')),
            city_raw  = TRIM(REPLACE(REPLACE(seller_city,            CHAR(13), N''), CHAR(10), N'')),
            state     = UPPER(TRIM(REPLACE(REPLACE(seller_state,     CHAR(13), N''), CHAR(10), N'')))
        FROM stg.sellers
    ),
    n AS (
        SELECT s.*,
               city_norm = TRANSLATE(LOWER(REPLACE(s.city_raw, N'´', N'''')),
                                     N'áàâãäéèêëíìîïóòôõöúùûüçñ', N'aaaaaeeeeiiiiooooouuuucn')
        FROM s
    ),
    c AS (
        SELECT n.*,
               cut_pos = (SELECT MIN(v.p)
                          FROM (VALUES (CHARINDEX(N'/',   n.city_norm)),
                                       (CHARINDEX(N'\',   n.city_norm)),
                                       (CHARINDEX(N',',   n.city_norm)),
                                       (CHARINDEX(N' - ', n.city_norm))) AS v(p)
                          WHERE v.p > 0)
        FROM n
    ),
    cleaned AS (
        SELECT c.seller_id, c.zip, c.city_raw, c.state,
               city_cut = CASE
                              WHEN c.city_norm LIKE N'%@%'          THEN NULL   -- e-mail typed as city
                              WHEN c.city_norm NOT LIKE N'%[^0-9]%' THEN NULL   -- only digits
                              WHEN c.cut_pos IS NOT NULL            THEN TRIM(LEFT(c.city_norm, c.cut_pos - 1))
                              ELSE c.city_norm
                          END
        FROM c
    )
    INSERT INTO olist.sellers (seller_id, zip_code_prefix, city, city_raw, state)
    SELECT cl.seller_id,
           cl.zip,
           CASE WHEN NULLIF(cl.city_cut, N'') IS NULL OR cl.city_cut IN (N'sp', N'sbc')
                THEN g.city                       -- unknown/abbreviated -> city of the zip prefix
                ELSE cl.city_cut END,
           cl.city_raw,
           cl.state
    FROM cleaned cl
    LEFT JOIN olist.geolocation_zip g ON g.zip_code_prefix = cl.zip;

    /* ---------------------------------------------------------------------
       4. Category translation (R1, R5)
    --------------------------------------------------------------------- */
    INSERT INTO olist.product_category_translation (category_name_pt, category_name_en, is_added_by_project)
    SELECT TRIM(REPLACE(REPLACE(product_category_name,         CHAR(13), N''), CHAR(10), N'')),
           TRIM(REPLACE(REPLACE(product_category_name_english, CHAR(13), N''), CHAR(10), N'')),
           0
    FROM stg.product_category_translation;

    INSERT INTO olist.product_category_translation (category_name_pt, category_name_en, is_added_by_project)
    SELECT DISTINCT
           p.category_name_pt,
           COALESCE(m.category_name_en, p.category_name_pt),
           1
    FROM (
        SELECT category_name_pt = NULLIF(TRIM(REPLACE(REPLACE(product_category_name, CHAR(13), N''), CHAR(10), N'')), N'')
        FROM stg.products
    ) AS p
    LEFT JOIN (VALUES
        (N'pc_gamer',                                      N'pc_gamer'),
        (N'portateis_cozinha_e_preparadores_de_alimentos', N'portable_kitchen_food_preparers')
    ) AS m (category_name_pt, category_name_en)
        ON m.category_name_pt = p.category_name_pt
    WHERE p.category_name_pt IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM olist.product_category_translation t
                      WHERE t.category_name_pt = p.category_name_pt);

    /* ---------------------------------------------------------------------
       5. Products (R1) - misspelled "lenght" columns renamed
    --------------------------------------------------------------------- */
    INSERT INTO olist.products (product_id, category_name_pt, product_name_length, product_description_length,
                                product_photos_qty, product_weight_g, product_length_cm, product_height_cm, product_width_cm)
    SELECT
        TRIM(REPLACE(REPLACE(product_id, CHAR(13), N''), CHAR(10), N'')),
        NULLIF(TRIM(REPLACE(REPLACE(product_category_name, CHAR(13), N''), CHAR(10), N'')), N''),
        TRY_CONVERT(SMALLINT, NULLIF(TRIM(REPLACE(REPLACE(product_name_lenght,        CHAR(13), N''), CHAR(10), N'')), N'')),
        TRY_CONVERT(SMALLINT, NULLIF(TRIM(REPLACE(REPLACE(product_description_lenght, CHAR(13), N''), CHAR(10), N'')), N'')),
        TRY_CONVERT(SMALLINT, NULLIF(TRIM(REPLACE(REPLACE(product_photos_qty,         CHAR(13), N''), CHAR(10), N'')), N'')),
        TRY_CONVERT(INT,      NULLIF(TRIM(REPLACE(REPLACE(product_weight_g,           CHAR(13), N''), CHAR(10), N'')), N'')),
        TRY_CONVERT(SMALLINT, NULLIF(TRIM(REPLACE(REPLACE(product_length_cm,          CHAR(13), N''), CHAR(10), N'')), N'')),
        TRY_CONVERT(SMALLINT, NULLIF(TRIM(REPLACE(REPLACE(product_height_cm,          CHAR(13), N''), CHAR(10), N'')), N'')),
        TRY_CONVERT(SMALLINT, NULLIF(TRIM(REPLACE(REPLACE(product_width_cm,           CHAR(13), N''), CHAR(10), N'')), N''))
    FROM stg.products;

    /* ---------------------------------------------------------------------
       6. Orders (R1, R2)
    --------------------------------------------------------------------- */
    INSERT INTO olist.orders (order_id, customer_id, order_status, order_purchase_ts, order_approved_ts,
                              order_delivered_carrier_ts, order_delivered_customer_ts, order_estimated_delivery_date)
    SELECT
        TRIM(REPLACE(REPLACE(order_id,    CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(customer_id, CHAR(13), N''), CHAR(10), N'')),
        LOWER(TRIM(REPLACE(REPLACE(order_status, CHAR(13), N''), CHAR(10), N''))),
        TRY_CONVERT(DATETIME2(0), NULLIF(TRIM(REPLACE(REPLACE(order_purchase_timestamp,      CHAR(13), N''), CHAR(10), N'')), N''), 120),
        TRY_CONVERT(DATETIME2(0), NULLIF(TRIM(REPLACE(REPLACE(order_approved_at,             CHAR(13), N''), CHAR(10), N'')), N''), 120),
        TRY_CONVERT(DATETIME2(0), NULLIF(TRIM(REPLACE(REPLACE(order_delivered_carrier_date,  CHAR(13), N''), CHAR(10), N'')), N''), 120),
        TRY_CONVERT(DATETIME2(0), NULLIF(TRIM(REPLACE(REPLACE(order_delivered_customer_date, CHAR(13), N''), CHAR(10), N'')), N''), 120),
        CAST(TRY_CONVERT(DATETIME2(0), NULLIF(TRIM(REPLACE(REPLACE(order_estimated_delivery_date, CHAR(13), N''), CHAR(10), N'')), N''), 120) AS DATE)
    FROM stg.orders;

    /* ---------------------------------------------------------------------
       7. Order items (R1, R2, R3)
    --------------------------------------------------------------------- */
    INSERT INTO olist.order_items (order_id, order_item_id, product_id, seller_id, shipping_limit_ts, price, freight_value)
    SELECT
        TRIM(REPLACE(REPLACE(order_id,   CHAR(13), N''), CHAR(10), N'')),
        TRY_CONVERT(TINYINT, TRIM(REPLACE(REPLACE(order_item_id, CHAR(13), N''), CHAR(10), N''))),
        TRIM(REPLACE(REPLACE(product_id, CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(seller_id,  CHAR(13), N''), CHAR(10), N'')),
        TRY_CONVERT(DATETIME2(0), TRIM(REPLACE(REPLACE(shipping_limit_date, CHAR(13), N''), CHAR(10), N'')), 120),
        TRY_CONVERT(DECIMAL(10,2), TRIM(REPLACE(REPLACE(price,         CHAR(13), N''), CHAR(10), N''))),
        TRY_CONVERT(DECIMAL(10,2), TRIM(REPLACE(REPLACE(freight_value, CHAR(13), N''), CHAR(10), N'')))
    FROM stg.order_items;

    /* ---------------------------------------------------------------------
       8. Order payments (R1, R3)
    --------------------------------------------------------------------- */
    INSERT INTO olist.order_payments (order_id, payment_sequential, payment_type, payment_installments, payment_value)
    SELECT
        TRIM(REPLACE(REPLACE(order_id, CHAR(13), N''), CHAR(10), N'')),
        TRY_CONVERT(TINYINT, TRIM(REPLACE(REPLACE(payment_sequential,   CHAR(13), N''), CHAR(10), N''))),
        LOWER(TRIM(REPLACE(REPLACE(payment_type, CHAR(13), N''), CHAR(10), N''))),
        TRY_CONVERT(TINYINT, TRIM(REPLACE(REPLACE(payment_installments, CHAR(13), N''), CHAR(10), N''))),
        TRY_CONVERT(DECIMAL(10,2), TRIM(REPLACE(REPLACE(payment_value,  CHAR(13), N''), CHAR(10), N'')))
    FROM stg.order_payments;

    /* ---------------------------------------------------------------------
       9. Order reviews (R1, R2, R6)
    --------------------------------------------------------------------- */
    INSERT INTO olist.order_reviews (review_id, order_id, review_score, review_comment_title, review_comment_message,
                                     review_creation_date, review_answer_ts)
    SELECT
        TRIM(REPLACE(REPLACE(review_id, CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(order_id,  CHAR(13), N''), CHAR(10), N'')),
        TRY_CONVERT(TINYINT, TRIM(REPLACE(REPLACE(review_score, CHAR(13), N''), CHAR(10), N''))),
        NULLIF(TRIM(REPLACE(REPLACE(REPLACE(review_comment_title,   CHAR(13) + CHAR(10), N' '), CHAR(13), N' '), CHAR(10), N' ')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(REPLACE(review_comment_message, CHAR(13) + CHAR(10), N' '), CHAR(13), N' '), CHAR(10), N' ')), N''),
        CAST(TRY_CONVERT(DATETIME2(0), TRIM(REPLACE(REPLACE(review_creation_date, CHAR(13), N''), CHAR(10), N'')), 120) AS DATE),
        TRY_CONVERT(DATETIME2(0), TRIM(REPLACE(REPLACE(review_answer_timestamp, CHAR(13), N''), CHAR(10), N'')), 120)
    FROM stg.order_reviews;

    COMMIT TRANSACTION;
    PRINT N'Transform & load finished successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'Load FAILED and was rolled back. Nothing was changed in the olist tables.';
    THROW;
END CATCH;
GO

/* Row counts after the load (compare with docs/data_quality_report.md). */
SELECT 1 AS sort_order, N'olist.customers' AS table_name, COUNT(*) AS row_count FROM olist.customers
UNION ALL SELECT 2, N'olist.sellers',                      COUNT(*) FROM olist.sellers
UNION ALL SELECT 3, N'olist.product_category_translation', COUNT(*) FROM olist.product_category_translation
UNION ALL SELECT 4, N'olist.products',                     COUNT(*) FROM olist.products
UNION ALL SELECT 5, N'olist.orders',                       COUNT(*) FROM olist.orders
UNION ALL SELECT 6, N'olist.order_items',                  COUNT(*) FROM olist.order_items
UNION ALL SELECT 7, N'olist.order_payments',               COUNT(*) FROM olist.order_payments
UNION ALL SELECT 8, N'olist.order_reviews',                COUNT(*) FROM olist.order_reviews
UNION ALL SELECT 9, N'olist.geolocation_zip',              COUNT(*) FROM olist.geolocation_zip
ORDER BY sort_order;
GO
