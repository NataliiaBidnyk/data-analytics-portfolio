-- =====================================================================
-- BRONZE LAYER – raw data
-- Loads the 9 Olist CSV files from the volume /Volumes/olist/bronze/raw_files
-- into streaming tables.
--
-- Same pattern for every table:
--   * All columns are read as text (no type guessing), so nothing is lost
--     or changed on load. Types are fixed in the silver layer.
--   * New files are picked up automatically on the next run (incremental load).
--   * _source_file and _load_timestamp show where and when each row was loaded.
-- =====================================================================

-- Customers: one customer_id per order; customer_unique_id identifies the real customer
CREATE OR REFRESH STREAMING TABLE bronze_customers AS
SELECT
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    customer_city,
    customer_state,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/customers',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            customer_id STRING, 
            customer_unique_id STRING, 
            customer_zip_code_prefix STRING, 
            customer_city STRING, 
            customer_state STRING
        '
    );

-- Geolocation: coordinates per zip code (one zip code can have many rows)
CREATE OR REFRESH STREAMING TABLE bronze_geolocation AS
SELECT
    geolocation_zip_code_prefix,
    geolocation_lat,
    geolocation_lng,
    geolocation_city,
    geolocation_state,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/geolocation',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            geolocation_zip_code_prefix STRING, 
            geolocation_lat STRING, 
            geolocation_lng STRING, 
            geolocation_city STRING, 
            geolocation_state STRING
        '
    );

-- Order items: one row per product line in an order (key: order_id + order_item_id)
CREATE OR REFRESH STREAMING TABLE bronze_order_items AS
SELECT
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/order_items',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            order_id STRING, 
            order_item_id STRING, 
            product_id STRING, 
            seller_id STRING, 
            shipping_limit_date STRING, 
            price STRING, 
            freight_value STRING
        '
    );

-- Payments: one row per payment; an order paid with several methods has several rows
CREATE OR REFRESH STREAMING TABLE bronze_order_payments AS
SELECT
    order_id,
    payment_sequential,
    payment_type,
    payment_installments,
    payment_value,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/order_payments',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            order_id STRING, 
            payment_sequential STRING, 
            payment_type STRING, 
            payment_installments STRING, 
            payment_value STRING
        '
    );

-- Reviews: read as multi-line CSV, because review comments can contain line breaks
CREATE OR REFRESH STREAMING TABLE bronze_order_reviews AS
SELECT
    review_id,
    order_id,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_date,
    review_answer_timestamp,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/order_reviews',
        format => 'csv',
        header => true,
        inferSchema => false,
        multiLine => true,
        quote => '"',
        escape => '"',
        schema => '
            review_id STRING, 
            order_id STRING, 
            review_score STRING, 
            review_comment_title STRING, 
            review_comment_message STRING, 
            review_creation_date STRING, 
            review_answer_timestamp STRING
        '
    );

-- Orders: one row per order, with status and all delivery dates
CREATE OR REFRESH STREAMING TABLE bronze_orders AS
SELECT
    order_id,
    customer_id,
    order_status,
    order_purchase_timestamp,
    order_approved_at,
    order_delivered_carrier_date,
    order_delivered_customer_date,
    order_estimated_delivery_date,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/orders',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            order_id STRING, 
            customer_id STRING, 
            order_status STRING, 
            order_purchase_timestamp STRING, 
            order_approved_at STRING, 
            order_delivered_carrier_date STRING, 
            order_delivered_customer_date STRING, 
            order_estimated_delivery_date STRING
        '
    );

-- Products: category (in Portuguese) and product size and weight
CREATE OR REFRESH STREAMING TABLE bronze_products AS
SELECT
    product_id,
    product_category_name,
    product_name_length,
    product_description_length,
    product_photos_qty,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/products',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            product_id STRING, 
            product_category_name STRING, 
            product_name_length STRING, 
            product_description_length STRING, 
            product_photos_qty STRING, 
            product_weight_g STRING, 
            product_length_cm STRING, 
            product_height_cm STRING, 
            product_width_cm STRING
        '
    );

-- Sellers: one row per seller, with location
CREATE OR REFRESH STREAMING TABLE bronze_sellers AS
SELECT
    seller_id,
    seller_zip_code_prefix,
    seller_city,
    seller_state,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/sellers',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            seller_id STRING, 
            seller_zip_code_prefix STRING, 
            seller_city STRING, 
            seller_state STRING
        '
    );

-- Category translation: Portuguese category names → English
CREATE OR REFRESH STREAMING TABLE bronze_product_category_translation AS
SELECT
    product_category_name,
    product_category_name_english,
    _metadata.file_name AS _source_file,
    current_timestamp() AS _load_timestamp
FROM 
    STREAM read_files(
        '/Volumes/olist/bronze/raw_files/product_category_name_translation',
        format => 'csv',
        header => true,
        inferSchema => false,
        schema => '
            product_category_name STRING, 
            product_category_name_english STRING
        '
    );