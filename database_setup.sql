-- =====================================================
-- Bar Management System - Fixed Database Setup (2025)
-- =====================================================

DROP DATABASE IF EXISTS bar_management;
CREATE DATABASE bar_management CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE bar_management;

-- 1. Bảng người dùng (Users)
CREATE TABLE users (
                       id INT AUTO_INCREMENT PRIMARY KEY,
                       username VARCHAR(50) NOT NULL UNIQUE,
                       password VARCHAR(255) NOT NULL,
                       full_name VARCHAR(100),
                       role ENUM('admin','staff') DEFAULT 'staff',
                       created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                       updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                       is_active BOOLEAN DEFAULT TRUE
);

-- 2. Bảng bàn (Tables)
CREATE TABLE tables (
                        id INT AUTO_INCREMENT PRIMARY KEY,
                        table_name VARCHAR(50) NOT NULL UNIQUE,
                        status VARCHAR(20) DEFAULT 'empty',
                        capacity INT DEFAULT 4,
                        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

-- 3. Bảng menu (Menu Items)
CREATE TABLE menu_items (
                            id INT AUTO_INCREMENT PRIMARY KEY,
                            name VARCHAR(100) NOT NULL,
                            price DECIMAL(10,2) NOT NULL,
                            category VARCHAR(50) NOT NULL,
                            image_path VARCHAR(255) DEFAULT NULL,
                            description TEXT DEFAULT NULL,
                            is_available BOOLEAN DEFAULT TRUE,
                            preparation_time INT DEFAULT 15,
                            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                            deleted_at TIMESTAMP NULL DEFAULT NULL,
                            INDEX idx_category (category),
                            INDEX idx_available (is_available),
                            INDEX idx_deleted (deleted_at)
);

-- 4. Đơn hàng (Orders)
CREATE TABLE orders (
                        id INT AUTO_INCREMENT PRIMARY KEY,
                        table_id INT NOT NULL,
                        order_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                        completed_time TIMESTAMP NULL,
                        status VARCHAR(20) DEFAULT 'pending',
                        notes TEXT,
                        total_amount DECIMAL(10,2) DEFAULT 0.00,
                        discount_percent DECIMAL(5,2) DEFAULT 0.00,
                        created_by INT,
                        FOREIGN KEY (table_id) REFERENCES tables(id) ON DELETE RESTRICT,
                        FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL,
                        INDEX idx_status (status),
                        INDEX idx_table_status (table_id, status),
                        INDEX idx_order_time (order_time)
);

-- 5. Chi tiết đơn hàng (Order Items)
CREATE TABLE order_items (
                             id INT AUTO_INCREMENT PRIMARY KEY,
                             order_id INT NOT NULL,
                             menu_item_id INT NULL,
                             item_name VARCHAR(100) NOT NULL,
                             item_price DECIMAL(10,2) NOT NULL,
                             item_category VARCHAR(50) NOT NULL,
                             item_image_path VARCHAR(255) DEFAULT NULL,
                             item_description TEXT DEFAULT NULL,
                             quantity INT NOT NULL DEFAULT 1,
                             subtotal DECIMAL(10,2) GENERATED ALWAYS AS (quantity * item_price) STORED,
                             created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                             FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE,
                             FOREIGN KEY (menu_item_id) REFERENCES menu_items(id) ON DELETE SET NULL,
                             INDEX idx_order (order_id),
                             INDEX idx_menu_item (menu_item_id),
                             INDEX idx_item_name (item_name)
);

-- 6. Thanh toán (Payments)
CREATE TABLE payments (
                          id INT AUTO_INCREMENT PRIMARY KEY,
                          order_id INT NOT NULL,
                          total_amount DECIMAL(10,2) NOT NULL,
                          payment_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                          payment_method VARCHAR(20) DEFAULT 'cash',
                          payment_status VARCHAR(20) DEFAULT 'completed',
                          notes TEXT,
                          processed_by INT,
                          FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE RESTRICT,
                          FOREIGN KEY (processed_by) REFERENCES users(id) ON DELETE SET NULL,
                          INDEX idx_payment_time (payment_time),
                          INDEX idx_payment_method (payment_method)
);

-- 7. Doanh thu (Revenue)
CREATE TABLE revenue (
                         id INT PRIMARY KEY AUTO_INCREMENT,
                         date DATE NOT NULL UNIQUE,
                         total_amount DECIMAL(10, 2) NOT NULL DEFAULT 0,
                         total_orders INT DEFAULT 0,
                         created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                         updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                         INDEX idx_date (date)
);

-- 8. Lịch sử xóa menu items
CREATE TABLE menu_items_deletion_log (
                                         id INT AUTO_INCREMENT PRIMARY KEY,
                                         menu_item_id INT NOT NULL,
                                         item_name VARCHAR(100) NOT NULL,
                                         deleted_by INT,
                                         deleted_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                                         reason TEXT,
                                         FOREIGN KEY (deleted_by) REFERENCES users(id) ON DELETE SET NULL,
                                         INDEX idx_deleted_at (deleted_at)
);

-- =====================================================
-- FUNCTIONS & PROCEDURES
-- =====================================================

DELIMITER //
CREATE FUNCTION can_delete_menu_item(item_id INT)
    RETURNS BOOLEAN
    READS SQL DATA
    DETERMINISTIC
BEGIN
    DECLARE unpaid_orders INT DEFAULT 0;
SELECT COUNT(DISTINCT o.id) INTO unpaid_orders
FROM orders o
         JOIN order_items oi ON o.id = oi.order_id
         LEFT JOIN payments p ON o.id = p.order_id AND p.payment_status = 'completed'
WHERE oi.menu_item_id = item_id
  AND p.id IS NULL;
RETURN unpaid_orders = 0;
END//
DELIMITER ;

DELIMITER //
CREATE PROCEDURE safe_delete_menu_item(
    IN item_id INT,
    IN deleted_by_user INT,
    IN deletion_reason TEXT
)
BEGIN
    DECLARE item_name VARCHAR(100);
    DECLARE can_delete BOOLEAN DEFAULT FALSE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

START TRANSACTION;
SELECT name INTO item_name FROM menu_items WHERE id = item_id;
SET can_delete = can_delete_menu_item(item_id);

    IF can_delete THEN
        INSERT INTO menu_items_deletion_log (menu_item_id, item_name, deleted_by, reason)
        VALUES (item_id, item_name, deleted_by_user, deletion_reason);
DELETE FROM menu_items WHERE id = item_id;
SELECT 'SUCCESS' as status, 'Đã xóa món ăn thành công' as message;
ELSE
UPDATE menu_items
SET is_available = FALSE, deleted_at = NOW()
WHERE id = item_id;
INSERT INTO menu_items_deletion_log (menu_item_id, item_name, deleted_by, reason)
VALUES (item_id, item_name, deleted_by_user, CONCAT('Soft delete - ', deletion_reason));
SELECT 'WARNING' as status, 'Món ăn có orders chưa thanh toán, đã đánh dấu không khả dụng' as message;
END IF;
COMMIT;
END//
DELIMITER ;

-- Trigger fix (dùng biến tạm để tránh lỗi NEW)
DELIMITER //
CREATE TRIGGER before_insert_order_items
    BEFORE INSERT ON order_items
    FOR EACH ROW
BEGIN
    DECLARE v_name VARCHAR(100);
    DECLARE v_price DECIMAL(10,2);
    DECLARE v_category VARCHAR(50);
    DECLARE v_image VARCHAR(255);
    DECLARE v_description TEXT;

    IF NEW.menu_item_id IS NOT NULL THEN
    SELECT name, price, category, image_path, description
    INTO v_name, v_price, v_category, v_image, v_description
    FROM menu_items
    WHERE id = NEW.menu_item_id;

    SET NEW.item_name = v_name;
        SET NEW.item_price = v_price;
        SET NEW.item_category = v_category;
        SET NEW.item_image_path = v_image;
        SET NEW.item_description = v_description;
END IF;
END//
DELIMITER ;

-- =====================================================
-- DỮ LIỆU MẪU
-- =====================================================

INSERT INTO users (username, password, full_name, role) VALUES
                                                            ('admin', '123456', 'Quản trị viên', 'admin'),
                                                            ('staff1', '123456', 'Nhân viên A', 'staff'),
                                                            ('staff2', '123456', 'Nhân viên B', 'staff');

INSERT INTO tables (id, table_name, status) VALUES
                                                (1, 'Bàn 1', 'empty'),
                                                (2, 'Bàn 2', 'empty'),
                                                (3, 'Bàn 3', 'empty'),
                                                (4, 'Bàn 4', 'empty'),
                                                (5, 'Bàn 5', 'empty'),
                                                (6, 'VIP 1', 'empty'),
                                                (7, 'Bàn 7', 'empty'),
                                                (8, 'Bàn 8', 'empty'),
                                                (9, 'Bàn 9', 'empty'),
                                                (10, 'Bàn 10', 'empty'),
                                                (11, 'Bàn 11', 'empty'),
                                                (12, 'VIP 2', 'empty');

INSERT INTO menu_items (name, price, category, image_path, description, is_available, preparation_time) VALUES
                                                                                                            ('Bia Heineken', 30000, 'Đồ uống', 'Heniken.png', 'Bia Heineken thơm ngon, mát lạnh', TRUE, 2),
                                                                                                            ('Coca Cola', 15000, 'Đồ uống', 'CocaCola.png', 'Nước ngọt Coca Cola', TRUE, 1),
                                                                                                            ('Cocktail Tequila', 120000, 'Đồ uống', 'Tequila.png', 'Cocktail truyền thống với tequila, lime và muối', TRUE, 5),
                                                                                                            ('Whiskey Cổ Điển', 150000, 'Đồ uống', 'Whiskey.png', 'Whiskey 12 năm tuổi, phục vụ với đá', TRUE, 3),
                                                                                                            ('Mojito', 110000, 'Đồ uống', 'Mojito.png', 'Cocktail sảng khoái với bạc hà và rum', TRUE, 5),
                                                                                                            ('Beer Tiger', 45000, 'Đồ uống', 'BeerTiger.png', 'Bia Tiger tươi mát lạnh', TRUE, 2),
                                                                                                            ('Snack', 20000, 'Khai vị', 'Snack.png', 'Snack giòn tan thơm ngon', TRUE, 5),
                                                                                                            ('Khoai tây chiên', 35000, 'Khai vị', 'khoaitay.png', 'Khoai tây chiên giòn rụm', TRUE, 10),
                                                                                                            ('Pasta Carbonara', 180000, 'Món chính', 'Pasta Carbonara.png', 'Pasta truyền thống với bacon và phô mai', TRUE, 20),
                                                                                                            ('Steak Bò Úc', 320000, 'Món chính', 'Steak.png', 'Thịt bò Úc nướng medium với khoai tây', TRUE, 25),
                                                                                                            ('Pizza Margherita', 220000, 'Món chính', 'Pizza.png', 'Pizza Ý truyền thống với cà chua và phô mai', TRUE, 18),
                                                                                                            ('Salad Caesar', 95000, 'Khai vị', 'Salad.png', 'Salad tươi với sốt Caesar đặc biệt', TRUE, 10),
                                                                                                            ('Soup Bí Đỏ', 65000, 'Khai vị', 'SoupBiDo.png', 'Soup bí đỏ kem béo ngậy', TRUE, 8),
                                                                                                            ('Tiramisu', 85000, 'Tráng miệng', 'Tiramisu.png', 'Bánh Tiramisu Ý nguyên bản', TRUE, 5),
                                                                                                            ('Chocolate Lava', 95000, 'Tráng miệng', 'Chocolate.png', 'Bánh chocolate nóng với kem vanilla', TRUE, 12),
                                                                                                            ('Fruit Cocktail', 75000, 'Tráng miệng', 'CocktailFruit.png', 'Trái cây tươi nhiều màu sắc', TRUE, 7);

-- =====================================================
-- VIEWS
-- =====================================================

CREATE VIEW deletable_menu_items AS
SELECT
    m.*,
    CASE
        WHEN can_delete_menu_item(m.id) THEN 'CAN_DELETE'
        ELSE 'CANNOT_DELETE'
        END as delete_status,
    COUNT(DISTINCT oi.order_id) as total_orders,
    COUNT(DISTINCT CASE WHEN p.payment_status = 'completed' THEN oi.order_id END) as paid_orders,
    COUNT(DISTINCT CASE WHEN p.payment_status != 'completed' OR p.id IS NULL THEN oi.order_id END) as unpaid_orders
FROM menu_items m
         LEFT JOIN order_items oi ON m.id = oi.menu_item_id
         LEFT JOIN orders o ON oi.order_id = o.id
         LEFT JOIN payments p ON o.id = p.order_id
WHERE m.deleted_at IS NULL
GROUP BY m.id;

CREATE VIEW order_history_view AS
SELECT
    o.id as order_id,
    o.order_time,
    o.status as order_status,
    t.table_name,
    oi.item_name,
    oi.item_price,
    oi.quantity,
    oi.subtotal,
    p.payment_status,
    p.payment_time,
    CASE
        WHEN oi.menu_item_id IS NULL THEN 'DELETED_ITEM'
        ELSE 'ACTIVE_ITEM'
        END as item_status
FROM orders o
         JOIN tables t ON o.table_id = t.id
         JOIN order_items oi ON o.id = oi.order_id
         LEFT JOIN payments p ON o.id = p.order_id
ORDER BY o.order_time DESC;
