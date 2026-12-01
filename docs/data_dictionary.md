# Data dictionary

Database `OlistEcommerce`, schema `olist` (clean tables) and `rpt` (views).
Source file names are in brackets. Row counts are after loading the original Kaggle files.

## olist.orders  (`olist_orders_dataset.csv`, 99,441 rows)
One row per order.

| Column | Type | Description |
|---|---|---|
| order_id | CHAR(32) PK | Order identifier |
| customer_id | CHAR(32) FK, UNIQUE | Customer key **for this order** (a new value per order) |
| order_status | VARCHAR(20) | created, approved, invoiced, processing, shipped, delivered, canceled, unavailable |
| order_purchase_ts | DATETIME2(0) | Purchase timestamp |
| order_approved_ts | DATETIME2(0) | Payment approval timestamp (160 NULL) |
| order_delivered_carrier_ts | DATETIME2(0) | Handed to the carrier (1,783 NULL) |
| order_delivered_customer_ts | DATETIME2(0) | Delivered to the customer (2,965 NULL) |
| order_estimated_delivery_date | DATE | Delivery date promised at purchase |

## olist.customers  (`olist_customers_dataset.csv`, 99,441 rows)

| Column | Type | Description |
|---|---|---|
| customer_id | CHAR(32) PK | Joins to orders (one per order) |
| customer_unique_id | CHAR(32) | The real customer; 96,096 distinct people |
| zip_code_prefix | CHAR(5) | First 5 digits of the zip code (leading zeros kept) |
| city | NVARCHAR(100) | City, lower case |
| state | CHAR(2) | Brazilian state code (27 states) |

## olist.order_items  (`olist_order_items_dataset.csv`, 112,650 rows)
One row per item inside an order. Two units of the same product appear as two rows.

| Column | Type | Description |
|---|---|---|
| order_id | CHAR(32) PK, FK | Order |
| order_item_id | TINYINT PK | Item sequence inside the order (1..21) |
| product_id | CHAR(32) FK | Product |
| seller_id | CHAR(32) FK | Seller that ships the item |
| shipping_limit_ts | DATETIME2(0) | Deadline for the seller to hand the item to the carrier |
| price | DECIMAL(10,2) | Item price (BRL) |
| freight_value | DECIMAL(10,2) | Freight charged for the item (BRL) |

## olist.order_payments  (`olist_order_payments_dataset.csv`, 103,886 rows)

| Column | Type | Description |
|---|---|---|
| order_id | CHAR(32) PK, FK | Order |
| payment_sequential | TINYINT PK | Payment number when an order is paid with several methods |
| payment_type | VARCHAR(20) | credit_card, boleto (bank slip), voucher, debit_card, not_defined |
| payment_installments | TINYINT | Number of installments (0–24) |
| payment_value | DECIMAL(10,2) | Amount paid (BRL), includes installment interest |

## olist.order_reviews  (`olist_order_reviews_dataset.csv`, 99,224 rows)

| Column | Type | Description |
|---|---|---|
| review_id | CHAR(32) PK | Review identifier (**not unique alone**) |
| order_id | CHAR(32) PK, FK | Reviewed order |
| review_score | TINYINT | 1 to 5 stars |
| review_comment_title | NVARCHAR(100) | Optional title (Portuguese) |
| review_comment_message | NVARCHAR(1000) | Optional comment (Portuguese), line breaks replaced by spaces |
| review_creation_date | DATE | Date the satisfaction survey was sent |
| review_answer_ts | DATETIME2(0) | Timestamp the customer answered |

## olist.products  (`olist_products_dataset.csv`, 32,951 rows)

| Column | Type | Description |
|---|---|---|
| product_id | CHAR(32) PK | Product |
| category_name_pt | NVARCHAR(100) FK | Category in Portuguese (610 NULL) |
| product_name_length | SMALLINT | Characters in the product name (source column misspelled "lenght") |
| product_description_length | SMALLINT | Characters in the description (source column misspelled "lenght") |
| product_photos_qty | SMALLINT | Number of photos |
| product_weight_g | INT | Weight in grams |
| product_length_cm / height_cm / width_cm | SMALLINT | Package dimensions in cm |

## olist.product_category_translation  (`product_category_name_translation.csv`, 71 + 2 rows)

| Column | Type | Description |
|---|---|---|
| category_name_pt | NVARCHAR(100) PK | Portuguese name |
| category_name_en | NVARCHAR(100) | English name |
| is_added_by_project | BIT | 1 = category used by products but missing from the source file |

## olist.sellers  (`olist_sellers_dataset.csv`, 3,095 rows)

| Column | Type | Description |
|---|---|---|
| seller_id | CHAR(32) PK | Seller |
| zip_code_prefix | CHAR(5) | Zip prefix |
| city | NVARCHAR(100) | Cleaned city (rule R4 in script 04) |
| city_raw | NVARCHAR(150) | City exactly as in the source file |
| state | CHAR(2) | State code (23 states) |

## olist.geolocation_zip  (from `olist_geolocation_dataset.csv`, 1,000,163 raw rows → 19,010 rows)
One row per zip prefix, built in script 04.

| Column | Type | Description |
|---|---|---|
| zip_code_prefix | CHAR(5) PK | Zip prefix |
| latitude / longitude | DECIMAL(9,6) | Average of the distinct coordinates inside Brazil |
| city / state | NVARCHAR / CHAR(2) | Most frequent city and state for the prefix |
| source_points | INT | Number of distinct coordinates averaged |

---

## rpt.vw_order_summary (one row per order)

The main analysis view. Items and payments are aggregated per order before joining, so revenue is never double-counted.

| Column | Description |
|---|---|
| customer_unique_id, customer_city, customer_state | Customer of the order |
| is_valid_sale | 1 when status is not canceled/unavailable **and** the order has items |
| purchase_date, purchase_month | Purchase date and first day of its month |
| item_count, seller_count | Items and distinct sellers in the order |
| product_revenue | SUM(price) |
| freight_value | SUM(freight_value) |
| order_value | product_revenue + freight_value |
| payment_value, payment_count, max_installments | From order_payments |
| main_payment_type | Payment type with the largest amount |
| review_score | Most recent review of the order |
| is_delivered | 1 when status is delivered and a delivery timestamp exists |
| delivery_days | Purchase → delivery in days (decimal) |
| estimated_days | Purchase date → promised date in days |
| delay_days | Delivery date − promised date (positive = late) |
| is_late | 1 late, 0 on time/early, NULL when not delivered |

## rpt.vw_order_items_enriched (one row per order item)
Order items with English category (`unknown` when missing), seller state/city, and the order-level fields from `vw_order_summary`.

## rpt.vw_customer_summary (one row per customer_unique_id, valid sales only)
Orders, product_revenue, order_value, first/last purchase, average review, and state/city of the latest order.
