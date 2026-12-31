BEGIN;

-- Extended synthetic scenarios. Run once after 003_seed.sql.
INSERT INTO customers (customer_id, customer_name, customer_email) VALUES
    ('C003', 'Zeynep Arslan', 'zeynep@example.test'),
    ('C004', 'Can Yılmaz', 'can@example.test'),
    ('C005', 'Elif Koç', 'elif@example.test');

INSERT INTO products (product_sku, product_name) VALUES
    ('SKU-420', 'Powerbank'),
    ('SKU-550', 'Kulaklık'),
    ('SKU-620', 'Defter');

INSERT INTO product_prices (product_sku, effective_from, price_try) VALUES
    ('SKU-420', '2026-11-01', 1200.00),
    ('SKU-550', '2026-10-01', 850.00),
    ('SKU-550', '2026-12-01', 900.00),
    ('SKU-620', '2026-09-01', 80.00);

INSERT INTO warehouses (warehouse_code, warehouse_name, city) VALUES
    ('WH-IZM', 'İzmir Deposu', 'İzmir');

INSERT INTO carriers (carrier_code, carrier_name) VALUES
    ('CR-3', 'Örnek Kargo C');

INSERT INTO orders
    (order_id, customer_id, ordered_at, order_status, recipient_name,
     shipping_city, shipping_district, shipping_address)
VALUES
    (1005, 'C003', '2026-12-01 09:00+03', 'confirmed', 'Zeynep Arslan',
     'İzmir', 'Konak', 'Demo Sokak 5'),
    (1006, 'C004', '2026-12-02 11:00+03', 'confirmed', 'Can Yılmaz',
     'İzmir', 'Bornova', 'Örnek Caddesi 4'),
    (1007, 'C003', '2026-12-04 10:00+03', 'confirmed', 'Zeynep Arslan',
     'İzmir', 'Konak', 'Demo Sokak 5'),
    (1008, 'C005', '2026-12-05 12:00+03', 'cancelled', 'Elif Koç',
     'İzmir', 'Karşıyaka', 'Test Mahallesi 7'),
    (1009, 'C004', '2026-12-06 14:00+03', 'confirmed', 'Can Yılmaz',
     'İzmir', 'Bornova', 'Örnek Caddesi 4');

INSERT INTO order_items (order_id, product_sku, quantity, unit_price_try) VALUES
    (1005, 'SKU-420', 3, 1200.00),
    (1005, 'SKU-550', 2, 900.00),
    (1006, 'SKU-550', 4, 900.00),
    (1007, 'SKU-620', 10, 80.00),
    (1008, 'SKU-420', 1, 1200.00),
    (1009, 'SKU-420', 1, 1100.00); -- Campaign price differs from catalog.

INSERT INTO stock_movements
    (warehouse_code, product_sku, quantity_delta, movement_type, reference_code)
VALUES
    ('WH-IZM', 'SKU-420', 20, 'receipt', 'demo-receipt-420'),
    ('WH-IZM', 'SKU-550', 15, 'receipt', 'demo-receipt-550'),
    ('WH-IZM', 'SKU-620', 30, 'receipt', 'demo-receipt-620');

INSERT INTO stock_policies
    (warehouse_code, product_sku, reorder_point, target_stock)
VALUES
    ('WH-IZM', 'SKU-420', 5, 25),
    ('WH-IZM', 'SKU-550', 5, 20),
    ('WH-IZM', 'SKU-620', 5, 25);

INSERT INTO shipments
    (shipment_id, order_id, warehouse_code, carrier_code, tracking_code,
     created_at, promised_delivery_at)
VALUES
    (5006, 1005, 'WH-IZM', 'CR-3', 'TRK-5006',
     '2026-12-02 08:00+03', '2026-12-05 18:00+03'),
    (5007, 1006, 'WH-IZM', 'CR-3', 'TRK-5007',
     '2026-12-03 08:00+03', '2026-12-10 18:00+03'),
    (5008, 1007, 'WH-IZM', 'CR-3', 'TRK-5008',
     '2026-12-05 08:00+03', '2026-12-07 18:00+03'),
    (5009, 1009, 'WH-IZM', 'CR-3', 'TRK-5009',
     '2026-12-07 08:00+03', '2026-12-07 18:00+03');

SELECT allocate_shipment_item(5006,
    (SELECT order_item_id FROM order_items WHERE order_id = 1005 AND product_sku = 'SKU-420'), 3);
SELECT allocate_shipment_item(5006,
    (SELECT order_item_id FROM order_items WHERE order_id = 1005 AND product_sku = 'SKU-550'), 2);
SELECT allocate_shipment_item(5007,
    (SELECT order_item_id FROM order_items WHERE order_id = 1006 AND product_sku = 'SKU-550'), 4);
SELECT allocate_shipment_item(5008,
    (SELECT order_item_id FROM order_items WHERE order_id = 1007 AND product_sku = 'SKU-620'), 10);
SELECT allocate_shipment_item(5009,
    (SELECT order_item_id FROM order_items WHERE order_id = 1009 AND product_sku = 'SKU-420'), 1);

INSERT INTO packages
    (package_code, shipment_id, weight_grams, length_mm, width_mm, height_mm)
VALUES
    ('PKG-5006-A', 5006, 1000, 300, 200, 150),
    ('PKG-5006-B', 5006, 700, 250, 200, 150),
    ('PKG-5007', 5007, 2000, 350, 250, 200),
    ('PKG-5008', 5008, 1500, 300, 250, 150),
    ('PKG-5009', 5009, 600, 250, 200, 100);

SELECT record_tracking_event(5006, 'picked_up', '2026-12-02 10:00+03', 'İzmir');
SELECT record_tracking_event(5006, 'delivered', '2026-12-04 12:00+03', 'İzmir');
SELECT record_tracking_event(5008, 'picked_up', '2026-12-05 10:00+03', 'İzmir');
SELECT record_tracking_event(5008, 'delivery_failed', '2026-12-06 14:00+03',
    'İzmir', 'Teslimat adresine ulaşılamadı');
SELECT record_tracking_event(5009, 'picked_up', '2026-12-07 10:00+03', 'İzmir');
SELECT record_tracking_event(5009, 'delivered', '2026-12-08 10:00+03', 'İzmir');

SELECT request_return(7002, 5009,
    (SELECT order_item_id FROM order_items WHERE order_id = 1009 AND product_sku = 'SKU-420'),
    1, 'Kampanyalı üründe örnek iade talebi');

COMMIT;
