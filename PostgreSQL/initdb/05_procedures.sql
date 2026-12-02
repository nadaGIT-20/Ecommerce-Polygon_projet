-- OPERATION CRITIQUE (version simple, 1 produit) :
-- le décrément de stock est fait par UN SEUL UPDATE conditionnel
-- (stock_quantity >= p_quantity). L'UPDATE pose un verrou de ligne ; une
-- transaction concurrente attend, puis ré-évalue la condition sur la ligne
-- mise à jour (READ COMMITTED). Anomalie évitée : lost update / survente.
CREATE OR REPLACE PROCEDURE create_order(
    p_customer_id INTEGER,
    p_product_id INTEGER,
    p_quantity INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_order_id INTEGER;
    v_price NUMERIC(10,2);
BEGIN
    IF app_current_customer() IS DISTINCT FROM p_customer_id THEN
        RAISE EXCEPTION 'Accès refusé : vous ne pouvez commander que pour votre compte';
    END IF;

    -- Check quantity
    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Quantity must be greater than zero';
    END IF;

    -- Check stock and decrease it safely
    UPDATE product
    SET stock_quantity = stock_quantity - p_quantity
    WHERE product_id = p_product_id
      AND stock_quantity >= p_quantity
    RETURNING price INTO v_price;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product does not exist or insufficient stock';
    END IF;

    -- Create the order
    INSERT INTO orders (customer_id, status, total_amount)
    VALUES (p_customer_id, 'pending', 0)
    RETURNING order_id INTO v_order_id;

    -- Add product to the order
    INSERT INTO order_items (
        order_id, product_id, quantity, unit_price
    )
    VALUES (
        v_order_id, p_product_id, p_quantity, v_price
    );
END;
$$;

-- Commande multi-produits (tableau de composites order_line[]).
-- Les produits sont verrouillés dans l'ordre croissant de product_id :
-- deux commandes concurrentes verrouillent dans le même ordre -> pas de deadlock.
CREATE OR REPLACE PROCEDURE create_order_multi(
    p_customer_id INTEGER,
    p_lines order_line[],
    INOUT p_order_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    r RECORD;
    v_price NUMERIC(10,2);
BEGIN
    IF app_current_customer() IS DISTINCT FROM p_customer_id THEN
        RAISE EXCEPTION 'Accès refusé : vous ne pouvez commander que pour votre compte';
    END IF;

    IF p_lines IS NULL OR array_length(p_lines, 1) IS NULL THEN
        RAISE EXCEPTION 'La commande doit contenir au moins une ligne';
    END IF;

    INSERT INTO orders (customer_id, status, total_amount)
    VALUES (p_customer_id, 'pending', 0)
    RETURNING order_id INTO p_order_id;

    FOR r IN
        SELECT product_id, SUM(quantity)::INTEGER AS qty
        FROM unnest(p_lines)
        GROUP BY product_id
        ORDER BY product_id
    LOOP
        IF r.qty IS NULL OR r.qty <= 0 THEN
            RAISE EXCEPTION 'Quantité invalide pour le produit %', r.product_id;
        END IF;

        UPDATE product
        SET stock_quantity = stock_quantity - r.qty
        WHERE product_id = r.product_id
          AND stock_quantity >= r.qty
        RETURNING price INTO v_price;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Produit % inexistant ou stock insuffisant', r.product_id;
        END IF;

        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        VALUES (p_order_id, r.product_id, r.qty, v_price);
    END LOOP;
END;
$$;

-- Paiement d'une commande en attente (verrou FOR UPDATE : pas de double paiement)
CREATE OR REPLACE PROCEDURE pay_order(
    p_order_id INTEGER,
    p_method VARCHAR
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_status VARCHAR(30);
    v_total NUMERIC(12,2);
    v_customer_id INTEGER;
BEGIN
    SELECT status, total_amount, customer_id
    INTO v_status, v_total, v_customer_id
    FROM orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Commande % introuvable', p_order_id;
    END IF;
    IF app_current_customer() IS DISTINCT FROM v_customer_id THEN
        RAISE EXCEPTION 'Accès refusé : cette commande ne vous appartient pas';
    END IF;
    IF v_status <> 'pending' THEN
        RAISE EXCEPTION 'Commande % non payable (statut : %)', p_order_id, v_status;
    END IF;
    IF v_total <= 0 THEN
        RAISE EXCEPTION 'Commande % vide', p_order_id;
    END IF;

    INSERT INTO payment (order_id, amount, payment_method, status)
    VALUES (p_order_id, v_total, p_method, 'completed');

    UPDATE orders SET status = 'paid' WHERE order_id = p_order_id;
END;
$$;

-- Annulation : le trigger trg_order_cancel_restock remet le stock
CREATE OR REPLACE PROCEDURE cancel_order(
    p_order_id INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_status VARCHAR(30);
    v_customer_id INTEGER;
BEGIN
    SELECT status, customer_id INTO v_status, v_customer_id
    FROM orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Commande % introuvable', p_order_id;
    END IF;
    IF app_current_customer() IS DISTINCT FROM v_customer_id THEN
        RAISE EXCEPTION 'Accès refusé : cette commande ne vous appartient pas';
    END IF;
    IF v_status NOT IN ('pending', 'paid') THEN
        RAISE EXCEPTION 'Commande % non annulable (statut : %)', p_order_id, v_status;
    END IF;

    UPDATE payment SET status = 'refunded'
    WHERE order_id = p_order_id AND status = 'completed';

    UPDATE orders SET status = 'cancelled' WHERE order_id = p_order_id;
END;
$$;

-- Inscription d'un nouveau client (+ son panier). La RLS sur customer interdit à app_write
-- d'insérer directement (customer_id inconnu à l'avance) : l'inscription passe par cette procédure.
CREATE OR REPLACE PROCEDURE register_customer(
    p_first_name VARCHAR,
    p_last_name VARCHAR,
    p_email VARCHAR,
    p_phone VARCHAR DEFAULT NULL,
    p_address address_type DEFAULT NULL,
    INOUT p_customer_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF p_email IS NULL OR p_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' THEN
        RAISE EXCEPTION 'Adresse e-mail invalide';
    END IF;
    IF coalesce(trim(p_first_name), '') = '' OR coalesce(trim(p_last_name), '') = '' THEN
        RAISE EXCEPTION 'Nom et prénom obligatoires';
    END IF;

    INSERT INTO customer (first_name, last_name, email, phone, address)
    VALUES (trim(p_first_name), trim(p_last_name), lower(trim(p_email)), p_phone, p_address)
    RETURNING customer_id INTO p_customer_id;

    INSERT INTO cart (customer_id) VALUES (p_customer_id);
END;
$$;
