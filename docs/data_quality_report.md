# Data quality report

Produced by `sql/05_data_quality_checks.sql`. The numbers below are the results on the original Kaggle files.

## 1. Load reconciliation

Every staged row reached the clean tables, and every non-empty value converted to its target type.

| Check | Staging | Clean | Status |
|---|---:|---:|---|
| customers | 99,441 | 99,441 | PASS |
| sellers | 3,095 | 3,095 | PASS |
| products | 32,951 | 32,951 | PASS |
| orders | 99,441 | 99,441 | PASS |
| order_items | 112,650 | 112,650 | PASS |
| order_payments | 103,886 | 103,886 | PASS |
| order_reviews | 99,224 | 99,224 | PASS |
| category translation (source rows) | 71 | 71 | PASS |
| non-empty `order_approved_at` | 99,281 | 99,281 | PASS |
| non-empty `order_delivered_carrier_date` | 97,658 | 97,658 | PASS |
| non-empty `order_delivered_customer_date` | 96,476 | 96,476 | PASS |
| non-empty `product_weight_g` | 32,949 | 32,949 | PASS |
| non-empty `product_photos_qty` | 32,341 | 32,341 | PASS |
| non-empty review comments | 40,950 | 40,950 | PASS |

## 2. Findings and how they are handled

| ID | Area | Finding | Result | Handling |
|---|---|---|---:|---|
| K01 | Keys | `review_id` reused for more than one order | 789 | PK of `order_reviews` is (review_id, order_id) |
| K02 | Keys | Orders with more than one review | 547 | The most recent review is used per order |
| K03 | Keys | Orders with no review | 768 | Excluded from review averages |
| K04 | Keys | Orders with no items | 775 | Not counted as sales |
| K05 | Keys | Orders with no payment record | 1 | Kept, payment NULL |
| K06 | Keys | Customers (unique id) with 2+ orders, any status | 2,997 | Customer analysis uses `customer_unique_id` |
| P01 | Products | Products with no category | 610 | Shown as `unknown` |
| P02 | Products | Categories missing from translation file | 2 | Added (`pc_gamer`, `portable_kitchen_food_preparers`) |
| P03 | Products | Products with weight 0 g | 4 | Kept, not used |
| T01 | Timeline | "delivered" without a delivery date | 8 | Excluded from delivery metrics |
| T02 | Timeline | "canceled" with a delivery date | 6 | Treated as canceled |
| T03 | Timeline | Carrier pickup before purchase | 166 | Kept, carrier date not used in KPIs |
| T04 | Timeline | Delivered before carrier pickup | 23 | Kept, delivery measured purchase → customer |
| T05 | Timeline | Approval before purchase | 0 | — |
| M01 | Money | Payments ≠ items + freight (> 0.01) | 303 | Expected (interest, vouchers); revenue uses item price |
| M02 | Money | Payment rows with value 0 | 9 | Kept |
| M03 | Money | Payment rows with 0 installments | 2 | Kept |
| M04 | Money | Payment type `not_defined` | 3 | Kept (all on canceled orders) |
| G01 | Geography | Exact duplicate geolocation rows | 261,831 | Removed |
| G02 | Geography | Geolocation points outside Brazil | 42 | Removed |
| G03 | Geography | Customer zip prefixes without coordinates | 158 | LEFT JOIN, coordinates NULL |
| G04 | Geography | Seller zip prefixes without coordinates | 7 | LEFT JOIN, coordinates NULL |
| G05 | Geography | Seller city values changed by cleaning | 31 | Raw value kept in `city_raw` |

## 3. Cleaning rules (script 04)

| Rule | Description |
|---|---|
| R1 | Remove CR/LF left by line endings, trim spaces, empty string → NULL |
| R2 | Dates parsed with ISO style 120; date-only fields stored as DATE |
| R3 | Money stored as DECIMAL(10,2) |
| R4 | Seller city: lower case, accents removed, text after `/`, `\`, `,` or ` - ` removed. Non-city values (an e-mail, a number, `sp`, `sbc`) are replaced by the most frequent city of the seller's zip prefix |
| R5 | Two missing category translations added and flagged |
| R6 | Line breaks inside review comments replaced by a space |
| R7 | Geolocation de-duplicated, filtered to Brazil's bounding box, aggregated to one row per zip prefix |

## 4. Analysis period

Orders exist from September 2016 to October 2018, but 2016 (329 orders) and September–October 2018 (20 orders) are incomplete. Monthly trend queries therefore use the **20 complete months from January 2017 to August 2018**. Non-trend queries use all valid sales.
