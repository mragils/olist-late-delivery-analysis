-- 01_clean.sql

CREATE OR REPLACE TABLE orders AS SELECT * FROM 'data/olist_orders_dataset.csv';
CREATE OR REPLACE TABLE customers AS SELECT * FROM 'data/olist_customers_dataset.csv';
CREATE OR REPLACE TABLE items AS SELECT * FROM 'data/olist_order_items_dataset.csv';
CREATE OR REPLACE TABLE reviews AS SELECT * FROM 'data/olist_order_reviews_dataset.csv';
CREATE OR REPLACE TABLE sellers AS SELECT * FROM 'data/olist_sellers_dataset.csv';
CREATE OR REPLACE TABLE products AS SELECT * FROM 'data/olist_products_dataset.csv';
CREATE OR REPLACE TABLE category AS SELECT * FROM 'data/product_category_name_translation.csv';

-- Columns and rows of each table
DESCRIBE orders;
DESCRIBE customers;
DESCRIBE items;
DESCRIBE reviews;
DESCRIBE sellers;
DESCRIBE products;
DESCRIBE category;

SELECT
    (SELECT COUNT(*) FROM orders) AS orders,
    (SELECT COUNT(*) FROM customers) AS customers,
    (SELECT COUNT(*) FROM items) AS items,
    (SELECT COUNT(*) FROM reviews) AS reviews,
    (SELECT COUNT(*) FROM sellers) AS sellers,
    (SELECT COUNT(*) FROM products) AS products;
-- Result: 99,441 orders, 99,441 customers, 112,650 items, 99,224 reviews, 3,095 sellers, 32,951 products.

-- 1. Duplicate ids, bad values and date errors
SELECT
    (SELECT COUNT(*) - COUNT(DISTINCT order_id) FROM orders) AS dup_orders,
    (SELECT COUNT(*) - COUNT(DISTINCT customer_id) FROM customers) AS dup_customers,
    (SELECT COUNT(*) - COUNT(DISTINCT seller_id) FROM sellers) AS dup_sellers,
    (SELECT COUNT(*) - COUNT(DISTINCT (order_id, order_item_id)) FROM items) AS dup_items,
    (SELECT COUNT(*)
     FROM reviews
     WHERE review_score IS NULL OR review_score NOT BETWEEN 1 AND 5) AS bad_scores,
    (SELECT COUNT(*)
     FROM orders
     WHERE order_delivered_customer_date < order_purchase_timestamp) AS delivered_before_order,
    (SELECT COUNT(*)
     FROM items i
     LEFT JOIN products p USING (product_id)
     LEFT JOIN category c USING (product_category_name)
     WHERE c.product_category_name_english IS NULL) AS items_no_category;
-- Result: no duplicate ids, all scores are 1 to 5, no date errors, and 1,627 of 112,650 items have no category.

-- 2. Orders and status
SELECT
    order_status,
    COUNT(*) AS orders
FROM orders
GROUP BY 1
ORDER BY 2 DESC;
-- Result: 96,478 of the 99,441 orders are delivered, the rest are shipped, canceled, etc.

-- 3. Delivered orders with no delivery date, and delivered orders with no review
SELECT
    COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS no_date,
    COUNT(*) FILTER (WHERE order_id NOT IN (SELECT order_id FROM reviews)) AS no_review
FROM orders
WHERE order_status = 'delivered';
-- Result: 8 have no delivery date and 646 have no review. Both are left out.

-- 4. Orders with more than one review, and more than one seller
SELECT
    (SELECT COUNT(*)
     FROM (SELECT 1 FROM reviews GROUP BY order_id HAVING COUNT(*) > 1)) AS multi_review,
    (SELECT COUNT(*)
     FROM (SELECT 1 FROM items GROUP BY order_id HAVING COUNT(DISTINCT seller_id) > 1)) AS multi_seller;
-- Result: 547 orders have more than 1 review (latest kept) and 1,278 have 2+ sellers (left out of the seller analysis).

-- 5. One review per order: the latest
CREATE OR REPLACE TABLE review_1 AS
SELECT
    order_id,
    review_score
FROM (
    SELECT
        order_id,
        review_score,
        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY review_creation_date DESC, review_answer_timestamp DESC
        ) AS rn
    FROM reviews
)
WHERE rn = 1;

SELECT * FROM review_1 LIMIT 10;

-- 6. One seller, one category and the order value per order
CREATE OR REPLACE TABLE item_1 AS
SELECT
    i.order_id,
    MIN(i.seller_id) AS seller_id,
    COUNT(DISTINCT i.seller_id) = 1 AS one_seller,
    ROUND(SUM(i.price + i.freight_value), 2) AS order_value,
    ARG_MIN(c.product_category_name_english, i.order_item_id) AS category
FROM items i
LEFT JOIN products p USING (product_id)
LEFT JOIN category c USING (product_category_name)
GROUP BY i.order_id;

SELECT * FROM item_1 LIMIT 10;

-- 7. The order table used for all analysis
CREATE OR REPLACE TABLE orders_n AS
WITH base_orders AS (
    SELECT
        o.order_id,
        o.order_purchase_timestamp,
        o.order_estimated_delivery_date::DATE AS est_date,
        o.order_delivered_customer_date::DATE AS deliv_date,
        cu.customer_unique_id,
        cu.customer_state,
        r.review_score,
        i.one_seller,
        i.seller_id,
        i.category,
        i.order_value,
        s.seller_state
    FROM orders o
    JOIN customers cu USING (customer_id)
    JOIN review_1 r USING (order_id)
    JOIN item_1 i USING (order_id)
    LEFT JOIN sellers s ON s.seller_id = i.seller_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT
    order_id,
    customer_unique_id,
    customer_state,
    STRFTIME(order_purchase_timestamp, '%Y-%m') AS month,
    DATE_DIFF('day', est_date, deliv_date) AS days_late,
    DATE_DIFF('day', order_purchase_timestamp::DATE, deliv_date) AS days_total,
    DATE_DIFF('day', est_date, deliv_date) > 0 AS is_late,
    review_score,
    review_score <= 2 AS is_low,
    CASE WHEN one_seller THEN seller_id END AS seller_id,
    CASE WHEN one_seller THEN seller_state END AS seller_state,
    category,
    order_value
FROM base_orders;

SELECT * FROM orders_n LIMIT 10;

SELECT
    STRFTIME((MIN(month) || '-01')::DATE, '%b %Y') AS start_period,
    STRFTIME((MAX(month) || '-01')::DATE, '%b %Y') AS end_period
FROM orders_n;
-- Result: Sep 2016 to Aug 2018.

SELECT COUNT(*) AS orders, COUNT(DISTINCT customer_unique_id) AS customers FROM orders_n;
-- Result: 95,824 orders from 92,747 customers.