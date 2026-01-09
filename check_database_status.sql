-- Script kiểm tra trạng thái database
-- Chạy script này để xem tình trạng hiện tại

USE bar_management;

-- 1. Kiểm tra menu items
SELECT id, name, category FROM menu_items ORDER BY id;

-- 2. Kiểm tra orders
SELECT id, table_id, status, total_amount, order_time 
FROM orders 
ORDER BY order_time DESC;

-- 3. Kiểm tra order_items
SELECT oi.id, oi.order_id, oi.menu_item_id, oi.quantity, 
       mi.name as menu_name, o.status as order_status
FROM order_items oi 
LEFT JOIN menu_items mi ON oi.menu_item_id = mi.id
LEFT JOIN orders o ON oi.order_id = o.id
ORDER BY oi.id;

-- 4. Kiểm tra payments
SELECT id, order_id, total_amount, payment_method, payment_time 
FROM payments 
ORDER BY payment_time DESC;

-- 5. Kiểm tra foreign key constraints
SELECT 
    CONSTRAINT_NAME,
    TABLE_NAME,
    COLUMN_NAME,
    REFERENCED_TABLE_NAME,
    REFERENCED_COLUMN_NAME,
    DELETE_RULE
FROM information_schema.KEY_COLUMN_USAGE 
WHERE TABLE_SCHEMA = 'bar_management' 
AND TABLE_NAME = 'order_items' 
AND REFERENCED_TABLE_NAME IS NOT NULL;

-- 6. Test: Kiểm tra Coca Cola có đơn hàng chưa thanh toán không
SELECT 
    'Coca Cola' as menu_name,
    COUNT(DISTINCT CASE WHEN o.status IN ('pending', 'ordering', 'completed') THEN oi.order_id END) as unpaid_orders,
    COUNT(DISTINCT CASE WHEN o.status = 'paid' THEN oi.order_id END) as paid_orders
FROM order_items oi 
INNER JOIN orders o ON oi.order_id = o.id 
WHERE oi.menu_item_id = (SELECT id FROM menu_items WHERE name = 'Coca Cola');


