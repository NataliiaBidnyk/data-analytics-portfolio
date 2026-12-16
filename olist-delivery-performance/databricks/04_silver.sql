-- =====================================================================
-- SILVER LAYER – clean data
-- Cleans the bronze tables: correct data types, removes invalid rows,
-- standardises city names and labels. Used by the Power BI dashboard.
--
-- Streaming tables only add new rows on each run.
-- Materialized views are fully recalculated, because deduplication
-- and joins need the complete data.
-- =====================================================================

SET table_type = 'DLT';

-- =====================================================================
-- DIMENSION TABLES (Materialized Views)
-- =====================================================================

-- Customers: city and state matched to the official IBGE city list
-- (names without accents, lower case), so the same city is always spelled the same way
CREATE OR REFRESH MATERIALIZED VIEW silver_customers AS
WITH normalized_customers AS (
    SELECT 
        CAST(customer_id AS STRING) AS customer_id,
        CAST(customer_unique_id AS STRING) AS customer_unique_id,
        LPAD(CAST(customer_zip_code_prefix AS STRING), 5, '0') AS customer_zip_code_prefix,
        customer_city, 
        customer_state, 
        translate(LOWER(TRIM(customer_city)), 'áàâãéèêíïóôõúüç', 'aaaaeeeiiooouuc') AS clean_city,
        _source_file,
        _load_timestamp
    FROM live.bronze_customers
),
normalized_ibge AS (
    SELECT 
        city_official,
        state,
        translate(LOWER(TRIM(city_official)), 'áàâãéèêíïóôõúüç', 'aaaaeeeiiooouuc') AS clean_city
    FROM olist.olist_layers.bronze_ibge_municipios 
)
SELECT
    c.customer_id,
    c.customer_unique_id,
    c.customer_zip_code_prefix,
    COALESCE(i.city_official, c.customer_city) AS customer_city,
    COALESCE(i.state, c.customer_state) AS customer_state,
    c._source_file,
    c._load_timestamp,
    current_timestamp() AS _silver_processing_timestamp
FROM normalized_customers c
LEFT JOIN normalized_ibge i
    ON c.clean_city = i.clean_city
    AND c.customer_state = i.state
WHERE c.customer_id IS NOT NULL AND c.customer_unique_id IS NOT NULL;


-- Geolocation: one zip code has many coordinates (it covers an area),
-- so coordinates are averaged per zip code. City matched to the IBGE list
CREATE OR REFRESH MATERIALIZED VIEW silver_geolocation AS
WITH cleaned_geolocation_bronze AS (
    SELECT
        LPAD(CAST(geolocation_zip_code_prefix AS STRING), 5, '0') AS geolocation_zip_code_prefix,
        CAST(geolocation_lat AS DOUBLE) as geolocation_lat,
        CAST(geolocation_lng AS DOUBLE) as geolocation_lng,
        translate(LOWER(TRIM(geolocation_city)), 'áàâãéèêíïóôõúüç', 'aaaaeeeiiooouuc') AS clean_city,
        INITCAP(TRIM(geolocation_city)) AS original_city,
        TRIM(UPPER(geolocation_state)) as geolocation_state,
        _source_file,
        _load_timestamp
    FROM live.bronze_geolocation
),
normalized_ibge AS (
    SELECT
        city_official,
        state,
        translate(LOWER(TRIM(city_official)), 'áàâãéèêíïóôõúüç', 'aaaaeeeiiooouuc') AS clean_city
    FROM olist.olist_layers.bronze_ibge_municipios
)
SELECT
    g.geolocation_zip_code_prefix,
    COALESCE(MAX(i.city_official), MAX(g.original_city)) as geolocation_city,
    AVG(g.geolocation_lat) as geolocation_lat,
    AVG(g.geolocation_lng) as geolocation_lng,
    COALESCE(MAX(i.state), MAX(g.geolocation_state)) as geolocation_state,
    collect_set(g._source_file) AS source_files,
    MAX(g._load_timestamp) AS latest_load_timestamp,
    current_timestamp() AS _silver_processing_timestamp
FROM cleaned_geolocation_bronze g
LEFT JOIN normalized_ibge i
    ON g.clean_city = i.clean_city
    AND g.geolocation_state = i.state
GROUP BY
    g.geolocation_zip_code_prefix,
    g.clean_city,
    g.geolocation_state;


-- Products: category names translated to English. Products without a category are removed
CREATE OR REFRESH MATERIALIZED VIEW silver_products AS
SELECT
    CAST(p.product_id AS STRING) AS product_id,
    INITCAP(REPLACE(t.product_category_name_english, '_', ' ')) AS product_category_name,
    CAST(p.product_name_length AS INT) AS product_name_length,
    CAST(p.product_description_length AS INT) AS product_description_length,
    CAST(p.product_photos_qty AS INT) AS product_photos_qty,
    CAST(p.product_weight_g AS DECIMAL(10, 2)) AS product_weight_g,
    CAST(p.product_length_cm AS DECIMAL(10, 2)) AS product_length_cm,
    CAST(p.product_height_cm AS DECIMAL(10, 2)) AS product_height_cm,
    CAST(p.product_width_cm AS DECIMAL(10, 2)) AS product_width_cm,
    p._source_file,
    p._load_timestamp,
    current_timestamp() AS _silver_processing_timestamp
FROM live.bronze_products AS p
LEFT JOIN live.bronze_product_category_translation AS t
    ON p.product_category_name = t.product_category_name
WHERE p.product_category_name IS NOT NULL
  AND p.product_id IS NOT NULL;


-- Sellers: same city cleaning as customers
CREATE OR REFRESH MATERIALIZED VIEW silver_sellers AS
WITH normalized_sellers AS (
    SELECT 
        CAST(seller_id AS STRING) AS seller_id,
        LPAD(CAST(seller_zip_code_prefix AS STRING), 5, '0') AS seller_zip_code_prefix,
        seller_city, 
        seller_state, 
        translate(LOWER(TRIM(seller_city)), 'áàâãéèêíïóôõúüç', 'aaaaeeeiiooouuc') AS clean_city,
        _source_file,
        _load_timestamp
    FROM live.bronze_sellers
),
normalized_ibge AS (
    SELECT 
        city_official,
        state,
        translate(LOWER(TRIM(city_official)), 'áàâãéèêíïóôõúüç', 'aaaaeeeiiooouuc') AS clean_city
    FROM olist.olist_layers.bronze_ibge_municipios
)
SELECT
    s.seller_id,
    s.seller_zip_code_prefix,
    COALESCE(i.city_official, s.seller_city) AS seller_city,
    COALESCE(i.state, s.seller_state) AS seller_state,
    s._source_file,
    s._load_timestamp,
    current_timestamp() AS _silver_processing_timestamp
FROM normalized_sellers s
LEFT JOIN normalized_ibge i
    ON s.clean_city = i.clean_city
    AND s.seller_state = i.state
WHERE s.seller_id IS NOT NULL;

-- =====================================================================
-- FACT TABLES
-- =====================================================================

-- Reviews: some orders have duplicate reviews; keep one row per identical review (ROW_NUMBER).
-- is_single_review = 1 when the order has only one review
CREATE OR REFRESH MATERIALIZED VIEW silver_order_reviews AS
WITH Deduplication AS (
    SELECT
        CAST(review_id AS STRING) AS review_id,
        CAST(order_id AS STRING) AS order_id,
        CAST(review_score AS INT) AS review_score,
        review_comment_title,   
        review_comment_message, 
        CAST(review_creation_date AS TIMESTAMP) AS review_creation_date,
        CAST(review_answer_timestamp AS TIMESTAMP) AS review_answer_timestamp,
        _source_file,
        _load_timestamp,
        ROW_NUMBER() OVER (
            PARTITION BY
                order_id,
                review_score,
                review_comment_title,
                review_comment_message,
                review_creation_date
            ORDER BY review_id
        ) as rn,
        COUNT(*) OVER (PARTITION BY order_id) as total_order_reviews
    FROM live.bronze_order_reviews
)
SELECT
    review_id,
    order_id,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_date,
    review_answer_timestamp,
    CASE WHEN total_order_reviews = 1 THEN 1 ELSE 0 END AS is_single_review,
    _source_file,
    _load_timestamp,
    current_timestamp() AS _silver_processing_timestamp
FROM Deduplication
WHERE rn = 1;

-- Orders: text dates converted to timestamps; orders without order or customer ID removed
CREATE OR REFRESH STREAMING TABLE silver_orders AS
SELECT
  CAST(order_id AS STRING) AS order_id,
  CAST(customer_id AS STRING) AS customer_id,
  order_status, 
  CAST(order_purchase_timestamp AS TIMESTAMP) AS order_purchase_timestamp,
  CAST(order_approved_at AS TIMESTAMP) AS order_approved_at,
  CAST(order_delivered_carrier_date AS TIMESTAMP) AS order_delivered_carrier_date,
  CAST(order_delivered_customer_date AS TIMESTAMP) AS order_delivered_customer_date,
  CAST(order_estimated_delivery_date AS TIMESTAMP) AS order_estimated_delivery_date,
  _source_file,
  _load_timestamp,
  current_timestamp() AS _silver_processing_timestamp
FROM STREAM(live.bronze_orders)
WHERE order_id IS NOT NULL AND customer_id IS NOT NULL;



-- Order items: prices as decimals; invalid rows removed (negative price or freight,
-- missing IDs). total_item_value = price + freight
CREATE OR REFRESH STREAMING TABLE silver_order_items
AS
SELECT
  CAST(order_id AS STRING) AS order_id,
  CAST(order_item_id AS INT) AS order_item_id,
  CAST(product_id AS STRING) AS product_id,
  CAST(seller_id AS STRING) AS seller_id,
  CAST(shipping_limit_date AS TIMESTAMP) AS shipping_limit_timestamp,
  CAST(price AS DECIMAL(10, 2)) AS price,
  CAST(freight_value AS DECIMAL(10, 2)) AS freight_value,
  _source_file,
  _load_timestamp,
  (CAST(price AS DECIMAL(10, 2)) + CAST(freight_value AS DECIMAL(10, 2))) AS total_item_value,
  current_timestamp() AS _silver_processing_timestamp
FROM STREAM(live.bronze_order_items)
WHERE order_id IS NOT NULL
  AND CAST(order_item_id AS INT) > 0
  AND product_id IS NOT NULL
  AND CAST(price AS DECIMAL(10, 2)) >= 0
  AND CAST(freight_value AS DECIMAL(10, 2)) >= 0;


-- Payments: readable payment labels.
-- Data quality rule: rows without order_id are dropped and counted in the pipeline metrics
CREATE OR REFRESH STREAMING TABLE silver_order_payments
(CONSTRAINT valid_order_id EXPECT (order_id IS NOT NULL) ON VIOLATION DROP ROW)
AS
SELECT
  CAST(order_id AS STRING) AS order_id,
  CAST(payment_sequential AS INT) AS payment_sequential,
  CASE payment_type 
    WHEN 'credit_card'   THEN 'Credit Card'
    WHEN 'debit_card'    THEN 'Debit Card'
    WHEN 'voucher'       THEN 'Voucher'
    WHEN 'boleto'        THEN 'Bank Slip (Boleto)'
    WHEN 'not_defined'   THEN 'Not Defined'
    ELSE INITCAP(REPLACE(payment_type, '_', ' '))
  END AS payment_type,
  CAST(payment_installments AS INT) AS payment_installments,
  CAST(payment_value AS DECIMAL(10, 2)) AS payment_value, 
  _source_file,
  _load_timestamp,
  current_timestamp() AS _silver_processing_timestamp
FROM STREAM(live.bronze_order_payments);