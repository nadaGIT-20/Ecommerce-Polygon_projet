
CREATE OR REPLACE FUNCTION calculate_order_total(
    p_order_id INTEGER
)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
AS $$
DECLARE
    v_total NUMERIC(12,2);
BEGIN
    SELECT COALESCE(SUM(quantity * unit_price), 0)
    INTO v_total
    FROM order_items
    WHERE order_id = p_order_id;

    RETURN v_total;
END;
$$;

CREATE OR REPLACE FUNCTION count_customer_orders(
    p_customer_id INTEGER
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM orders
    WHERE customer_id = p_customer_id;

    RETURN v_count;
END;
$$;

-- Note moyenne d'un produit (NULL s'il n'a aucun avis)
CREATE OR REPLACE FUNCTION get_product_rating(
    p_product_id INTEGER
)
RETURNS NUMERIC(3,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_avg NUMERIC(3,2);
BEGIN
    SELECT ROUND(AVG(rating), 2)
    INTO v_avg
    FROM review
    WHERE product_id = p_product_id;

    RETURN v_avg;
END;
$$;

-- Montant total dépensé par un client (commandes non annulées)
CREATE OR REPLACE FUNCTION get_customer_spending(
    p_customer_id INTEGER
)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total NUMERIC(12,2);
BEGIN
    SELECT COALESCE(SUM(total_amount), 0)
    INTO v_total
    FROM orders
    WHERE customer_id = p_customer_id
      AND status <> 'cancelled';

    RETURN v_total;
END;
$$;
