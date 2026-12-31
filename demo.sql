SELECT '1. Sipariş 1004: müşteri, ürünler ve satır tutarları' AS demo_adimi;
SELECT o.order_id, c.customer_name, oi.product_sku, p.product_name,
       oi.quantity, oi.unit_price_try,
       oi.quantity * oi.unit_price_try AS line_total_try
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p ON p.product_sku = oi.product_sku
WHERE o.order_id = 1004
ORDER BY oi.product_sku;

SELECT '2. Sipariş 1004: iki depodan iki sevkiyat' AS demo_adimi;
SELECT s.shipment_id, s.warehouse_code, c.carrier_name,
       s.tracking_code, s.shipment_status,
       oi.product_sku, si.quantity AS shipped_quantity
FROM shipments s
JOIN carriers c ON c.carrier_code = s.carrier_code
JOIN shipment_items si ON si.shipment_id = s.shipment_id
JOIN order_items oi ON oi.order_item_id = si.order_item_id
WHERE s.order_id = 1004
ORDER BY s.shipment_id;

SELECT '3. Depo stok girişleri, fiziksel çıkışlar ve ayrılan stok' AS demo_adimi;
SELECT sm.warehouse_code, sm.product_sku, sm.movement_type,
       sm.quantity_delta, sm.reference_code
FROM stock_movements sm
WHERE sm.product_sku IN ('SKU-205', 'SKU-310')
ORDER BY sm.warehouse_code, sm.product_sku, sm.stock_movement_id;

SELECT warehouse_code, product_sku, on_hand, reserved,
       on_hand - reserved AS available
FROM inventory_balances
WHERE product_sku IN ('SKU-205', 'SKU-310')
ORDER BY warehouse_code, product_sku;

SELECT '4. Sevkiyat 5002: başarısız teslimat ve tekrar deneme' AS demo_adimi;
SELECT s.shipment_id, s.shipment_status AS current_status,
       te.event_code, te.occurred_at, te.location, te.event_note
FROM shipments s
JOIN tracking_events te ON te.shipment_id = s.shipment_id
WHERE s.shipment_id = 5002
ORDER BY te.occurred_at, te.tracking_event_id;

SELECT '5. İade 7001: talep edilen miktar' AS demo_adimi;
SELECT r.return_id, r.shipment_id, oi.product_sku,
       si.quantity AS shipped_quantity, r.quantity AS requested_return_quantity,
       r.return_status
FROM returns r
JOIN shipment_items si
  ON si.shipment_id = r.shipment_id AND si.order_item_id = r.order_item_id
JOIN order_items oi ON oi.order_item_id = r.order_item_id
WHERE r.return_id = 7001;
