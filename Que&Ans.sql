# Customer Analysis

-- 1. Find the total number of unique customers 
use retail;
SELECT COUNT(DISTINCT customer_id) FROM customers;

-- 2. Identify the top 5 states with the highest number of customers.
SELECT customer_state, COUNT(*) AS Count
FROM customers
GROUP BY customer_state
ORDER BY Count DESC
LIMIT 5;

-- Customers with more than 1 order
SELECT
COUNT(DISTINCT CASE WHEN cnt > 1 THEN customer_id END) AS repeat_customers,
COUNT(DISTINCT customer_id) AS total_customers,
COUNT(DISTINCT CASE WHEN cnt > 1 THEN customer_id END) * 100.0 /
COUNT(DISTINCT customer_id) AS retention_rate
FROM (
    SELECT customer_id, COUNT(*) AS cnt
    FROM orders
    GROUP BY customer_id
) t;

-- Find customers who gave the lowest review scores more than twice.
SELECT c.*
FROM customers c, orders o, order_review r
WHERE c.customer_id = o.customer_id
AND o.order_id = r.order_id
AND r.review_score = 1
GROUP BY c.customer_id
HAVING COUNT(*) > 2;

#Order & Delivery Analysis

-- 1. Count the total number of delivered vs. canceled orders.
SELECT order_status, COUNT(*) AS Count
FROM orders
GROUP BY order_status;
 
-- 2. Calculate the average delivery time for delivered orders.
SELECT AVG(DATEDIFF(order_delivered_customer_date, order_purchase_timestamp)) as average_delivery_time
FROM orders
WHERE order_status='delivered';

-- 3. Identify the top 5 cities with the fastest delivery times.
SELECT c.customer_city,
       ROUND(AVG(TIMESTAMPDIFF(SECOND,
         STR_TO_DATE(o.order_purchase_timestamp, '%Y-%m-%d %H:%i:%s'),
         STR_TO_DATE(o.order_delivered_customer_date, '%Y-%m-%d %H:%i:%s')
       )/86400.0), 2) AS avg_delivery_days,
       COUNT(*) AS orders_count
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_delivered_customer_date IS NOT NULL
  AND o.order_status = 'delivered'
GROUP BY c.customer_city
HAVING COUNT(*) >= 10   -- optional: require min sample size
ORDER BY avg_delivery_days ASC
LIMIT 5;

-- 4. Determine the percentage of orders delivered late vs. estimated date. - Find the month with the maximum number of orders.
-- Late delivery percentage
SELECT
COUNT(CASE 
        WHEN order_delivered_customer_date > order_estimated_delivery_date 
        THEN 1 END) AS late_deliveries,
COUNT(*) AS delivered_orders,
COUNT(CASE 
        WHEN order_delivered_customer_date > order_estimated_delivery_date 
        THEN 1 END) * 100.0 / COUNT(*) AS late_percentage
FROM orders
WHERE order_status = 'delivered';


-- Month with maximum orders
SELECT 
DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS month_year,
COUNT(*) AS total_orders
FROM orders
GROUP BY month_year
ORDER BY total_orders DESC
LIMIT 1;

# Product & Category Analysis.


-- 1. Find the top 10 most sold product categories.
SELECT p.`product category`, COUNT(*) as Count
FROM order_item oi, products p
WHERE oi.product_id=p.product_id
GROUP BY p.`product category`
ORDER BY 2 DESC
LIMIT 10;

-- 2. Calculate average weight, length, height, and width for products in each category.
SELECT `product category`,
ROUND(AVG(product_weight_g), 2) AS avg_weight,
ROUND(AVG(product_length_cm), 2) AS avg_length,
ROUND(AVG(product_height_cm), 2) AS avg_height,
ROUND(AVG(product_width_cm), 2) AS avg_width
FROM products
GROUP BY `product category`;

-- Identify products with the highest freight-to-price ratio.
SELECT 
oi.product_id,
p.`product category`,
AVG(oi.freight_value / oi.price) AS freight_to_price_ratio
FROM order_item oi, products p
WHERE oi.product_id = p.product_id
AND oi.price > 0
GROUP BY oi.product_id, p.`product category`
ORDER BY freight_to_price_ratio DESC
LIMIT 20;

-- 3. Find the top 3 products (by revenue) in each category.
SELECT p.`product category`, oi.product_id,
SUM(oi.price) AS revenue
FROM order_item oi
JOIN products p ON oi.product_id = p.product_id
GROUP BY p.`product category`, oi.product_id
ORDER BY revenue DESC;

# Payment & Revenue 


-- 1. Find the most common payment type.
SELECT payment_type, COUNT(*) AS Count
FROM payments
GROUP BY payment_type
ORDER BY Count DESC;

-- 2. Calculate revenue by payment type.
SELECT payment_type, SUM(payment_value) AS total_revenue
FROM payments
GROUP BY payment_type;


-- 3. Determine the average number of installments for credit card payments.
SELECT ROUND(AVG(payment_installments),2) AS avg_installments
FROM payments
WHERE LOWER(payment_type) LIKE '%credit%';

-- Find the top 5 highest-value orders and their payment details.
SELECT 
o.order_id,
o.customer_id,
o.order_status,
SUM(p.payment_value) AS total_order_value,
GROUP_CONCAT(p.payment_type) AS payment_type,
GROUP_CONCAT(p.payment_installments) AS installments
FROM orders o
JOIN payments p ON o.order_id = p.order_id
GROUP BY o.order_id, o.customer_id, o.order_status
ORDER BY total_order_value DESC
LIMIT 5;

# Review Analysis
-- 1. Find the average review score per product category.
SELECT p.`product category`, AVG(r.review_score)
FROM products p, order_item oi, order_review r
WHERE p.product_id=oi.product_id AND oi.order_id=r.order_id
GROUP BY p.`product category`;

-- 2. Identify sellers consistently receiving reviews below 3.
SELECT s.*
FROM sellers s, order_item oi, order_review r
WHERE s.seller_id = oi.seller_id
AND oi.order_id = r.order_id
GROUP BY s.seller_id
HAVING AVG(r.review_score) < 3;

-- 3. Determine if there is a correlation between delivery time and review score.
WITH t AS (
  SELECT
    r.review_score,
    TIMESTAMPDIFF(SECOND,
      STR_TO_DATE(o.order_purchase_timestamp, '%Y-%m-%d %H:%i:%s'),
      STR_TO_DATE(o.order_delivered_customer_date, '%Y-%m-%d %H:%i:%s')
    )/86400.0 AS delivery_days
  FROM order_review r
  JOIN orders o ON r.order_id = o.order_id
  WHERE o.order_delivered_customer_date IS NOT NULL
)
SELECT
  ROUND(
    (
      SUM((delivery_days - (SELECT AVG(delivery_days) FROM t)) * (review_score - (SELECT AVG(review_score) FROM t)))
    ) / 
    (SQRT(SUM(POWER(delivery_days - (SELECT AVG(delivery_days) FROM t), 2))) * SQRT(SUM(POWER(review_score - (SELECT AVG(review_score) FROM t), 2)))),
  4) AS pearson_corr
FROM t;

-- Find the distribution of review scores across states.
SELECT c.customer_state, r.review_score, COUNT(*) AS Count
FROM order_review r
JOIN orders o ON r.order_id = o.order_id
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_state, r.review_score
ORDER BY c.customer_state, r.review_score;


# Seller & Location Analysis

-- 1. Count the number of sellers per state.
SELECT seller_state, COUNT(*) AS num_sellers
FROM sellers
GROUP BY seller_state
ORDER BY num_sellers DESC;

-- 2. Find sellers with the highest total sales revenue.
SELECT oi.seller_id, 
       s.seller_city, 
       s.seller_state, 
       ROUND(SUM(oi.price), 2) AS total_revenue
FROM order_item oi
JOIN sellers s ON oi.seller_id = s.seller_id
GROUP BY oi.seller_id, s.seller_city, s.seller_state
ORDER BY total_revenue DESC;

-- 3. Identify the top 5 cities with the highest seller density.
SELECT seller_city, COUNT(*) AS sellers_count
FROM sellers
GROUP BY seller_city
ORDER BY sellers_count DESC
LIMIT 5;

-- 4. Match customers and sellers by ZIP code to find local transactions.
SELECT c.customer_id,
       c.customer_unique_id,
       c.customer_zip_code_prefix,
       c.customer_city,
       c.customer_state
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_item oi ON o.order_id = oi.order_id
JOIN sellers s ON oi.seller_id = s.seller_id
WHERE c.customer_zip_code_prefix = s.seller_zip_code_prefix;


# Advanced Analytics

-- 1. Calculate monthly revenue growth and plot a trend line.
SELECT MONTH(order_purchase_timestamp), SUM(payment_value)
FROM orders o, payments p
WHERE o.order_id=p.order_id
GROUP BY 1;

SELECT 
    YEAR(o.order_purchase_timestamp) AS year,
    MONTH(o.order_purchase_timestamp) AS month,
    SUM(p.payment_value) AS monthly_revenue
FROM orders o
JOIN payments p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered'
GROUP BY year, month
ORDER BY year, month;

-- 2. Analyze customer purchase frequency (one-time vs. repeat). 
SELECT 
  SUM(order_count = 1) AS one_time_customers,
  SUM(order_count > 1) AS repeat_customers,
  COUNT(*) AS total_customers,
  ROUND(100.0 * SUM(order_count > 1) / COUNT(*), 2) AS repeat_pct
FROM (
  SELECT customer_id, COUNT(*) AS order_count
  FROM orders
  GROUP BY customer_id
) t;

-- Find the contribution percentage of each product category to overall revenue.
SELECT p.`product category` AS category,
       ROUND(SUM(oi.price), 2) AS revenue,
       ROUND(SUM(oi.price) * 100.0 / (SELECT SUM(price) FROM order_item), 2) AS pct_of_total
FROM order_item oi
JOIN products p ON oi.product_id = p.product_id
GROUP BY p.`product category`
ORDER BY revenue DESC;

-- Identify the top 3 sellers in each state by revenue.
SELECT seller_id, seller_state, seller_city, revenue
FROM (
  SELECT s.seller_id, s.seller_state, s.seller_city,
         ROUND(SUM(oi.price),2) AS revenue,
         ROW_NUMBER() OVER (PARTITION BY s.seller_state ORDER BY SUM(oi.price) DESC) AS rn
  FROM order_item oi
  JOIN sellers s ON oi.seller_id = s.seller_id
  GROUP BY s.seller_id, s.seller_state, s.seller_city
) t
WHERE rn <= 3
ORDER BY seller_state, revenue DESC;










 
 



 