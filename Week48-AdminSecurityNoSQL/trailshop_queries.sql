-- =====================================================================
-- TrailShop - query collection (Week 48)
-- Run after trailshop_final.sql:
--   psql -U postgres -d trailshop_final -f trailshop_queries.sql
--
-- Required techniques and where they are used:
--   multi-table joins (3+ tables) ... Q1, Q2, Q6, Q12
--   GROUP BY and HAVING ............. Q3, Q4
--   subqueries (correlated: Q6, Q11) . Q5, Q6, Q11
--   CTE ............................. Q7
--   CASE expressions ................ Q8
--   set operations .................. Q9, Q10
-- =====================================================================


-- Q1. Order lines with customer, product and line total (4 tables).
--     Shows who bought what, and the price that was paid at the time.
SELECT o.order_id,
       c.first_name || ' ' || c.last_name  AS customer,
       p.name                             AS product,
       oi.quantity,
       oi.unit_price,
       oi.quantity * oi.unit_price        AS line_total
FROM orders o
JOIN customers c   ON c.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id  = o.order_id
JOIN products p    ON p.product_id  = oi.product_id
ORDER BY o.order_id, p.name;


-- Q2. Revenue per category, cancelled orders excluded (4 tables).
SELECT cat.name                           AS category,
       SUM(oi.quantity)                   AS units_sold,
       SUM(oi.quantity * oi.unit_price)   AS revenue
FROM order_items oi
JOIN orders o      ON o.order_id    = oi.order_id
JOIN products p    ON p.product_id  = oi.product_id
JOIN categories cat ON cat.category_id = p.category_id
WHERE o.status <> 'cancelled'
GROUP BY cat.name
ORDER BY revenue DESC;


-- Q3. Customers who have placed at least 2 orders (GROUP BY + HAVING).
SELECT c.first_name || ' ' || c.last_name AS customer,
       COUNT(*)                           AS orders_placed,
       MAX(o.order_date)::date            AS latest_order
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.first_name, c.last_name
HAVING COUNT(*) >= 2
ORDER BY orders_placed DESC, customer;


-- Q4. Categories whose sales are above 300 EUR, cancelled orders excluded
--     (GROUP BY + HAVING on SUM).
SELECT cat.name                           AS category,
       SUM(oi.quantity * oi.unit_price)   AS revenue
FROM order_items oi
JOIN orders o       ON o.order_id   = oi.order_id
JOIN products p     ON p.product_id = oi.product_id
JOIN categories cat ON cat.category_id = p.category_id
WHERE o.status <> 'cancelled'
GROUP BY cat.name
HAVING SUM(oi.quantity * oi.unit_price) > 300
ORDER BY revenue DESC;


-- Q5. Products that cost more than the average product (scalar subquery).
SELECT name, price
FROM products
WHERE price > (SELECT AVG(price) FROM products)
ORDER BY price DESC;


-- Q6. CORRELATED subquery: products that cost more than the average
--     price of their own category (the inner query uses p.category_id
--     from the outer row). The join to categories makes it 3 tables.
SELECT p.name         AS product,
       cat.name       AS category,
       p.price,
       ROUND((SELECT AVG(p2.price) FROM products p2
              WHERE p2.category_id = p.category_id), 2) AS category_average
FROM products p
JOIN categories cat ON cat.category_id = p.category_id
WHERE p.price > (SELECT AVG(p2.price) FROM products p2
                 WHERE p2.category_id = p.category_id)
ORDER BY cat.name, p.price DESC;


-- Q7. CTE: total of every order first, then the customers ranked by how
--     much they have spent on orders that were not cancelled.
WITH order_totals AS (
    SELECT o.order_id,
           o.customer_id,
           SUM(oi.quantity * oi.unit_price) AS order_total
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status <> 'cancelled'
    GROUP BY o.order_id, o.customer_id
)
SELECT c.first_name || ' ' || c.last_name AS customer,
       COUNT(*)                           AS orders,
       SUM(t.order_total)                 AS total_spent,
       RANK() OVER (ORDER BY SUM(t.order_total) DESC) AS spending_rank
FROM order_totals t
JOIN customers c ON c.customer_id = t.customer_id
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY spending_rank;


-- Q8. CASE: group every order by its size.
SELECT order_id,
       order_total,
       CASE
           WHEN order_total >= 400 THEN 'Large'
           WHEN order_total >= 150 THEN 'Medium'
           ELSE 'Small'
       END AS order_size
FROM (SELECT oi.order_id, SUM(oi.quantity * oi.unit_price) AS order_total
      FROM order_items oi
      GROUP BY oi.order_id) AS totals
ORDER BY order_total DESC;


-- Q9. INTERSECT: products that were bought by both Anna (1) and Mikko (2).
SELECT p.name
FROM products p
JOIN order_items oi ON oi.product_id = p.product_id
JOIN orders o       ON o.order_id    = oi.order_id
WHERE o.customer_id = 1
INTERSECT
SELECT p.name
FROM products p
JOIN order_items oi ON oi.product_id = p.product_id
JOIN orders o       ON o.order_id    = oi.order_id
WHERE o.customer_id = 2;


-- Q10. EXCEPT: products that have never been ordered
--      (the same result as the view v_never_ordered).
SELECT product_id, name FROM products
EXCEPT
SELECT p.product_id, p.name
FROM products p
JOIN order_items oi ON oi.product_id = p.product_id
ORDER BY product_id;


-- Q11. CORRELATED subquery with NOT EXISTS: orders that are not cancelled
--      but have no payment yet.
SELECT o.order_id, o.order_date::date AS order_date, o.status
FROM orders o
WHERE o.status <> 'cancelled'
  AND NOT EXISTS (SELECT 1 FROM payments pay WHERE pay.order_id = o.order_id)
ORDER BY o.order_id;


-- Q12. Check that every payment equals the total of its order
--      (customers, orders and two aggregated subqueries). The totals are
--      calculated separately first, so the joins cannot multiply rows.
--      An empty result means the data is consistent.
SELECT o.order_id,
       c.last_name,
       pay.paid,
       tot.order_total
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
JOIN (SELECT order_id, SUM(amount) AS paid
      FROM payments GROUP BY order_id) AS pay ON pay.order_id = o.order_id
JOIN (SELECT order_id, SUM(quantity * unit_price) AS order_total
      FROM order_items GROUP BY order_id) AS tot ON tot.order_id = o.order_id
WHERE pay.paid <> tot.order_total;


-- Q13. The views: the five best customers and the product catalog
--      with its stock status.
SELECT * FROM v_customer_summary ORDER BY total_spent DESC LIMIT 5;

SELECT product_name, category_name, stock_status
FROM v_product_catalog
ORDER BY stock_status, product_name;
