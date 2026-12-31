DO $$
DECLARE
    v_actual numeric(12,2);
    v_count bigint;
    v_failed boolean;
BEGIN
    SELECT SUM(oi.quantity * oi.unit_price_try) INTO v_actual
    FROM orders o JOIN order_items oi USING (order_id)
    WHERE date_trunc('month', o.ordered_at AT TIME ZONE 'Europe/Istanbul')::date = '2026-09-01';
    IF v_actual IS DISTINCT FROM 20000.00 THEN
        RAISE EXCEPTION 'September revenue mismatch: %', v_actual;
    END IF;

    SELECT SUM(oi.quantity * oi.unit_price_try) INTO v_actual
    FROM orders o JOIN order_items oi USING (order_id)
    WHERE date_trunc('month', o.ordered_at AT TIME ZONE 'Europe/Istanbul')::date = '2026-10-01';
    IF v_actual IS DISTINCT FROM 13500.00 THEN
        RAISE EXCEPTION 'October revenue mismatch: %', v_actual;
    END IF;

    SELECT SUM(oi.quantity * oi.unit_price_try) INTO v_actual
    FROM orders o JOIN order_items oi USING (order_id)
    WHERE date_trunc('month', o.ordered_at AT TIME ZONE 'Europe/Istanbul')::date = '2026-11-01';
    IF v_actual IS DISTINCT FROM 10000.00 THEN
        RAISE EXCEPTION 'November revenue mismatch: %', v_actual;
    END IF;

    SELECT COALESCE(SUM(sales_try), 0) INTO v_actual
    FROM monthly_product_sales WHERE sales_month = '2026-12-01';
    IF v_actual IS DISTINCT FROM 12320.00 THEN
        RAISE EXCEPTION 'December revenue or cancelled-order filtering mismatch: %', v_actual;
    END IF;

    IF (SELECT COUNT(*) FROM customers) <> 5
       OR (SELECT COUNT(*) FROM products) <> 6
       OR (SELECT COUNT(*) FROM orders) <> 9
       OR (SELECT COUNT(*) FROM shipments) <> 9
       OR (SELECT COUNT(*) FROM packages) <> 10 THEN
        RAISE EXCEPTION 'Synthetic scenario counts mismatch';
    END IF;

    IF (SELECT on_hand FROM inventory_balances
        WHERE warehouse_code = 'WH-IST' AND product_sku = 'SKU-101') <> 50 THEN
        RAISE EXCEPTION 'Inventory balance mismatch';
    END IF;

    IF (SELECT on_hand FROM inventory_balances
        WHERE warehouse_code = 'WH-ANK' AND product_sku = 'SKU-310') <> 5
       OR (SELECT reserved FROM inventory_balances
           WHERE warehouse_code = 'WH-ANK' AND product_sku = 'SKU-310') <> 1 THEN
        RAISE EXCEPTION 'Created shipment should reserve stock, not dispatch it';
    END IF;

    IF EXISTS (SELECT 1 FROM stock_movements
        WHERE reference_code LIKE 'shipment:5005:%') THEN
        RAISE EXCEPTION 'Created shipment posted a physical stock movement';
    END IF;

    IF (SELECT COUNT(*) FROM shipments WHERE order_id = 1004) <> 2 THEN
        RAISE EXCEPTION 'Split shipment missing';
    END IF;

    IF (SELECT shipment_status FROM shipments WHERE shipment_id = 5002) <> 'delivered' THEN
        RAISE EXCEPTION 'Retry delivery status mismatch';
    END IF;

    IF (SELECT quantity FROM returns WHERE return_id = 7001) <> 2 THEN
        RAISE EXCEPTION 'Return request missing';
    END IF;

    IF (SELECT COUNT(*) FROM packages WHERE shipment_id = 5006) <> 2
       OR (SELECT shipment_status FROM shipments WHERE shipment_id = 5008) <> 'failed'
       OR (SELECT reserved FROM inventory_balances
           WHERE warehouse_code = 'WH-IZM' AND product_sku = 'SKU-550') <> 4 THEN
        RAISE EXCEPTION 'Extended shipment scenarios mismatch';
    END IF;

    IF (SELECT unit_price_try FROM order_items WHERE order_id = 1009) <> 1100.00
       OR (SELECT price_try FROM product_prices
           WHERE product_sku = 'SKU-420' AND effective_from = '2026-11-01') <> 1200.00 THEN
        RAISE EXCEPTION 'Campaign price scenario mismatch';
    END IF;

    IF (SELECT COUNT(*) FROM monthly_product_sales
        WHERE product_sku = 'SKU-101') <> 3 THEN
        RAISE EXCEPTION 'Monthly product sales report mismatch';
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM report_delivery_exceptions('2026-12-08 12:00+03');
    IF v_count <> 5 THEN
        RAISE EXCEPTION 'Delivery exception report mismatch: %', v_count;
    END IF;

    IF (SELECT COUNT(*) FROM stock_risk) <> 2
       OR (SELECT suggested_replenishment FROM stock_risk
           WHERE warehouse_code = 'WH-IST' AND product_sku = 'SKU-101') <> 70 THEN
        RAISE EXCEPTION 'Stock risk report mismatch';
    END IF;

    IF (SELECT available FROM stock_risk
        WHERE warehouse_code = 'WH-ANK' AND product_sku = 'SKU-310') <> 4 THEN
        RAISE EXCEPTION 'Stock risk should use available quantity';
    END IF;

    IF (SELECT on_time_rate_pct FROM carrier_performance
        WHERE carrier_code = 'CR-1') <> 100.0
       OR (SELECT on_time_rate_pct FROM carrier_performance
           WHERE carrier_code = 'CR-2') <> 0.0
       OR (SELECT on_time_rate_pct FROM carrier_performance
           WHERE carrier_code = 'CR-3') <> 50.0 THEN
        RAISE EXCEPTION 'Carrier performance report mismatch';
    END IF;

    IF (SELECT return_request_rate_pct FROM product_return_rates
        WHERE product_sku = 'SKU-101') <> 2.5
       OR (SELECT return_request_rate_pct FROM product_return_rates
           WHERE product_sku = 'SKU-420') <> 25.0 THEN
        RAISE EXCEPTION 'Product return rate mismatch';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM allocate_shipment_item(5005,
            (SELECT order_item_id FROM order_items
             WHERE order_id = 1004 AND product_sku = 'SKU-310'), 1);
    EXCEPTION WHEN OTHERS THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'Over-allocation was accepted';
    END IF;

    v_failed := false;
    BEGIN
        INSERT INTO stock_movements
            (warehouse_code, product_sku, quantity_delta, movement_type, reference_code)
        VALUES ('WH-IST', 'SKU-101', -999, 'dispatch', 'test-insufficient-stock');
    EXCEPTION WHEN OTHERS THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'Negative inventory was accepted';
    END IF;

    v_failed := false;
    BEGIN
        INSERT INTO stock_movements
            (warehouse_code, product_sku, quantity_delta, movement_type, reference_code)
        VALUES ('WH-ANK', 'SKU-310', -5, 'adjustment', 'test-reserved-stock');
    EXCEPTION WHEN OTHERS THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'Reserved inventory was consumed by an adjustment';
    END IF;

    BEGIN
        PERFORM cancel_shipment(5005);
        IF (SELECT reserved FROM inventory_balances
            WHERE warehouse_code = 'WH-ANK' AND product_sku = 'SKU-310') <> 0 THEN
            RAISE EXCEPTION 'Cancellation did not release reserved stock';
        END IF;
        RAISE EXCEPTION SQLSTATE 'ZZ001' USING MESSAGE = 'Rollback cancellation probe';
    EXCEPTION WHEN SQLSTATE 'ZZ001' THEN NULL;
    END;
    IF (SELECT shipment_status FROM shipments WHERE shipment_id = 5005) <> 'created'
       OR (SELECT reserved FROM inventory_balances
           WHERE warehouse_code = 'WH-ANK' AND product_sku = 'SKU-310') <> 1 THEN
        RAISE EXCEPTION 'Cancellation probe was not rolled back';
    END IF;

    v_failed := false;
    BEGIN
        PERFORM request_return(7999, 5001,
            (SELECT order_item_id FROM order_items WHERE order_id = 1001),
            49, 'Test');
    EXCEPTION WHEN OTHERS THEN v_failed := true;
    END;
    IF NOT v_failed THEN
        RAISE EXCEPTION 'Excess return quantity was accepted';
    END IF;
END;
$$;

SELECT 'All logistics checks passed' AS result;
