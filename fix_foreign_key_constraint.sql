-- Script để sửa lỗi foreign key constraint
-- Chạy script này để thay đổi ràng buộc khóa ngoại

USE bar_management;

-- 1. Kiểm tra constraint hiện tại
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

-- 2. Xóa constraint cũ (nếu có)
ALTER TABLE order_items DROP FOREIGN KEY IF EXISTS order_items_ibfk_2;

-- 3. Thêm constraint mới với ON DELETE SET NULL
-- Điều này sẽ set menu_item_id = NULL khi menu item bị xóa
-- Thay vì chặn xóa hoàn toàn
ALTER TABLE order_items 
ADD CONSTRAINT order_items_ibfk_2 
FOREIGN KEY (menu_item_id) REFERENCES menu_items(id) 
ON DELETE SET NULL;

-- 4. Kiểm tra constraint mới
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

-- 5. Test: Thử xóa một menu item để xem có hoạt động không
-- (Chỉ chạy nếu muốn test)
-- DELETE FROM menu_items WHERE name = 'Test Item';

-- 6. Kiểm tra order_items sau khi xóa (nếu đã test)
-- SELECT * FROM order_items WHERE menu_item_id IS NULL;


