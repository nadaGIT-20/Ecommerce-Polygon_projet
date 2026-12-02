-- SECURITY DEFINER : le rôle applicatif n'a PAS le droit de modifier total_amount ; seul ce trigger le fait.
CREATE OR REPLACE FUNCTION update_order_total()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        UPDATE orders
        SET total_amount = calculate_order_total(OLD.order_id)
        WHERE order_id = OLD.order_id;

    ELSIF TG_OP = 'UPDATE' THEN
        -- Si la ligne change de commande, recalculer les deux totaux.
        IF OLD.order_id IS DISTINCT FROM NEW.order_id THEN
            UPDATE orders
            SET total_amount = calculate_order_total(OLD.order_id)
            WHERE order_id = OLD.order_id;
        END IF;

        UPDATE orders
        SET total_amount = calculate_order_total(NEW.order_id)
        WHERE order_id = NEW.order_id;

    ELSE -- INSERT
        UPDATE orders
        SET total_amount = calculate_order_total(NEW.order_id)
        WHERE order_id = NEW.order_id;
    END IF;

    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_update_order_total
AFTER INSERT OR UPDATE OR DELETE
ON order_items
FOR EACH ROW
EXECUTE FUNCTION update_order_total();

-- Trigger 2 : audit des changements de statut d'une commande (table fille de audit_log)
CREATE OR REPLACE FUNCTION log_order_status_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    INSERT INTO order_status_audit
        (table_name, operation, order_id, old_status, new_status, details)
    VALUES
        ('orders', 'UPDATE', OLD.order_id, OLD.status, NEW.status,
         jsonb_build_object('total_amount', NEW.total_amount));
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_order_status_audit
AFTER UPDATE OF status ON orders
FOR EACH ROW
WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION log_order_status_change();

-- Trigger 3 : remise en stock quand une commande est annulée
CREATE OR REPLACE FUNCTION restock_on_cancel()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE product p
    SET stock_quantity = p.stock_quantity + oi.quantity
    FROM order_items oi
    WHERE oi.order_id = NEW.order_id
      AND p.product_id = oi.product_id;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_order_cancel_restock
AFTER UPDATE OF status ON orders
FOR EACH ROW
WHEN (NEW.status = 'cancelled' AND OLD.status <> 'cancelled')
EXECUTE FUNCTION restock_on_cancel();

-- Trigger 4 : audit des mouvements de stock (table fille de audit_log)
CREATE OR REPLACE FUNCTION log_stock_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    INSERT INTO stock_audit
        (table_name, operation, product_id, old_qty, new_qty)
    VALUES
        ('product', 'UPDATE', NEW.product_id, OLD.stock_quantity, NEW.stock_quantity);
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_product_stock_audit
AFTER UPDATE OF stock_quantity ON product
FOR EACH ROW
WHEN (OLD.stock_quantity IS DISTINCT FROM NEW.stock_quantity)
EXECUTE FUNCTION log_stock_change();

-- Trigger 5 : garde-fou des transitions de statut (empêche de passer une commande à 'paid'
-- ou 'delivered' sans paiement, ou de revenir en arrière)
CREATE OR REPLACE FUNCTION check_order_status_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT (   (OLD.status = 'pending' AND NEW.status IN ('paid','cancelled'))
            OR (OLD.status = 'paid'    AND NEW.status IN ('shipped','cancelled'))
            OR (OLD.status = 'shipped' AND NEW.status = 'delivered')) THEN
        RAISE EXCEPTION 'Transition de statut interdite : % -> %', OLD.status, NEW.status;
    END IF;
    IF NEW.status IN ('paid','shipped','delivered')
       AND NOT EXISTS (SELECT 1 FROM payment WHERE order_id = NEW.order_id AND status = 'completed') THEN
        RAISE EXCEPTION 'Commande % : aucun paiement complété', NEW.order_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_order_status_guard
BEFORE UPDATE OF status ON orders
FOR EACH ROW
WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION check_order_status_transition();

-- Trigger 6 : le montant d'un paiement doit être égal au total de la commande
CREATE OR REPLACE FUNCTION check_payment_amount()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_total NUMERIC(12,2);
BEGIN
    SELECT total_amount INTO v_total FROM orders WHERE order_id = NEW.order_id;
    IF v_total IS NULL OR NEW.amount <> v_total THEN
        RAISE EXCEPTION 'Montant du paiement (%) différent du total de la commande (%)', NEW.amount, v_total;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_payment_amount
BEFORE INSERT ON payment
FOR EACH ROW
EXECUTE FUNCTION check_payment_amount();