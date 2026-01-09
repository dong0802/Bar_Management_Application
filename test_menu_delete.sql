-- Test script để kiểm tra chức năng xóa menu item an toàn
-- Chạy script này để test các trường hợp khác nhau

USE bar_management;

-- 1. Kiểm tra menu items hiện tại
SELECT id, name, category FROM menu_items ORDER BY id;

-- 2. Kiểm tra orders và order_items hiện tại
SELECT o.id, o.status, o.table_id, o.total_amount, o.order_time
FROM orders o 
ORDER BY o.id;

SELECT oi.id, oi.order_id, oi.menu_item_id, oi.quantity, mi.name as menu_name, o.status as order_status
FROM order_items oi 
LEFT JOIN menu_items mi ON oi.menu_item_id = mi.id
LEFT JOIN orders o ON oi.order_id = o.id
ORDER BY oi.id;

-- 3. Tạo test case 1: Đơn hàng chưa thanh toán (pending)
INSERT INTO orders (table_id, status, total_amount, created_by) 
VALUES (1, 'pending', 0, 1);
SET @unpaid_order_id = LAST_INSERT_ID();

-- Thêm Coca Cola vào đơn hàng chưa thanh toán
INSERT INTO order_items (order_id, menu_item_id, quantity, price)
SELECT @unpaid_order_id, id, 2, price 
FROM menu_items 
WHERE name = 'Coca Cola';

-- 4. Tạo test case 2: Đơn hàng đã thanh toán (paid)
INSERT INTO orders (table_id, status, total_amount, created_by) 
VALUES (2, 'paid', 30000, 1);
SET @paid_order_id = LAST_INSERT_ID();

-- Thêm Beer Tiger vào đơn hàng đã thanh toán
INSERT INTO order_items (order_id, menu_item_id, quantity, price)
SELECT @paid_order_id, id, 1, price 
FROM menu_items 
WHERE name = 'Beer Tiger';

-- Tạo payment record cho đơn hàng đã thanh toán
INSERT INTO payments (order_id, total_amount, payment_method, processed_by)
VALUES (@paid_order_id, 45000, 'cash', 1);

-- 5. Test query kiểm tra menu item có đơn hàng chưa thanh toán không
-- (Coca Cola - should return > 0)
SELECT COUNT(*) as unpaid_usage_count 
FROM order_items oi 
INNER JOIN orders o ON oi.order_id = o.id 
WHERE oi.menu_item_id = (SELECT id FROM menu_items WHERE name = 'Coca Cola')
AND o.status IN ('pending', 'ordering', 'completed');

-- (Beer Tiger - should return 0)
SELECT COUNT(*) as unpaid_usage_count 
FROM order_items oi 
INNER JOIN orders o ON oi.order_id = o.id 
WHERE oi.menu_item_id = (SELECT id FROM menu_items WHERE name = 'Beer Tiger')
AND o.status IN ('pending', 'ordering', 'completed');

-- 6. Test query lấy thông tin chi tiết sử dụng
-- Coca Cola (có đơn chưa thanh toán)
SELECT 
    'Coca Cola' as menu_name,
    COUNT(DISTINCT CASE WHEN o.status IN ('pending', 'ordering', 'completed') THEN oi.order_id END) as unpaid_orders,
    SUM(CASE WHEN o.status IN ('pending', 'ordering', 'completed') THEN oi.quantity ELSE 0 END) as unpaid_quantity,
    COUNT(DISTINCT CASE WHEN o.status = 'paid' THEN oi.order_id END) as paid_orders,
    SUM(CASE WHEN o.status = 'paid' THEN oi.quantity ELSE 0 END) as paid_quantity
FROM order_items oi 
INNER JOIN orders o ON oi.order_id = o.id 
WHERE oi.menu_item_id = (SELECT id FROM menu_items WHERE name = 'Coca Cola');

-- Beer Tiger (chỉ có đơn đã thanh toán)
SELECT 
    'Beer Tiger' as menu_name,
    COUNT(DISTINCT CASE WHEN o.status IN ('pending', 'ordering', 'completed') THEN oi.order_id END) as unpaid_orders,
    SUM(CASE WHEN o.status IN ('pending', 'ordering', 'completed') THEN oi.quantity ELSE 0 END) as unpaid_quantity,
    COUNT(DISTINCT CASE WHEN o.status = 'paid' THEN oi.order_id END) as paid_orders,
    SUM(CASE WHEN o.status = 'paid' THEN oi.quantity ELSE 0 END) as paid_quantity
FROM order_items oi 
INNER JOIN orders o ON oi.order_id = o.id 
WHERE oi.menu_item_id = (SELECT id FROM menu_items WHERE name = 'Beer Tiger');

-- 7. Cleanup: Xóa dữ liệu test (chỉ chạy nếu muốn dọn dẹp)
-- DELETE FROM order_items WHERE order_id IN (@unpaid_order_id, @paid_order_id);
-- DELETE FROM payments WHERE order_id = @paid_order_id;
-- DELETE FROM orders WHERE id IN (@unpaid_order_id, @paid_order_id);
