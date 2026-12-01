# Data

The CSV files are **not** stored in this repository: together they are about 126 MB, and the geolocation file alone (61 MB) is above GitHub's 50 MB warning size.

Download: [Brazilian E-Commerce Public Dataset by Olist (Kaggle)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

The project expects these 9 files, with the original names:

| File | Rows |
|---|---:|
| olist_customers_dataset.csv | 99,441 |
| olist_geolocation_dataset.csv | 1,000,163 |
| olist_order_items_dataset.csv | 112,650 |
| olist_order_payments_dataset.csv | 103,886 |
| olist_order_reviews_dataset.csv | 99,224 |
| olist_orders_dataset.csv | 99,441 |
| olist_products_dataset.csv | 32,951 |
| olist_sellers_dataset.csv | 3,095 |
| product_category_name_translation.csv | 71 |

Put them in a folder readable by the SQL Server service (default: `C:\olist_data\`) and set `@DataPath` in `sql/02_load_staging.sql` if you use another folder.
