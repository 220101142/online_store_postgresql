BEGIN;
CREATE TABLE shop_categories (
    category_id integer PRIMARY KEY,
    category_name text NOT NULL UNIQUE
);
CREATE TABLE shop_customers (
    customer_id integer PRIMARY KEY,
    customer_name text NOT NULL,
    city text NOT NULL
);
CREATE TABLE shop_products (
    product_id integer PRIMARY KEY,
    category_id integer NOT NULL REFERENCES shop_categories,
    product_name text NOT NULL UNIQUE,
    list_price numeric(12,2) NOT NULL CHECK (list_price > 0)
);
CREATE TABLE shop_orders (
    order_id integer PRIMARY KEY,
    customer_id integer NOT NULL REFERENCES shop_customers,
    order_date date NOT NULL,
    status text NOT NULL CHECK (status IN ('paid','pending','cancelled'))
);
CREATE TABLE shop_order_items (
    order_id integer REFERENCES shop_orders,
    product_id integer REFERENCES shop_products,
    quantity integer NOT NULL CHECK (quantity > 0),
    unit_price numeric(12,2) NOT NULL CHECK (unit_price > 0),
    PRIMARY KEY (order_id, product_id)
);
CREATE TABLE shop_promotions (
    promo_id integer PRIMARY KEY,
    code text NOT NULL UNIQUE,
    discount_pct integer NOT NULL CHECK (discount_pct BETWEEN 1 AND 90)
);
CREATE TABLE shop_order_promotions (
    order_id integer PRIMARY KEY REFERENCES shop_orders,
    promo_id integer NOT NULL REFERENCES shop_promotions
);
CREATE TABLE shop_refunds (
    order_id integer NOT NULL,
    product_id integer NOT NULL,
    refunded_on date NOT NULL,
    reason text NOT NULL,
    PRIMARY KEY (order_id, product_id),
    FOREIGN KEY (order_id, product_id) REFERENCES shop_order_items
);
CREATE INDEX shop_orders_customer_date ON shop_orders(customer_id, order_date);
COMMIT;


