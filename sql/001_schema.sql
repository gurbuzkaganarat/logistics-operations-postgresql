BEGIN;

CREATE TABLE customers (
    customer_id varchar(20) PRIMARY KEY,
    customer_name varchar(150) NOT NULL,
    customer_email varchar(254) NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE products (
    product_sku varchar(30) PRIMARY KEY,
    product_name varchar(150) NOT NULL,
    active boolean NOT NULL DEFAULT true
);

CREATE TABLE product_prices (
    product_sku varchar(30) NOT NULL REFERENCES products(product_sku),
    effective_from date NOT NULL,
    price_try numeric(12,2) NOT NULL CHECK (price_try >= 0),
    PRIMARY KEY (product_sku, effective_from)
);

CREATE TABLE warehouses (
    warehouse_code varchar(20) PRIMARY KEY,
    warehouse_name varchar(120) NOT NULL,
    city varchar(100) NOT NULL,
    active boolean NOT NULL DEFAULT true
);

CREATE TABLE carriers (
    carrier_code varchar(20) PRIMARY KEY,
    carrier_name varchar(120) NOT NULL
);

CREATE TABLE orders (
    order_id bigint PRIMARY KEY,
    customer_id varchar(20) NOT NULL REFERENCES customers(customer_id),
    ordered_at timestamptz NOT NULL,
    order_status varchar(20) NOT NULL DEFAULT 'new'
        CHECK (order_status IN ('new', 'confirmed', 'cancelled')),
    recipient_name varchar(150) NOT NULL,
    shipping_city varchar(100) NOT NULL,
    shipping_district varchar(100) NOT NULL,
    shipping_address varchar(300) NOT NULL
);

CREATE TABLE order_items (
    order_item_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES orders(order_id),
    product_sku varchar(30) NOT NULL REFERENCES products(product_sku),
    quantity integer NOT NULL CHECK (quantity > 0),
    unit_price_try numeric(12,2) NOT NULL CHECK (unit_price_try >= 0),
    UNIQUE (order_id, product_sku),
    UNIQUE (order_item_id, order_id)
);

CREATE TABLE inventory_balances (
    warehouse_code varchar(20) NOT NULL REFERENCES warehouses(warehouse_code),
    product_sku varchar(30) NOT NULL REFERENCES products(product_sku),
    on_hand integer NOT NULL CHECK (on_hand >= 0),
    reserved integer NOT NULL DEFAULT 0 CHECK (reserved >= 0),
    CHECK (reserved <= on_hand),
    PRIMARY KEY (warehouse_code, product_sku)
);

CREATE TABLE stock_policies (
    warehouse_code varchar(20) NOT NULL REFERENCES warehouses(warehouse_code),
    product_sku varchar(30) NOT NULL REFERENCES products(product_sku),
    reorder_point integer NOT NULL CHECK (reorder_point >= 0),
    target_stock integer NOT NULL CHECK (target_stock > reorder_point),
    PRIMARY KEY (warehouse_code, product_sku)
);

CREATE TABLE stock_movements (
    stock_movement_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    warehouse_code varchar(20) NOT NULL REFERENCES warehouses(warehouse_code),
    product_sku varchar(30) NOT NULL REFERENCES products(product_sku),
    quantity_delta integer NOT NULL CHECK (quantity_delta <> 0),
    movement_type varchar(20) NOT NULL
        CHECK (movement_type IN ('receipt', 'dispatch', 'adjustment', 'return')),
    reference_code varchar(100) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (warehouse_code, product_sku, movement_type, reference_code),
    CHECK (
        (movement_type IN ('receipt', 'return') AND quantity_delta > 0)
        OR (movement_type = 'dispatch' AND quantity_delta < 0)
        OR movement_type = 'adjustment'
    )
);

CREATE TABLE shipments (
    shipment_id bigint PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES orders(order_id),
    warehouse_code varchar(20) NOT NULL REFERENCES warehouses(warehouse_code),
    carrier_code varchar(20) NOT NULL REFERENCES carriers(carrier_code),
    tracking_code varchar(50) NOT NULL UNIQUE,
    promised_delivery_at timestamptz NOT NULL,
    shipment_status varchar(20) NOT NULL DEFAULT 'created'
        CHECK (shipment_status IN
            ('created', 'in_transit', 'delivered', 'failed', 'returned', 'cancelled')),
    created_at timestamptz NOT NULL DEFAULT now(),
    shipped_at timestamptz,
    delivered_at timestamptz,
    CHECK (promised_delivery_at > created_at),
    UNIQUE (shipment_id, order_id)
);

CREATE TABLE shipment_items (
    shipment_id bigint NOT NULL,
    order_id bigint NOT NULL,
    order_item_id bigint NOT NULL,
    quantity integer NOT NULL CHECK (quantity > 0),
    PRIMARY KEY (shipment_id, order_item_id),
    FOREIGN KEY (shipment_id, order_id) REFERENCES shipments(shipment_id, order_id),
    FOREIGN KEY (order_item_id, order_id) REFERENCES order_items(order_item_id, order_id)
);

CREATE TABLE packages (
    package_code varchar(50) PRIMARY KEY,
    shipment_id bigint NOT NULL REFERENCES shipments(shipment_id),
    weight_grams integer NOT NULL CHECK (weight_grams > 0),
    length_mm integer NOT NULL CHECK (length_mm > 0),
    width_mm integer NOT NULL CHECK (width_mm > 0),
    height_mm integer NOT NULL CHECK (height_mm > 0)
);

CREATE TABLE tracking_events (
    tracking_event_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shipment_id bigint NOT NULL REFERENCES shipments(shipment_id),
    event_code varchar(30) NOT NULL CHECK (event_code IN
        ('picked_up', 'in_transit', 'out_for_delivery', 'delivery_failed', 'delivered', 'returned')),
    occurred_at timestamptz NOT NULL,
    location varchar(150),
    event_note varchar(300)
);

CREATE TABLE returns (
    return_id bigint PRIMARY KEY,
    shipment_id bigint NOT NULL,
    order_id bigint NOT NULL,
    order_item_id bigint NOT NULL,
    quantity integer NOT NULL CHECK (quantity > 0),
    reason varchar(300) NOT NULL,
    return_status varchar(20) NOT NULL DEFAULT 'requested'
        CHECK (return_status IN ('requested', 'received', 'rejected')),
    created_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (shipment_id, order_item_id) REFERENCES shipment_items(shipment_id, order_item_id),
    FOREIGN KEY (shipment_id, order_id) REFERENCES shipments(shipment_id, order_id),
    FOREIGN KEY (order_item_id, order_id) REFERENCES order_items(order_item_id, order_id)
);

CREATE INDEX idx_orders_customer_date ON orders (customer_id, ordered_at DESC);
CREATE INDEX idx_orders_date ON orders (ordered_at);
CREATE INDEX idx_order_items_product ON order_items (product_sku);
CREATE INDEX idx_product_prices_date ON product_prices (product_sku, effective_from DESC);
CREATE INDEX idx_stock_movements_created ON stock_movements (created_at DESC);
CREATE INDEX idx_shipments_order ON shipments (order_id);
CREATE INDEX idx_tracking_events_timeline ON tracking_events (shipment_id, occurred_at, tracking_event_id);
CREATE INDEX idx_returns_shipment ON returns (shipment_id);

COMMIT;
