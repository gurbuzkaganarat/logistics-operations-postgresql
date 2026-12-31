BEGIN;

-- All names, contacts, addresses and transactions in this file are synthetic.
INSERT INTO customers (customer_id, customer_name, customer_email) VALUES
    ('C001', 'Ayşe Demir', 'ayse@example.test'),
    ('C002', 'Mehmet Kaya', 'mehmet@example.test');

INSERT INTO products (product_sku, product_name) VALUES
    ('SKU-101', 'Kablosuz Fare'),
    ('SKU-205', 'USB-C Adaptör'),
    ('SKU-310', 'Çanta');

INSERT INTO product_prices (product_sku, effective_from, price_try) VALUES
    ('SKU-101', '2026-09-01', 400.00),
    ('SKU-101', '2026-10-01', 450.00),
    ('SKU-101', '2026-11-01', 500.00),
    ('SKU-205', '2026-09-01', 320.00),
    ('SKU-310', '2026-09-01', 780.00);

INSERT INTO warehouses (warehouse_code, warehouse_name, city) VALUES
    ('WH-IST', 'İstanbul Deposu', 'İstanbul'),
    ('WH-ANK', 'Ankara Deposu', 'Ankara');

INSERT INTO carriers (carrier_code, carrier_name) VALUES
    ('CR-1', 'Örnek Kargo A'),
    ('CR-2', 'Örnek Kargo B');

INSERT INTO orders
    (order_id, customer_id, ordered_at, order_status, recipient_name,
     shipping_city, shipping_district, shipping_address)
VALUES
    (1001, 'C001', '2026-09-10 09:00+03', 'confirmed', 'Ayşe Demir',
     'İstanbul', 'Kadıköy', 'Örnek Sokak 12'),
    (1002, 'C002', '2026-10-12 10:00+03', 'confirmed', 'Mehmet Kaya',
     'Ankara', 'Çankaya', 'Deneme Caddesi 8'),
    (1003, 'C001', '2026-11-15 11:00+03', 'confirmed', 'Ayşe Demir',
     'İstanbul', 'Kadıköy', 'Örnek Sokak 12'),
    (1004, 'C001', '2026-12-03 12:00+03', 'confirmed', 'Ayşe Demir',
     'İstanbul', 'Kadıköy', 'Örnek Sokak 12');

INSERT INTO order_items (order_id, product_sku, quantity, unit_price_try) VALUES
    (1001, 'SKU-101', 50, 400.00),
    (1002, 'SKU-101', 30, 450.00),
    (1003, 'SKU-101', 20, 500.00),
    (1004, 'SKU-205', 2, 320.00),
    (1004, 'SKU-310', 1, 780.00);

INSERT INTO stock_movements
    (warehouse_code, product_sku, quantity_delta, movement_type, reference_code)
VALUES
    ('WH-IST', 'SKU-101', 150, 'receipt', 'demo-receipt-101'),
    ('WH-IST', 'SKU-205', 10, 'receipt', 'demo-receipt-205'),
    ('WH-ANK', 'SKU-310', 5, 'receipt', 'demo-receipt-310');

INSERT INTO stock_policies
    (warehouse_code, product_sku, reorder_point, target_stock)
VALUES
    ('WH-IST', 'SKU-101', 60, 120),
    ('WH-IST', 'SKU-205', 5, 20),
    ('WH-ANK', 'SKU-310', 5, 12);

INSERT INTO shipments
    (shipment_id, order_id, warehouse_code, carrier_code, tracking_code,
     created_at, promised_delivery_at)
VALUES
    (5001, 1001, 'WH-IST', 'CR-1', 'TRK-5001',
     '2026-09-11 08:00+03', '2026-09-13 18:00+03'),
    (5002, 1002, 'WH-IST', 'CR-2', 'TRK-5002',
     '2026-10-13 08:00+03', '2026-10-15 18:00+03'),
    (5003, 1003, 'WH-IST', 'CR-1', 'TRK-5003',
     '2026-11-16 08:00+03', '2026-11-18 18:00+03'),
    (5004, 1004, 'WH-IST', 'CR-1', 'TRK-5004',
     '2026-12-04 08:00+03', '2026-12-06 18:00+03'),
    (5005, 1004, 'WH-ANK', 'CR-2', 'TRK-5005',
     '2026-12-04 08:00+03', '2026-12-07 18:00+03');

SELECT allocate_shipment_item(5001,
    (SELECT order_item_id FROM order_items WHERE order_id = 1001 AND product_sku = 'SKU-101'), 50);
SELECT allocate_shipment_item(5002,
    (SELECT order_item_id FROM order_items WHERE order_id = 1002 AND product_sku = 'SKU-101'), 30);
SELECT allocate_shipment_item(5003,
    (SELECT order_item_id FROM order_items WHERE order_id = 1003 AND product_sku = 'SKU-101'), 20);
SELECT allocate_shipment_item(5004,
    (SELECT order_item_id FROM order_items WHERE order_id = 1004 AND product_sku = 'SKU-205'), 2);
SELECT allocate_shipment_item(5005,
    (SELECT order_item_id FROM order_items WHERE order_id = 1004 AND product_sku = 'SKU-310'), 1);

INSERT INTO packages
    (package_code, shipment_id, weight_grams, length_mm, width_mm, height_mm)
VALUES
    ('PKG-5001', 5001, 5000, 400, 300, 300),
    ('PKG-5002', 5002, 3200, 400, 300, 250),
    ('PKG-5003', 5003, 2200, 350, 250, 200),
    ('PKG-5004', 5004, 300, 200, 150, 80),
    ('PKG-5005', 5005, 900, 350, 250, 150);

SELECT record_tracking_event(5001, 'picked_up', '2026-09-11 10:00+03', 'İstanbul');
SELECT record_tracking_event(5001, 'delivered', '2026-09-13 14:00+03', 'İstanbul');
SELECT record_tracking_event(5002, 'picked_up', '2026-10-13 10:00+03', 'İstanbul');
SELECT record_tracking_event(5002, 'delivery_failed', '2026-10-15 14:00+03', 'Ankara', 'Alıcı adreste yok');
SELECT record_tracking_event(5002, 'out_for_delivery', '2026-10-16 09:00+03', 'Ankara');
SELECT record_tracking_event(5002, 'delivered', '2026-10-16 17:00+03', 'Ankara');
SELECT record_tracking_event(5003, 'picked_up', '2026-11-16 10:00+03', 'İstanbul');
SELECT record_tracking_event(5004, 'picked_up', '2026-12-04 10:00+03', 'İstanbul');
SELECT record_tracking_event(5004, 'delivered', '2026-12-05 14:00+03', 'İstanbul');

SELECT request_return(7001, 5001,
    (SELECT order_item_id FROM order_items WHERE order_id = 1001 AND product_sku = 'SKU-101'),
    2, 'Örnek müşteri iade talebi');

COMMIT;
