-- 1. Monthly sales by product: quantity and actual TRY sales.
SELECT * FROM monthly_product_sales ORDER BY sales_month, product_sku;

-- 2. Late or failed deliveries at a fixed demo time.
-- For live operations replace the argument with CURRENT_TIMESTAMP.
SELECT * FROM report_delivery_exceptions('2026-12-08 12:00+03')
ORDER BY promised_delivery_at, shipment_id;

-- 3. Warehouse/product pairs at or below their reorder point.
SELECT * FROM stock_risk ORDER BY warehouse_code, product_sku;

-- 4. Carrier on-time performance and average transit time.
SELECT * FROM carrier_performance ORDER BY carrier_code;

-- 5. Return request rate among delivered units, by product.
SELECT * FROM product_return_rates ORDER BY product_sku;
