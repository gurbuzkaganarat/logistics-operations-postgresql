BEGIN;

-- 1. Sales are recognized on the order date at the actual line price.
-- The reporting month is defined in Europe/Istanbul local time.
CREATE VIEW monthly_product_sales AS
SELECT
    date_trunc('month', o.ordered_at AT TIME ZONE 'Europe/Istanbul')::date AS sales_month,
    oi.product_sku,
    p.product_name,
    COUNT(DISTINCT o.order_id) AS order_count,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.quantity * oi.unit_price_try) AS sales_try
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p ON p.product_sku = oi.product_sku
WHERE o.order_status <> 'cancelled'
GROUP BY 1, oi.product_sku, p.product_name;

-- 2. A delivery exception is an actual late delivery, a current failure,
-- or an undelivered shipment past its promised time. The caller chooses
-- the observation time so reports can be reproduced later.
CREATE FUNCTION report_delivery_exceptions(p_as_of timestamptz)
RETURNS TABLE (
    shipment_id bigint,
    order_id bigint,
    tracking_code varchar(50),
    carrier_name varchar(120),
    shipment_status varchar(20),
    promised_delivery_at timestamptz,
    delivered_at timestamptz,
    hours_late numeric,
    exception_reason text
)
LANGUAGE sql STABLE AS $$
    SELECT
        s.shipment_id,
        s.order_id,
        s.tracking_code,
        c.carrier_name,
        s.shipment_status,
        s.promised_delivery_at,
        s.delivered_at,
        ROUND(GREATEST(
            EXTRACT(EPOCH FROM (COALESCE(s.delivered_at, p_as_of) - s.promised_delivery_at)) / 3600,
            0
        )::numeric, 1) AS hours_late,
        CASE
            WHEN s.delivered_at > s.promised_delivery_at THEN 'late_delivered'
            WHEN s.shipment_status = 'failed' THEN 'delivery_failed'
            ELSE 'overdue_open'
        END AS exception_reason
    FROM shipments s
    JOIN carriers c ON c.carrier_code = s.carrier_code
    WHERE s.delivered_at > s.promised_delivery_at
       OR s.shipment_status = 'failed'
       OR (s.delivered_at IS NULL AND p_as_of > s.promised_delivery_at)
$$;

-- 3. The reorder point belongs to a warehouse and product pair.
CREATE VIEW stock_risk AS
SELECT
    sp.warehouse_code,
    w.warehouse_name,
    sp.product_sku,
    p.product_name,
    COALESCE(b.on_hand, 0) AS on_hand,
    COALESCE(b.reserved, 0) AS reserved,
    COALESCE(b.on_hand, 0) - COALESCE(b.reserved, 0) AS available,
    sp.reorder_point,
    sp.target_stock,
    sp.target_stock - (COALESCE(b.on_hand, 0) - COALESCE(b.reserved, 0))
        AS suggested_replenishment
FROM stock_policies sp
JOIN warehouses w ON w.warehouse_code = sp.warehouse_code
JOIN products p ON p.product_sku = sp.product_sku
LEFT JOIN inventory_balances b
    ON b.warehouse_code = sp.warehouse_code AND b.product_sku = sp.product_sku
WHERE COALESCE(b.on_hand, 0) - COALESCE(b.reserved, 0) <= sp.reorder_point;

-- 4. On-time rate uses delivered shipments only. In-progress shipments
-- are shown separately so their age does not distort the rate.
CREATE VIEW carrier_performance AS
SELECT
    c.carrier_code,
    c.carrier_name,
    COUNT(s.shipment_id) AS total_shipments,
    COUNT(s.shipment_id) FILTER (WHERE s.delivered_at IS NOT NULL) AS delivered_shipments,
    COUNT(s.shipment_id) FILTER (WHERE s.shipment_status = 'failed') AS currently_failed,
    COUNT(s.shipment_id) FILTER
        (WHERE s.delivered_at IS NULL AND s.shipment_status <> 'failed') AS still_open,
    COUNT(s.shipment_id) FILTER
        (WHERE s.delivered_at > s.promised_delivery_at) AS late_deliveries,
    ROUND(
        100.0 * COUNT(s.shipment_id) FILTER
            (WHERE s.delivered_at <= s.promised_delivery_at)
        / NULLIF(COUNT(s.shipment_id) FILTER (WHERE s.delivered_at IS NOT NULL), 0),
        1
    ) AS on_time_rate_pct,
    ROUND((AVG(EXTRACT(EPOCH FROM (s.delivered_at - s.shipped_at)) / 3600)
        FILTER (WHERE s.delivered_at IS NOT NULL))::numeric, 1) AS avg_transit_hours
FROM carriers c
LEFT JOIN shipments s ON s.carrier_code = c.carrier_code
GROUP BY c.carrier_code, c.carrier_name;

-- 5. This is the return REQUEST rate, not the rate of physically received
-- goods. Rejected requests do not count. Denominator: delivered units.
CREATE VIEW product_return_rates AS
WITH delivered AS (
    SELECT oi.product_sku, SUM(si.quantity) AS delivered_units
    FROM shipment_items si
    JOIN shipments s ON s.shipment_id = si.shipment_id
    JOIN order_items oi ON oi.order_item_id = si.order_item_id
    WHERE s.delivered_at IS NOT NULL
    GROUP BY oi.product_sku
), requested AS (
    SELECT oi.product_sku, SUM(r.quantity) AS requested_units
    FROM returns r
    JOIN order_items oi ON oi.order_item_id = r.order_item_id
    WHERE r.return_status <> 'rejected'
    GROUP BY oi.product_sku
)
SELECT
    d.product_sku,
    p.product_name,
    d.delivered_units,
    COALESCE(r.requested_units, 0) AS requested_return_units,
    ROUND(100.0 * COALESCE(r.requested_units, 0) / d.delivered_units, 1)
        AS return_request_rate_pct
FROM delivered d
JOIN products p ON p.product_sku = d.product_sku
LEFT JOIN requested r ON r.product_sku = d.product_sku;

COMMIT;
