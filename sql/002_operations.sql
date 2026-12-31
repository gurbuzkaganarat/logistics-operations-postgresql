BEGIN;

-- The movement ledger is append-only. The balance is maintained in the same transaction.
CREATE FUNCTION apply_stock_movement() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO inventory_balances (warehouse_code, product_sku, on_hand)
    VALUES (NEW.warehouse_code, NEW.product_sku, 0)
    ON CONFLICT (warehouse_code, product_sku) DO NOTHING;

    UPDATE inventory_balances
    SET on_hand = on_hand + NEW.quantity_delta
    WHERE warehouse_code = NEW.warehouse_code
      AND product_sku = NEW.product_sku;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_apply_stock_movement
AFTER INSERT ON stock_movements
FOR EACH ROW EXECUTE FUNCTION apply_stock_movement();

CREATE FUNCTION reject_stock_movement_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Stock movements are append-only; add a correcting movement';
END;
$$;

CREATE TRIGGER trg_reject_stock_movement_change
BEFORE UPDATE OR DELETE ON stock_movements
FOR EACH ROW EXECUTE FUNCTION reject_stock_movement_change();

-- Locks serialize allocations of the same order item. Insufficient stock rolls back
-- both the shipment line and the stock movement.
CREATE FUNCTION allocate_shipment_item(
    p_shipment_id bigint,
    p_order_item_id bigint,
    p_quantity integer
) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_shipment shipments%ROWTYPE;
    v_item order_items%ROWTYPE;
    v_order_status varchar(20);
    v_allocated integer;
    v_on_hand integer;
    v_reserved integer;
BEGIN
    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Shipment quantity must be positive';
    END IF;

    SELECT * INTO STRICT v_shipment
    FROM shipments WHERE shipment_id = p_shipment_id FOR UPDATE;

    IF v_shipment.shipment_status <> 'created' THEN
        RAISE EXCEPTION 'Shipment % is no longer editable', p_shipment_id;
    END IF;

    SELECT * INTO STRICT v_item
    FROM order_items WHERE order_item_id = p_order_item_id FOR UPDATE;

    IF v_item.order_id <> v_shipment.order_id THEN
        RAISE EXCEPTION 'Order item and shipment belong to different orders';
    END IF;

    SELECT order_status INTO STRICT v_order_status
    FROM orders WHERE order_id = v_shipment.order_id;
    IF v_order_status <> 'confirmed' THEN
        RAISE EXCEPTION 'Order % must be confirmed before allocation', v_shipment.order_id;
    END IF;

    SELECT COALESCE(SUM(si.quantity), 0) INTO v_allocated
    FROM shipment_items si
    JOIN shipments s ON s.shipment_id = si.shipment_id
    WHERE si.order_item_id = p_order_item_id AND s.shipment_status <> 'cancelled';
    IF v_allocated + p_quantity > v_item.quantity THEN
        RAISE EXCEPTION 'Shipment allocation exceeds ordered quantity';
    END IF;

    SELECT on_hand, reserved INTO v_on_hand, v_reserved
    FROM inventory_balances
    WHERE warehouse_code = v_shipment.warehouse_code
      AND product_sku = v_item.product_sku
    FOR UPDATE;
    IF NOT FOUND OR v_on_hand - v_reserved < p_quantity THEN
        RAISE EXCEPTION 'Insufficient available stock for shipment %', p_shipment_id;
    END IF;

    UPDATE inventory_balances SET reserved = reserved + p_quantity
    WHERE warehouse_code = v_shipment.warehouse_code
      AND product_sku = v_item.product_sku;

    INSERT INTO shipment_items (shipment_id, order_id, order_item_id, quantity)
    VALUES (p_shipment_id, v_shipment.order_id, p_order_item_id, p_quantity);
END;
$$;

CREATE FUNCTION cancel_shipment(p_shipment_id bigint) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_shipment shipments%ROWTYPE;
    v_item record;
BEGIN
    SELECT * INTO STRICT v_shipment
    FROM shipments WHERE shipment_id = p_shipment_id FOR UPDATE;
    IF v_shipment.shipment_status <> 'created' THEN
        RAISE EXCEPTION 'Only a created shipment can be cancelled';
    END IF;

    FOR v_item IN
        SELECT oi.product_sku, si.quantity
        FROM shipment_items si
        JOIN order_items oi ON oi.order_item_id = si.order_item_id
        WHERE si.shipment_id = p_shipment_id
    LOOP
        UPDATE inventory_balances SET reserved = reserved - v_item.quantity
        WHERE warehouse_code = v_shipment.warehouse_code
          AND product_sku = v_item.product_sku;
    END LOOP;

    UPDATE shipments SET shipment_status = 'cancelled'
    WHERE shipment_id = p_shipment_id;
END;
$$;

CREATE FUNCTION record_tracking_event(
    p_shipment_id bigint,
    p_event_code varchar(30),
    p_occurred_at timestamptz,
    p_location varchar(150) DEFAULT NULL,
    p_event_note varchar(300) DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_shipment shipments%ROWTYPE;
    v_last_event_at timestamptz;
    v_next_status varchar(20);
    v_item record;
BEGIN
    SELECT * INTO STRICT v_shipment
    FROM shipments WHERE shipment_id = p_shipment_id FOR UPDATE;

    SELECT MAX(occurred_at) INTO v_last_event_at
    FROM tracking_events WHERE shipment_id = p_shipment_id;
    IF p_occurred_at < v_shipment.created_at
       OR (v_last_event_at IS NOT NULL AND p_occurred_at < v_last_event_at) THEN
        RAISE EXCEPTION 'Tracking event time is before shipment creation or previous event';
    END IF;

    IF p_event_code IN ('picked_up', 'in_transit', 'out_for_delivery')
       AND v_shipment.shipment_status IN ('created', 'in_transit', 'failed') THEN
        v_next_status := 'in_transit';
    ELSIF p_event_code = 'delivery_failed'
       AND v_shipment.shipment_status = 'in_transit' THEN
        v_next_status := 'failed';
    ELSIF p_event_code = 'delivered'
       AND v_shipment.shipment_status = 'in_transit' THEN
        v_next_status := 'delivered';
    ELSIF p_event_code = 'returned'
       AND v_shipment.shipment_status IN ('failed', 'delivered') THEN
        v_next_status := 'returned';
    ELSE
        RAISE EXCEPTION 'Invalid shipment transition: % -> %',
            v_shipment.shipment_status, p_event_code;
    END IF;

    IF v_shipment.shipment_status = 'created' AND NOT EXISTS
        (SELECT 1 FROM shipment_items WHERE shipment_id = p_shipment_id) THEN
        RAISE EXCEPTION 'A shipment needs at least one item before dispatch';
    END IF;

    IF v_shipment.shipment_status = 'created' AND v_next_status = 'in_transit' THEN
        FOR v_item IN
            SELECT si.order_item_id, si.quantity, oi.product_sku
            FROM shipment_items si
            JOIN order_items oi ON oi.order_item_id = si.order_item_id
            WHERE si.shipment_id = p_shipment_id
        LOOP
            UPDATE inventory_balances SET reserved = reserved - v_item.quantity
            WHERE warehouse_code = v_shipment.warehouse_code
              AND product_sku = v_item.product_sku;

            INSERT INTO stock_movements
                (warehouse_code, product_sku, quantity_delta, movement_type, reference_code)
            VALUES
                (v_shipment.warehouse_code, v_item.product_sku, -v_item.quantity,
                 'dispatch', 'shipment:' || p_shipment_id || ':item:' || v_item.order_item_id);
        END LOOP;
    END IF;

    INSERT INTO tracking_events
        (shipment_id, event_code, occurred_at, location, event_note)
    VALUES
        (p_shipment_id, p_event_code, p_occurred_at, p_location, p_event_note);

    UPDATE shipments SET
        shipment_status = v_next_status,
        shipped_at = CASE
            WHEN shipped_at IS NULL AND v_next_status = 'in_transit'
            THEN p_occurred_at ELSE shipped_at END,
        delivered_at = CASE
            WHEN p_event_code = 'delivered' THEN p_occurred_at ELSE delivered_at END
    WHERE shipment_id = p_shipment_id;
END;
$$;

CREATE FUNCTION request_return(
    p_return_id bigint,
    p_shipment_id bigint,
    p_order_item_id bigint,
    p_quantity integer,
    p_reason varchar(300)
) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_shipment shipments%ROWTYPE;
    v_shipped integer;
    v_requested integer;
BEGIN
    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Return quantity must be positive';
    END IF;

    SELECT * INTO STRICT v_shipment
    FROM shipments WHERE shipment_id = p_shipment_id FOR UPDATE;
    IF v_shipment.shipment_status <> 'delivered' THEN
        RAISE EXCEPTION 'Only delivered shipments can be returned by a customer';
    END IF;

    SELECT quantity INTO STRICT v_shipped
    FROM shipment_items
    WHERE shipment_id = p_shipment_id AND order_item_id = p_order_item_id;

    SELECT COALESCE(SUM(quantity), 0) INTO v_requested
    FROM returns
    WHERE shipment_id = p_shipment_id AND order_item_id = p_order_item_id
      AND return_status <> 'rejected';
    IF v_requested + p_quantity > v_shipped THEN
        RAISE EXCEPTION 'Return quantity exceeds shipped quantity';
    END IF;

    INSERT INTO returns
        (return_id, shipment_id, order_id, order_item_id, quantity, reason)
    VALUES
        (p_return_id, p_shipment_id, v_shipment.order_id,
         p_order_item_id, p_quantity, p_reason);
END;
$$;

COMMIT;
