-- =====================================================================
-- TrailShop - final project script (Week 48)
-- PostgreSQL 14+ (written and tested on PostgreSQL 16)
--
-- How to run (in PowerShell, from the folder of this file):
--   psql -U postgres -c "CREATE DATABASE trailshop_final;"
--   psql -U postgres -d trailshop_final -f trailshop_final.sql
--
-- The script can be run again: it first drops its own tables and views.
-- It does NOT touch any other database.
--
-- Contents
--   1. Tables, constraints and relationships
--   2. Sample data (at least 5 rows in every table)
--   3. Views
--   4. Indexes (with justification)
--   5. Roles and privileges
--   6. Transaction demonstrations
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Clean start (safe to re-run)
-- ---------------------------------------------------------------------
DROP VIEW  IF EXISTS v_customer_summary, v_monthly_revenue, v_never_ordered, v_product_catalog;
DROP TABLE IF EXISTS payments, order_items, orders, product_categories, products, customers, categories CASCADE;

-- ---------------------------------------------------------------------
-- 1. Tables, constraints and relationships
-- ---------------------------------------------------------------------

-- Product categories (strong entity)
CREATE TABLE categories (
    category_id  SERIAL       PRIMARY KEY,
    name         VARCHAR(100) NOT NULL UNIQUE,
    description  TEXT
);

-- Customers (strong entity). The address of the Week 38 model was left out
-- of the final schema: the shop only needs contact details at this stage.
CREATE TABLE customers (
    customer_id  SERIAL       PRIMARY KEY,
    first_name   VARCHAR(100) NOT NULL,
    last_name    VARCHAR(100) NOT NULL,
    email        VARCHAR(255) NOT NULL UNIQUE,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    phone        VARCHAR(20)                              -- optional
);

-- Products. Price and stock may never be negative or zero/negative.
CREATE TABLE products (
    product_id    SERIAL        PRIMARY KEY,
    name          VARCHAR(200)  NOT NULL,
    description   TEXT,
    price         NUMERIC(10,2) NOT NULL CONSTRAINT products_price_check CHECK (price > 0),
    stock         INTEGER       NOT NULL DEFAULT 0 CONSTRAINT products_stock_check CHECK (stock >= 0),
    category_id   INTEGER       NOT NULL REFERENCES categories(category_id),
    created_at    TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    weight_grams  INTEGER       CONSTRAINT chk_products_weight CHECK (weight_grams > 0)   -- optional
);

-- Junction table: a product can be listed in many categories (M:N).
-- Deleting a product removes its category links.
CREATE TABLE product_categories (
    product_id   INTEGER NOT NULL REFERENCES products(product_id) ON DELETE CASCADE,
    category_id  INTEGER NOT NULL REFERENCES categories(category_id),
    PRIMARY KEY (product_id, category_id)
);

-- Orders: every order belongs to exactly one customer.
CREATE TABLE orders (
    order_id      SERIAL      PRIMARY KEY,
    customer_id   INTEGER     NOT NULL REFERENCES customers(customer_id),
    order_date    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status        VARCHAR(20) NOT NULL DEFAULT 'pending'
                  CONSTRAINT orders_status_check
                  CHECK (status IN ('pending', 'shipped', 'delivered', 'cancelled')),
    shipped_date  DATE
);

-- Order lines. unit_price is a snapshot of the price at the time of the
-- order, so later price changes do not change old orders.
-- Deleting an order deletes its lines (ON DELETE CASCADE).
CREATE TABLE order_items (
    order_item_id  SERIAL        PRIMARY KEY,
    order_id       INTEGER       NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id     INTEGER       NOT NULL REFERENCES products(product_id),
    quantity       INTEGER       NOT NULL CONSTRAINT order_items_quantity_check CHECK (quantity > 0),
    unit_price     NUMERIC(10,2) NOT NULL CONSTRAINT order_items_unit_price_check CHECK (unit_price > 0)
);

-- Payments: one order can be paid in one or more payments.
CREATE TABLE payments (
    payment_id  SERIAL        PRIMARY KEY,
    order_id    INTEGER       NOT NULL REFERENCES orders(order_id),
    amount      NUMERIC(10,2) NOT NULL CHECK (amount > 0),
    method      VARCHAR(30),
    paid_at     TIMESTAMP     DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------
-- 2. Sample data
-- ---------------------------------------------------------------------

-- 5 categories (ids 1-5 in this order)
INSERT INTO categories (name, description) VALUES
    ('Footwear',    'Hiking boots, trail runners, and sandals'),
    ('Backpacks',   'Day packs, overnight packs, and expedition packs'),
    ('Tents',       'One-person to family-size tents'),
    ('Clothing',    'Outdoor clothing for all seasons'),
    ('Accessories', 'Water bottles, headlamps, trekking poles');

-- 6 customers (ids 1-6)
INSERT INTO customers (first_name, last_name, email, phone, created_at) VALUES
    ('Anna',  'Virtanen',  'anna.v@email.com',   '+358401234567', '2026-10-07 14:23:42+03'),
    ('Mikko', 'Korhonen',  'mikko.k@email.com',  NULL,            '2026-10-07 14:23:42+03'),
    ('Sara',  'Makinen',   'sara.new@email.com', '+358451112233', '2026-10-07 14:23:42+03'),
    ('Juha',  'Nieminen',  'juha.n@email.com',   NULL,            '2026-10-07 14:23:42+03'),
    ('Liisa', 'Heikkinen', 'liisa.h@email.com',  '+358409998877', '2026-11-02 10:15:00+02'),
    ('Eero',  'Laine',     'eero.l@email.com',   NULL,            '2026-11-15 16:40:00+02');

-- 10 products (ids 1-10)
INSERT INTO products (name, description, price, stock, category_id, weight_grams, created_at) VALUES
    ('TrailMaster X4',     'Hiking boot with Gore-Tex lining',  164.99, 25, 1, 1450, '2026-10-07 14:23:53+03'),
    ('LiteStep Pro',       'Lightweight trail runner',            98.99, 40, 1,  620, '2026-10-07 14:23:53+03'),
    ('Summit 45L',         'Multi-day hiking backpack',          199.99, 15, 2, 1900, '2026-10-07 14:23:53+03'),
    ('DayTripper 20L',     'Compact day pack',                    59.99, 50, 2,  750, '2026-10-07 14:23:53+03'),
    ('CloudNest 2P',       'Two-person ultralight tent',         349.99, 10, 3, 1800, '2026-10-07 14:23:53+03'),
    ('StormShield 4P',     'Four-season family tent',            499.99,  5, 3, 5200, '2026-10-07 14:23:53+03'),
    ('ThermoLayer Jacket', 'Insulated mid-layer',                129.99, 30, 4,  540, '2026-10-07 14:23:53+03'),
    ('RainGuard Pro',      'Waterproof rain jacket',             179.99, 20, 4,  480, '2026-10-07 14:23:53+03'),
    ('HydroFlask 1L',      'Insulated water bottle',              34.99, 85, 5,  410, '2026-10-07 14:23:53+03'),
    ('LumaBeam 800',       'Rechargeable headlamp',               44.99, 60, 5,  120, '2026-10-07 14:23:53+03');

-- 10 product-category links
INSERT INTO product_categories (product_id, category_id) VALUES
    (1, 1), (2, 1), (3, 2), (4, 2), (5, 3), (6, 3), (7, 4), (8, 4), (9, 5), (10, 5);

-- 8 orders (ids 1-8)
INSERT INTO orders (customer_id, order_date, status, shipped_date) VALUES
    (1, '2026-10-07 14:24:05+03', 'delivered', '2026-10-09'),   -- 1
    (2, '2026-10-07 14:24:05+03', 'delivered', '2026-10-09'),   -- 2
    (1, '2026-10-07 14:24:05+03', 'pending',   NULL),           -- 3
    (3, '2026-10-07 14:24:05+03', 'delivered', '2026-10-10'),   -- 4
    (4, '2026-11-03 09:30:00+02', 'shipped',   '2026-11-04'),   -- 5
    (5, '2026-11-11 21:41:46+02', 'pending',   NULL),           -- 6
    (6, '2026-11-16 12:05:00+02', 'cancelled', NULL),           -- 7
    (2, '2026-12-01 18:20:00+02', 'delivered', '2026-12-03');   -- 8

-- 14 order lines. unit_price is the price at the time of the order
-- (order 1 shows the old price 149.99 of product 1; today it costs 164.99).
INSERT INTO order_items (order_id, product_id, quantity, unit_price) VALUES
    (1, 1,  1, 149.99),
    (1, 9,  2,  34.99),
    (2, 3,  1, 199.99),
    (2, 7,  1, 129.99),
    (3, 5,  1, 349.99),
    (4, 2,  1,  89.99),
    (4, 4,  1,  59.99),
    (4, 10, 1,  44.99),
    (5, 3,  1, 199.99),
    (5, 10, 1,  44.99),
    (6, 4,  1,  59.99),
    (6, 1,  2, 164.99),
    (6, 9,  3,  34.99),
    (7, 5,  1, 349.99),
    (8, 10, 2,  44.99),
    (8, 9,  1,  34.99);

-- One payment per order that has been paid (amount = sum of its lines)
INSERT INTO payments (order_id, amount, method, paid_at)
SELECT o.order_id, SUM(oi.quantity * oi.unit_price), v.method, o.order_date + INTERVAL '5 minutes'
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN (VALUES (1, 'card'), (2, 'mobilepay'), (4, 'card'), (5, 'bank transfer'),
             (6, 'card'), (8, 'mobilepay')) AS v(order_id, method) ON v.order_id = o.order_id
GROUP BY o.order_id, v.method, o.order_date;

-- ---------------------------------------------------------------------
-- 3. Views
-- ---------------------------------------------------------------------

-- Customer overview: number of orders and total money spent
CREATE VIEW v_customer_summary AS
SELECT c.first_name || ' ' || c.last_name                   AS full_name,
       c.email,
       COUNT(DISTINCT o.order_id)                           AS order_count,
       COALESCE(SUM(oi.quantity * oi.unit_price), 0)        AS total_spent
FROM customers c
LEFT JOIN orders o       ON o.customer_id = c.customer_id
LEFT JOIN order_items oi ON oi.order_id   = o.order_id
GROUP BY c.customer_id, c.first_name, c.last_name, c.email;

-- Revenue per month (for reports)
CREATE VIEW v_monthly_revenue AS
SELECT date_trunc('month', o.order_date)        AS month,
       SUM(oi.quantity * oi.unit_price)         AS revenue
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY date_trunc('month', o.order_date);

-- Products that have never been ordered
CREATE VIEW v_never_ordered AS
SELECT p.product_id, p.name, p.price
FROM products p
LEFT JOIN order_items oi ON oi.product_id = p.product_id
WHERE oi.order_item_id IS NULL;

-- Product catalog with a readable stock status (for the web shop)
CREATE VIEW v_product_catalog AS
SELECT p.name AS product_name,
       c.name AS category_name,
       p.price,
       CASE WHEN p.stock = 0 THEN 'Out of Stock'
            WHEN p.stock < 5 THEN 'Low Stock'
            ELSE 'In Stock'
       END AS stock_status
FROM products p
JOIN categories c ON c.category_id = p.category_id;

-- ---------------------------------------------------------------------
-- 4. Indexes
-- PostgreSQL indexes primary keys and UNIQUE columns automatically,
-- but NOT foreign key columns, so the foreign keys that are used in
-- joins get an index here.
-- ---------------------------------------------------------------------

-- Finding the lines of one order: the most common join in the shop
-- (order -> order_items). Without it every lookup scans all lines.
CREATE INDEX idx_order_item_order_id ON order_items (order_id);

-- Finding all orders of a product (sales per product, v_never_ordered)
-- and checking the foreign key when a product is deleted.
CREATE INDEX idx_order_item_product_id ON order_items (product_id);

-- Finding all orders of a customer (customer page, v_customer_summary).
CREATE INDEX idx_orders_customer_id ON orders (customer_id);

-- Listing the products of a category through the junction table.
-- (The primary key (product_id, category_id) cannot be used for searches
-- that start from category_id.)
CREATE INDEX idx_product_categories_category_id ON product_categories (category_id);

-- Product search by name in the web shop (equality and prefix lookups).
CREATE INDEX idx_product_name ON products (name);

-- Finding the payments of an order (foreign key, used in joins).
CREATE INDEX idx_payments_order_id ON payments (order_id);

-- ---------------------------------------------------------------------
-- 5. Roles and privileges (least privilege)
-- Roles are server-wide, so they are only created if they do not exist.
-- Change the passwords before using this outside of the course.
-- ---------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ts_analyst') THEN
        CREATE ROLE ts_analyst LOGIN PASSWORD 'analyst_pass';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ts_warehouse') THEN
        CREATE ROLE ts_warehouse LOGIN PASSWORD 'warehouse_pass';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ts_app') THEN
        CREATE ROLE ts_app LOGIN PASSWORD 'app_pass';
    END IF;
END $$;

-- Analyst: read-only access to everything
GRANT USAGE ON SCHEMA public TO ts_analyst;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO ts_analyst;

-- Warehouse: read everything, change only the stock column of products
GRANT USAGE ON SCHEMA public TO ts_warehouse;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO ts_warehouse;
GRANT UPDATE (stock) ON products TO ts_warehouse;

-- Web application: read/write the shop tables, no DELETE and no payments.
GRANT USAGE ON SCHEMA public TO ts_app;
GRANT SELECT, INSERT, UPDATE ON products, orders, order_items, customers TO ts_app;
-- SERIAL columns take their values from sequences, which need USAGE
GRANT USAGE ON SEQUENCE customers_customer_id_seq, orders_order_id_seq,
                        order_items_order_item_id_seq, products_product_id_seq TO ts_app;

-- Tables created in the future are readable for the analyst automatically
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO ts_analyst;

-- ---------------------------------------------------------------------
-- 6. Transaction demonstrations
-- ---------------------------------------------------------------------

-- 6.1 Successful order: customer 5 buys 2 x product 4 and 1 x product 10.
--     The order, its lines and the stock update happen together (atomic).
BEGIN;

INSERT INTO orders (customer_id, status) VALUES (5, 'pending');

-- currval() gives the order_id generated by the INSERT above
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT currval('orders_order_id_seq'), p.product_id, v.qty, p.price
FROM (VALUES (4, 2), (10, 1)) AS v(product_id, qty)
JOIN products p ON p.product_id = v.product_id;

-- Bookmark: lets me undo only the stock update if something goes wrong
SAVEPOINT before_stock_update;

UPDATE products p
SET stock = p.stock - oi.quantity
FROM order_items oi
WHERE oi.order_id = currval('orders_order_id_seq')
  AND oi.product_id = p.product_id;

-- Safety check: must return 0 rows (the CHECK constraint also enforces it)
SELECT product_id, name, stock FROM products WHERE product_id IN (4, 10) AND stock < 0;

COMMIT;

-- 6.2 Failed order: 500 x product 5 is more than the stock (10).
--     The UPDATE violates CHECK (stock >= 0). Because the whole block is
--     one transaction, the order and the order line it created are undone.
DO $$
DECLARE
    new_order_id INTEGER;
BEGIN
    INSERT INTO orders (customer_id, status) VALUES (6, 'pending')
    RETURNING order_id INTO new_order_id;

    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
    SELECT new_order_id, product_id, 500, price FROM products WHERE product_id = 5;

    UPDATE products SET stock = stock - 500 WHERE product_id = 5;
EXCEPTION
    WHEN check_violation THEN
        RAISE NOTICE 'Not enough stock: the whole order was rolled back.';
END $$;

-- Proof: no order of customer 6 other than the cancelled one exists,
-- and the stock of product 5 is unchanged.
SELECT customer_id, COUNT(*) AS orders FROM orders WHERE customer_id = 6 GROUP BY customer_id;
SELECT product_id, name, stock FROM products WHERE product_id = 5;
