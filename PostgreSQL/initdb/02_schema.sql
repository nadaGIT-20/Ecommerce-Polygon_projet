-- 1. CUSTOMER TABLE
CREATE TABLE customer (
    customer_id SERIAL PRIMARY KEY,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    phone VARCHAR(20),
    address address_type,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 2. CATEGORY TABLE
CREATE TABLE category (
    category_id SERIAL PRIMARY KEY,
    name VARCHAR(100) UNIQUE NOT NULL,
    description TEXT
);

-- 2b. SELLER TABLE (place de marché multi-vendeurs)
CREATE TABLE seller (
    seller_id SERIAL PRIMARY KEY,
    name VARCHAR(100) UNIQUE NOT NULL,
    city VARCHAR(50) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 3. PRODUCT TABLE
CREATE TABLE product (
    product_id SERIAL PRIMARY KEY,
    name VARCHAR(150) NOT NULL,
    description TEXT,
    price NUMERIC(10,2) NOT NULL CHECK (price > 0),
    stock_quantity INTEGER NOT NULL DEFAULT 0
        CHECK (stock_quantity >= 0),
    category_id INTEGER NOT NULL,
    seller_id INTEGER NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    tags TEXT[] DEFAULT '{}',

    FOREIGN KEY (category_id)
        REFERENCES category(category_id),
    FOREIGN KEY (seller_id)
        REFERENCES seller(seller_id)
);

-- 4. CART TABLE
CREATE TABLE cart (
    cart_id SERIAL PRIMARY KEY,
    customer_id INTEGER UNIQUE NOT NULL,

    FOREIGN KEY (customer_id)
        REFERENCES customer(customer_id)
);

-- 5. CART ITEMS TABLE
CREATE TABLE cart_items (
    cart_item_id SERIAL PRIMARY KEY,
    cart_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),

    FOREIGN KEY (cart_id) REFERENCES cart(cart_id),
    FOREIGN KEY (product_id) REFERENCES product(product_id),

    UNIQUE (cart_id, product_id)
);

-- 6. ORDER TABLE
CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    customer_id INTEGER NOT NULL,
    order_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(30) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending','paid','shipped','delivered','cancelled')),
    total_amount NUMERIC(12,2) NOT NULL DEFAULT 0
        CHECK (total_amount >= 0),

    FOREIGN KEY (customer_id)
        REFERENCES customer(customer_id)
);

-- 7. ORDER ITEMS TABLE
CREATE TABLE order_items (
    order_item_id SERIAL PRIMARY KEY,
    order_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(10,2) NOT NULL CHECK (unit_price > 0),

    FOREIGN KEY (order_id) REFERENCES orders(order_id),
    FOREIGN KEY (product_id) REFERENCES product(product_id),

    UNIQUE (order_id, product_id)
);

-- 8. PAYMENT TABLE
CREATE TABLE payment (
    payment_id SERIAL PRIMARY KEY,
    order_id INTEGER UNIQUE NOT NULL,
    payment_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    amount NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    payment_method VARCHAR(30) NOT NULL
        CHECK (payment_method IN ('card','cash_on_delivery','bank_transfer')),
    status VARCHAR(30) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending','completed','failed','refunded')),

    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);

-- 9. REVIEW TABLE
CREATE TABLE review (
    review_id SERIAL PRIMARY KEY,
    customer_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment TEXT,
    review_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (customer_id) REFERENCES customer(customer_id),
    FOREIGN KEY (product_id) REFERENCES product(product_id),

    UNIQUE (customer_id, product_id)
);

-- 10. AUDIT : HIERARCHIE D'HERITAGE (table parent + 2 tables filles)
-- Le parent porte les colonnes communes ; chaque fille ajoute ses colonnes propres.
-- SELECT * FROM audit_log   -> lit parent + filles
-- SELECT * FROM ONLY audit_log -> lit uniquement le parent
-- changed_by = SESSION_USER (le compte connecté) : CURRENT_USER donnerait le propriétaire des fonctions SECURITY DEFINER.
-- Les PK sont déclarées explicitement sur le parent et chaque fille : elles ne sont pas héritées.
CREATE TABLE audit_log (
    audit_id BIGSERIAL PRIMARY KEY,
    table_name VARCHAR(50) NOT NULL,
    operation VARCHAR(10) NOT NULL,
    changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    changed_by VARCHAR(63) NOT NULL DEFAULT SESSION_USER,
    details JSONB
);

CREATE TABLE order_status_audit (
    order_id INTEGER NOT NULL,
    old_status VARCHAR(30),
    new_status VARCHAR(30) NOT NULL,
    CONSTRAINT order_status_audit_pk PRIMARY KEY (audit_id)
) INHERITS (audit_log);

CREATE TABLE stock_audit (
    product_id INTEGER NOT NULL,
    old_qty INTEGER NOT NULL,
    new_qty INTEGER NOT NULL,
    CONSTRAINT stock_audit_pk PRIMARY KEY (audit_id)
) INHERITS (audit_log);
