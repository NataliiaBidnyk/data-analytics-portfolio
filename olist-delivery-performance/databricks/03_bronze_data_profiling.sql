-- Bronze data profiling: quality checks on the bronze tables before building the silver layer
-- (missing values, duplicates, keys, value ranges). Not part of the pipeline.

USE olist.olist_layers;


-- =====================================================================
-- bronze_customers
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_customers
LIMIT 10;

SELECT
    COUNT(*) as total_rows,

    -- Null & Blank Checks
    SUM(CASE WHEN customer_id IS NULL OR customer_id = '' THEN 1 ELSE 0 END) as customer_id_nulls,
    SUM(CASE WHEN customer_unique_id IS NULL OR customer_unique_id = '' THEN 1 ELSE 0 END) as unique_id_nulls,
    SUM(CASE WHEN customer_zip_code_prefix IS NULL OR customer_zip_code_prefix = '' THEN 1 ELSE 0 END) as zip_nulls,
    SUM(CASE WHEN customer_city IS NULL OR customer_city = '' THEN 1 ELSE 0 END) as city_nulls,
    SUM(CASE WHEN customer_state IS NULL OR customer_state = '' THEN 1 ELSE 0 END) as state_nulls,

    -- Distinct Value Checks
    COUNT(DISTINCT customer_id) as distinct_customer_ids,
    COUNT(DISTINCT customer_unique_id) as distinct_customer_unique_id,
    COUNT(DISTINCT customer_zip_code_prefix) as unique_zip_codes,
    COUNT(DISTINCT customer_city) as unique_cities,
    COUNT(DISTINCT customer_state) as unique_states
FROM olist.olist_layers.bronze_customers;

-- Findings:
-- * Completeness: 0 nulls detected across all columns
-- * customer_id changes with every single order (distinct_customer_id = total_rows).
--   Because of this there are duplicate rows for customer_unique_id, which show repeated purchases

SELECT
    customer_unique_id,
    COUNT(customer_id) as total_orders,
    COUNT(DISTINCT customer_zip_code_prefix) as distinct_zips,
    COUNT(DISTINCT customer_city) as distinct_cities
FROM olist.olist_layers.bronze_customers
GROUP BY customer_unique_id
HAVING distinct_cities > 1
ORDER BY distinct_cities DESC;

select *
from olist.olist_layers.bronze_customers
where customer_unique_id = "0178b244a5c281fb2ade54038dd4b161";

select *
from olist.olist_layers.bronze_customers
join olist.olist_layers.bronze_orders
on olist.olist_layers.bronze_customers.customer_id = olist.olist_layers.bronze_orders.customer_id
where customer_unique_id = "0178b244a5c281fb2ade54038dd4b161";

SELECT
    LENGTH(customer_zip_code_prefix) as zip_length,
    COUNT(*) as row_count
FROM olist.olist_layers.bronze_customers
GROUP BY LENGTH(customer_zip_code_prefix)
ORDER BY zip_length;

-- Findings: all zip codes have the correct length: 5

SELECT
    customer_state,
    customer_city,
    COUNT(*) as customer_count
FROM olist.olist_layers.bronze_customers
GROUP BY customer_state, customer_city
ORDER BY customer_count DESC
LIMIT 10;


-- =====================================================================
-- bronze_geolocation
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_geolocation
ORDER BY geolocation_zip_code_prefix DESC
LIMIT 10;

SELECT
    COUNT(*) as total_rows,

    -- 1. NULL & Empty String Checks
    SUM(CASE WHEN geolocation_zip_code_prefix IS NULL THEN 1 ELSE 0 END) as null_zip_codes,
    SUM(CASE WHEN geolocation_lat IS NULL THEN 1 ELSE 0 END) as null_latitudes,
    SUM(CASE WHEN geolocation_lng IS NULL THEN 1 ELSE 0 END) as null_longitudes,
    SUM(CASE WHEN geolocation_city IS NULL OR geolocation_city = '' THEN 1 ELSE 0 END) as null_or_blank_cities,

    -- 2. GPS Glitch Checks (Looking for exact 0 values)
    SUM(CASE WHEN geolocation_lat = 0.0 THEN 1 ELSE 0 END) as zero_lat_errors,
    SUM(CASE WHEN geolocation_lng = 0.0 THEN 1 ELSE 0 END) as zero_lng_errors,

    -- 3. Brazil Boundary Validations
    -- Brazil roughly sits between Lat: +5 to -35 and Lng: -33 to -74
    SUM(CASE WHEN geolocation_lat > 5.0 OR geolocation_lat < -35.0 THEN 1 ELSE 0 END) as lat_outside_brazil,
    SUM(CASE WHEN geolocation_lng > -33.0 OR geolocation_lng < -74.0 THEN 1 ELSE 0 END) as lng_outside_brazil

FROM olist.olist_layers.bronze_geolocation;

SELECT *
FROM olist.olist_layers.bronze_geolocation
WHERE  (geolocation_lat > 5.0 OR geolocation_lat < -35.0) OR (geolocation_lng > -33.0 OR geolocation_lng < -74.0 );

SELECT
    LENGTH(geolocation_zip_code_prefix) as zip_length,
    COUNT(*) as row_count
FROM olist.olist_layers.bronze_geolocation
GROUP BY LENGTH(geolocation_zip_code_prefix)
ORDER BY zip_length;

-- Findings:
-- * Completeness: 0 nulls detected across all columns
-- * A single zip code has multiple coordinates because it covers an entire neighborhood area,
--   tracking many different delivery drop-off points rather than one exact spot.
--   I will use the first combination of lat, lng that I find.
--   (The silver layer now uses the average coordinates per zip code instead.)
-- * Verified that lat and lng are within Brazilian borders
-- * Verified that geolocation_zip_code_prefix has length 5

-- Prepare data for silver
WITH silver_geolocation AS (
SELECT
    CAST(geolocation_zip_code_prefix AS STRING) as geolocation_zip_code_prefix,
    FIRST(CAST(geolocation_lat AS DOUBLE)) as geolocation_lat,
    FIRST(CAST(geolocation_lng AS DOUBLE)) as geolocation_lng,
    FIRST(
        TRANSLATE(
            INITCAP(REPLACE(REPLACE(geolocation_city, 'Ã£', 'ã'), 'ã£', 'ã')),
            'ÃÁÀÂÄãáàâäÉÈÊËéèêëÍÌÎÏíìîïÓÒÔÖóòôöÚÙÛÜúùûüÇç',
            'AAAAAaaaaaEEEEeeeeIIIIiiiiOOOOooooUUUUuuuuCc'
        )
    ) as geolocation_city,

    FIRST(UPPER(geolocation_state)) as geolocation_state
FROM (olist.olist_layers.bronze_geolocation)
GROUP BY geolocation_zip_code_prefix
)

SELECT
    COUNT(*) AS duplicate_row_count,
    geolocation_zip_code_prefix
FROM silver_geolocation
GROUP BY geolocation_zip_code_prefix
HAVING duplicate_row_count > 1;


-- =====================================================================
-- bronze_order_items
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_order_items
LIMIT 10;

SELECT
    order_id,
    order_item_id,
    COUNT(*) as duplicate_row_count
FROM olist.olist_layers.bronze_order_items
GROUP BY order_id, order_item_id
HAVING COUNT(*) > 1;

SELECT
    order_id,
    product_id,
    COUNT(*) as duplicate_row_count
FROM olist.olist_layers.bronze_order_items
GROUP BY order_id, product_id
HAVING COUNT(*) > 1;

SELECT *
FROM olist.olist_layers.bronze_order_items
WHERE order_id = "ef1d282a121e2bee046bbab7f9f88331" AND product_id = "9f9a54558f0c3453b36512b59a4be85b";

SELECT
    COUNT(*) as total_records,
    SUM(CASE WHEN order_id IS NULL THEN 1 ELSE 0 END) as null_order_id,
    SUM(CASE WHEN order_item_id IS NULL THEN 1 ELSE 0 END) as null_order_item_id,
    SUM(CASE WHEN product_id IS NULL THEN 1 ELSE 0 END) as null_product_id,
    SUM(CASE WHEN seller_id IS NULL THEN 1 ELSE 0 END) as null_seller_id,
    SUM(CASE WHEN shipping_limit_date IS NULL THEN 1 ELSE 0 END) as null_shipping_date,
    SUM(CASE WHEN price IS NULL THEN 1 ELSE 0 END) as null_price,
    SUM(CASE WHEN freight_value IS NULL THEN 1 ELSE 0 END) as null_freight
FROM olist.olist_layers.bronze_order_items;

SELECT
    MIN(price) as min_price,
    MAX(price) as max_price,
    AVG(price) as avg_price,
    MIN(freight_value) as min_freight,
    MAX(freight_value) as max_freight,
    AVG(freight_value) as avg_freight
FROM olist.olist_layers.bronze_order_items;

SELECT DISTINCT product_id
FROM olist.olist_layers.bronze_order_items
WHERE price = 999.99;

-- Findings:
-- * Completeness: 0 nulls detected across all columns
-- * 0 duplicates for order_id + order_item_id
-- * One order can have the same product repeated (new line with a different order_item_id)
-- * price and freight_value are more than 0
-- * Investigate price outlier
-- * Primary key: order_id + order_item_id


-- =====================================================================
-- bronze_order_payments
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_order_payments
LIMIT 10;

SELECT COUNT(*) AS total_rows,
COUNT (order_id) AS total_orders
FROM olist.olist_layers.bronze_order_payments;

SELECT
    COUNT(*) as total_payment_records,
    SUM(CASE WHEN order_id IS NULL THEN 1 ELSE 0 END) as null_order_ids,
    SUM(CASE WHEN payment_sequential IS NULL THEN 1 ELSE 0 END) as null_sequential_counts,
    SUM(CASE WHEN payment_type IS NULL THEN 1 ELSE 0 END) as null_payment_types,
    SUM(CASE WHEN payment_installments IS NULL THEN 1 ELSE 0 END) as null_installments,
    SUM(CASE WHEN payment_value IS NULL THEN 1 ELSE 0 END) as null_payment_values
FROM olist.olist_layers.bronze_order_payments;

-- payment_sequential (the payment splitter):
-- This column tracks how many different transactions/methods were used to pay for a single order.
-- Most of the time, this value is just 1 because you pay for your entire order with one credit card.
-- However, if you split the bill across multiple payment methods, the data has a new row
-- for each individual payment chunk, numbered sequentially.
--
-- payment_installments:
-- This column tracks how many monthly payments the customer broke their bill into.
-- In Brazil, paying in installments (known locally as "parcelas") is incredibly popular for
-- credit card purchases. Retailers allow customers to split a large purchase over 2, 3, 6,
-- or even 12+ months, often interest-free.

SELECT
    MIN(payment_value) as min_payment_amt,
    MAX(payment_value) as max_payment_amt,
    AVG(payment_value) as avg_payment_amt,
    MIN(payment_installments) as min_installments,
    MAX(payment_installments) as max_installments,
    MAX(payment_sequential) as max_payment_splits
FROM olist.olist_layers.bronze_order_payments;

SELECT *
FROM olist.olist_layers.bronze_order_payments
WHERE payment_value = 0.00;

-- min_payment_amt = 0: in Olist, a payment of 0.00 can happen legally if a customer pays
-- entirely with a gift card or loyalty voucher, but we want to make sure standard credit cards
-- aren't showing zeros.

SELECT
    payment_type,
    COUNT(*) as transaction_count,
    MIN(payment_value) as min_payment,
    MAX(payment_value) as max_payment,
    SUM(CASE WHEN payment_value IS NULL THEN 1 ELSE 0 END) as null_value_count
FROM olist.olist_layers.bronze_order_payments
GROUP BY payment_type
ORDER BY transaction_count DESC;

-- Findings:
-- * Completeness: 0 nulls detected across all columns
-- * There are payments with value 0.00; this represents users completing checkout using
--   100% store credit or loyalty vouchers. This is valid
-- * There are 3 rows with the not_defined payment method
-- * order_id is not unique: 103,886 payment rows for 99,440 orders.
--   Orders paid with several methods have one row per payment (payment_sequential).
--   Key: order_id + payment_sequential


-- =====================================================================
-- bronze_order_reviews
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_order_reviews
LIMIT 10;

-- bronze_order_reviews has incorrect data:
SELECT *
FROM olist.olist_layers.bronze_order_reviews
WHERE order_id = '2017-12-19 00:00:00' OR  order_id = "3df55fc07ff463109ce0422439693aee"
ORDER BY  order_id desc;

SELECT
    MIN(review_score) as min_score,
    MAX(review_score) as max_score,
    AVG(CAST (review_score AS INT)) as avg_market_score,
    COUNT(*) as total_reviews,
    SUM(CASE WHEN review_comment_message IS NULL THEN 1 ELSE 0 END) as ratings_only_no_text,
    SUM(CASE WHEN review_comment_message IS NOT NULL THEN 1 ELSE 0 END) as reviews_with_text
FROM olist.olist_layers.bronze_order_reviews;

SELECT
    order_id,
    COUNT(*) as review_count
FROM olist.olist_layers.bronze_order_reviews
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY review_count DESC;

-- Findings:
-- * Needs cleaning: some order_ids have 2 reviews -> duplicates removed in silver
-- * Some order_ids were incorrect (a date or other text) because review comments
--   contain line breaks. After reading the file as multi-line CSV: 0 invalid order_ids

-- Check: a valid order_id has 32 characters (result: 0)
SELECT COUNT(*) AS invalid_order_ids
FROM olist.olist_layers.bronze_order_reviews
WHERE LENGTH(order_id) <> 32;


-- =====================================================================
-- bronze_products
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_products
LIMIT 10;

SELECT
    product_id,
    COUNT(*) as product_id_duplicates
FROM olist.olist_layers.bronze_products
GROUP BY product_id
HAVING COUNT(*) > 1;

SELECT
    COUNT(*) AS total_products,
    COUNT(DISTINCT product_id) AS unique_products,
    SUM(CASE WHEN product_category_name IS NULL OR product_category_name = '' THEN 1 ELSE 0 END) AS no_category,
    SUM(CASE WHEN product_weight_g IS NULL THEN 1 ELSE 0 END) AS no_weight
FROM olist.olist_layers.bronze_products;

-- Findings:
-- * 0 duplicates: product_id is unique (32,951 products)
-- * 610 products (1.9%) have no category -> removed in silver
-- * 2 products have no weight (not used in the dashboard)


-- =====================================================================
-- bronze_sellers
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_sellers
LIMIT 10;

SELECT
    COUNT(*) as total_seller_records,
    -- 1. Check for Missing Data (Nulls)
    SUM(CASE WHEN seller_id IS NULL THEN 1 ELSE 0 END) as null_seller_ids,
    SUM(CASE WHEN seller_zip_code_prefix IS NULL THEN 1 ELSE 0 END) as null_zip_codes,
    SUM(CASE WHEN seller_city IS NULL THEN 1 ELSE 0 END) as null_cities,
    SUM(CASE WHEN seller_state IS NULL THEN 1 ELSE 0 END) as null_states,

    -- 2. Check for Primary Key Duplicates
    COUNT(DISTINCT seller_id) as unique_seller_ids,
    (COUNT(*) - COUNT(DISTINCT seller_id)) as duplicate_seller_rows
FROM olist.olist_layers.bronze_sellers;

-- Findings:
-- * 0 duplicates, 0 nulls


-- =====================================================================
-- bronze_orders
-- =====================================================================

SELECT *
FROM olist.olist_layers.bronze_orders
LIMIT 10;

SELECT
    COUNT(*) as total_orders,

    -- 1. Check for Missing Values (Null Timestamps are normal operational steps!)
    SUM(CASE WHEN order_id IS NULL THEN 1 ELSE 0 END) as null_order_ids,
    SUM(CASE WHEN customer_id IS NULL THEN 1 ELSE 0 END) as null_customer_ids,
    SUM(CASE WHEN order_status IS NULL THEN 1 ELSE 0 END) as null_statuses,
    SUM(CASE WHEN order_purchase_timestamp IS NULL THEN 1 ELSE 0 END) as null_purchase_dates,
    SUM(CASE WHEN order_approved_at IS NULL THEN 1 ELSE 0 END) as null_approval_dates,
    SUM(CASE WHEN order_delivered_carrier_date IS NULL THEN 1 ELSE 0 END) as null_carrier_dates,
    SUM(CASE WHEN order_delivered_customer_date IS NULL THEN 1 ELSE 0 END) as null_delivery_dates,

    -- 2. Check Primary Key Uniqueness
    COUNT(DISTINCT order_id) as unique_order_ids,
    (COUNT(*) - COUNT(DISTINCT order_id)) as duplicate_order_rows
FROM olist.olist_layers.bronze_orders;

SELECT order_status, COUNT(*) AS orders
FROM olist.olist_layers.bronze_orders
GROUP BY order_status
ORDER BY orders DESC;

SELECT * FROM olist.olist_layers.bronze_orders
WHERE order_status = "canceled";

-- Findings:
-- * 99,441 orders; 0 duplicates, 0 missing IDs, statuses or purchase dates
-- * Missing dates are normal steps, not errors: 160 orders without approval,
--   1,783 never handed to the carrier, 2,965 never delivered
-- * Status: 96,478 delivered (97%); 2,963 not delivered
--   (shipped 1,107, canceled 625, unavailable 609, invoiced 314, processing 301,
--   created 5, approved 2)
-- * 2,965 missing delivery dates vs 2,963 not-delivered orders:
--   at least 2 orders with status "delivered" have no delivery date
-- * 1 order has no payment record (99,441 orders vs 99,440 in payments)
