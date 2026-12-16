-- Настройка стоимости случайного чтения для SSD (вместо дефолтных 4.0 для HDD)
SET random_page_cost = 1.1;

-- =====================================================================
-- Задание 1: Простой B-tree на колонке (customers.city). Ожидается: Bitmap Index Scan / Index Scan по idx_customers_city
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_customers_city
    ON customers (city);

ANALYZE customers;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM customers WHERE city = 'Москва';


-- =====================================================================
-- Задание 2: B-tree для диапазона (orders.order_date). Ожидается: Bitmap Index Scan / Index Scan по idx_orders_order_date
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_orders_order_date
    ON orders (order_date);

ANALYZE orders;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders
WHERE order_date BETWEEN '2024-01-01' AND '2024-02-01';


-- =====================================================================
-- Задание 3: B-tree для ORDER BY (products.base_price DESC). Ожидается: Index Scan по idx_products_base_price_desc без шага Sort
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_products_base_price_desc
    ON products (base_price DESC);

ANALYZE products;

EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, name, base_price
FROM products
ORDER BY base_price DESC
LIMIT 20;


-- =====================================================================
-- Задание 4: Составной B-tree (orders.customer_id, order_date). Ожидается: Index Scan по idx_orders_customer_date без шага Sort
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_orders_customer_date
    ON orders (customer_id, order_date);

ANALYZE orders;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders
WHERE customer_id = 100
  AND order_date >= '2023-06-01'
ORDER BY order_date;

-- =====================================================================
-- Задание 5: Порядок колонок в составном индексе. Ожидается: A — idx_orders_customer_date; B — idx_orders_date_customer (правило левого префикса)
-- =====================================================================
DROP INDEX IF EXISTS idx_orders_order_date;
DROP INDEX IF EXISTS idx_orders_customer_cover;

CREATE INDEX IF NOT EXISTS idx_orders_customer_date
    ON orders (customer_id, order_date);

CREATE INDEX IF NOT EXISTS idx_orders_date_customer
    ON orders (order_date, customer_id);

ANALYZE orders;

-- A: фильтр только по customer_id — работает индекс (customer_id, order_date), т.к. customer_id является его ведущей (левой) колонкой.
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE customer_id = 100;

-- B: фильтр только по order_date — индекс (customer_id, order_date) не подходит, используется индекс с ведущей колонкой order_date (или Seq Scan при низкой селективности).
-- Правило выбора порядка колонок в составном B-tree:
-- 1) Сначала колонки с проверкой равенства (=), затем колонки с диапазонами (>, <, BETWEEN) и сортировкой (ORDER BY).
-- 2) Индекс эффективно обслуживает запросы по своему левому префиксу: (A, B) работает для WHERE A и WHERE A AND B, но не для одного WHERE B.
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE order_date >= '2024-01-01';


-- =====================================================================
-- Задание 6: Частичный индекс по доставленным заказам. Ожидается: Bitmap Index Scan / Index Scan по idx_orders_delivered_date
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_orders_delivered_date
    ON orders (order_date)
    WHERE order_status = 'delivered';

ANALYZE orders;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders
WHERE order_status = 'delivered'
  AND order_date >= '2024-01-01';


-- =====================================================================
-- Задание 7: Покрывающий индекс с INCLUDE (customer_id) INCLUDE (order_id, price). Ожидается: Index Only Scan по idx_orders_customer_cover
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_orders_customer_cover
    ON orders (customer_id) INCLUDE (order_id, price);

ANALYZE orders;

EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, price FROM orders WHERE customer_id = 500;


-- =====================================================================
-- Задание 8: Функциональный индекс по LOWER(email). Ожидается: Index Scan / Bitmap Index Scan по idx_customers_lower_email
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_customers_lower_email
    ON customers (LOWER(email));

ANALYZE customers;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM customers WHERE LOWER(email) = 'user500@test.com';


-- =====================================================================
-- Задание 9: Уникальный частичный индекс на products(vendor_mail). Ожидается: ошибка unique_violation при вставке дубликата и откат транзакции
-- =====================================================================
-- Убираем дубликаты, возникшие при генерации данных через (i % 1000)
UPDATE products
SET vendor_mail = 'vendor_' || product_id || '@example.com'
WHERE vendor_mail IS NOT NULL
  AND vendor_mail <> 'vendor_' || product_id || '@example.com';

CREATE UNIQUE INDEX IF NOT EXISTS idx_products_vendor_mail_uniq
    ON products (vendor_mail)
    WHERE vendor_mail IS NOT NULL;

BEGIN;
INSERT INTO products (name, description, stock_quantity, base_price, vendor_mail)
SELECT 'Duplicate_Vendor_Test', 'Проверка уникальности vendor_mail', 1, 100.00, vendor_mail
FROM products
WHERE vendor_mail IS NOT NULL
LIMIT 1;
ROLLBACK;


-- =====================================================================
-- Задание 10: Сравнение планов до и после DROP INDEX (order_date, customer_id). Ожидается: изменение плана и времени выполнения после удаления индекса
-- =====================================================================
-- План ДО удаления индекса idx_orders_date_customer
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE order_date >= '2024-01-01';

DROP INDEX IF EXISTS idx_orders_date_customer;
ANALYZE orders;

-- План ПОСЛЕ удаления индекса idx_orders_date_customer
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE order_date >= '2024-01-01';


-- =====================================================================
-- Очистка
-- =====================================================================
-- DROP INDEX IF EXISTS idx_customers_city;
-- DROP INDEX IF EXISTS idx_orders_order_date;
-- DROP INDEX IF EXISTS idx_products_base_price_desc;
-- DROP INDEX IF EXISTS idx_orders_customer_date;
-- DROP INDEX IF EXISTS idx_orders_date_customer;
-- DROP INDEX IF EXISTS idx_orders_delivered_date;
-- DROP INDEX IF EXISTS idx_orders_customer_cover;
-- DROP INDEX IF EXISTS idx_customers_lower_email;
-- DROP INDEX IF EXISTS idx_products_vendor_mail_uniq;
