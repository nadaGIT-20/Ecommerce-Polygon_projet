-- ===== Rôles =====
-- app_read  : lecture seule (catalogue, ses propres commandes)
-- app_write : lecture + écriture applicative (hérite de app_read)
-- app_admin : administration complète (hérite de app_write)
CREATE ROLE app_read  NOLOGIN;
CREATE ROLE app_write NOLOGIN IN ROLE app_read;
CREATE ROLE app_admin NOLOGIN IN ROLE app_write;

-- Comptes de connexion pour la démo
CREATE ROLE reader_user LOGIN PASSWORD 'reader' IN ROLE app_read;
CREATE ROLE writer_user LOGIN PASSWORD 'writer' IN ROLE app_write;
CREATE ROLE admin_user  LOGIN PASSWORD 'admin'  IN ROLE app_admin;

-- ===== Fermer les droits par défaut =====
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA public FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO app_read;

-- ===== Fonction d'identification du client courant (utilisée par la RLS) =====
-- L'application positionne : SET app.customer_id = '<id>' après authentification.
CREATE OR REPLACE FUNCTION app_current_customer()
RETURNS INTEGER
LANGUAGE sql
STABLE
AS $$
    SELECT NULLIF(current_setting('app.customer_id', true), '')::INTEGER;
$$;

-- ===== app_read : lecture =====
GRANT SELECT ON category, seller, product, review,
                orders, order_items, payment, cart, cart_items,
                v_order_summary, v_product_rating, mv_sales_by_category_month
    TO app_read;
-- Données personnelles : email, téléphone et adresse restent cachés (privilège par colonne)
GRANT SELECT (customer_id, first_name, last_name, created_at) ON customer TO app_read;
GRANT EXECUTE ON FUNCTION app_current_customer(), calculate_order_total(INTEGER),
                          count_customer_orders(INTEGER), get_product_rating(INTEGER),
                          get_customer_spending(INTEGER)
    TO app_read;

-- ===== app_write : écriture applicative =====
GRANT SELECT, INSERT, UPDATE ON customer TO app_write;
-- Les commandes, lignes, paiements et mouvements de stock ne sont pas modifiables directement.
-- Les opérations métier passent par des procédures SECURITY DEFINER qui vérifient l'identité du client.
GRANT INSERT, UPDATE, DELETE ON cart, cart_items, review TO app_write;
-- Le stock est modifié uniquement par les procédures de commande / annulation contrôlées.
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_write;
GRANT EXECUTE ON PROCEDURE create_order(INTEGER, INTEGER, INTEGER),
                           create_order_multi(INTEGER, order_line[], INTEGER),
                           pay_order(INTEGER, VARCHAR),
                           cancel_order(INTEGER),
                           register_customer(VARCHAR, VARCHAR, VARCHAR, VARCHAR, address_type, INTEGER)
    TO app_write;

-- ===== app_admin =====
GRANT ALL PRIVILEGES ON ALL TABLES    IN SCHEMA public TO app_admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO app_admin;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA public TO app_admin;

-- ===== Row-Level Security : chaque client ne voit que ses données =====
ALTER TABLE customer    ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders      ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment     ENABLE ROW LEVEL SECURITY;
ALTER TABLE cart        ENABLE ROW LEVEL SECURITY;
ALTER TABLE cart_items  ENABLE ROW LEVEL SECURITY;

-- Les policies visent app_read ; app_write et app_admin en héritent par appartenance de rôle.
CREATE POLICY customer_own ON customer FOR ALL TO app_read
    USING (customer_id = app_current_customer())
    WITH CHECK (customer_id = app_current_customer());

CREATE POLICY orders_own ON orders FOR ALL TO app_read
    USING (customer_id = app_current_customer())
    WITH CHECK (customer_id = app_current_customer());

CREATE POLICY order_items_own ON order_items FOR ALL TO app_read
    USING (EXISTS (SELECT 1 FROM orders o WHERE o.order_id = order_items.order_id))
    WITH CHECK (EXISTS (SELECT 1 FROM orders o WHERE o.order_id = order_items.order_id));

CREATE POLICY payment_own ON payment FOR ALL TO app_read
    USING (EXISTS (SELECT 1 FROM orders o WHERE o.order_id = payment.order_id))
    WITH CHECK (EXISTS (SELECT 1 FROM orders o WHERE o.order_id = payment.order_id));

CREATE POLICY cart_own ON cart FOR ALL TO app_read
    USING (customer_id = app_current_customer())
    WITH CHECK (customer_id = app_current_customer());

CREATE POLICY cart_items_own ON cart_items FOR ALL TO app_read
    USING (EXISTS (SELECT 1 FROM cart c WHERE c.cart_id = cart_items.cart_id))
    WITH CHECK (EXISTS (SELECT 1 FROM cart c WHERE c.cart_id = cart_items.cart_id));

-- review : lecture pour tous, écriture limitée à ses propres avis
ALTER TABLE review ENABLE ROW LEVEL SECURITY;
CREATE POLICY review_read       ON review FOR SELECT TO app_read  USING (true);
CREATE POLICY review_own_insert ON review FOR INSERT TO app_write WITH CHECK (customer_id = app_current_customer());
CREATE POLICY review_own_update ON review FOR UPDATE TO app_write USING (customer_id = app_current_customer())
                                                                  WITH CHECK (customer_id = app_current_customer());
CREATE POLICY review_own_delete ON review FOR DELETE TO app_write USING (customer_id = app_current_customer());
CREATE POLICY review_admin      ON review FOR ALL TO app_admin USING (true) WITH CHECK (true);

-- Note : le propriétaire des tables (student, superuser dans le lab) contourne toujours la RLS ;
-- c'est pourquoi les démos utilisent SET ROLE vers app_read / app_write / app_admin.

-- L'administrateur voit tout
CREATE POLICY customer_admin    ON customer    FOR ALL TO app_admin USING (true) WITH CHECK (true);
CREATE POLICY orders_admin      ON orders      FOR ALL TO app_admin USING (true) WITH CHECK (true);
CREATE POLICY order_items_admin ON order_items FOR ALL TO app_admin USING (true) WITH CHECK (true);
CREATE POLICY payment_admin     ON payment     FOR ALL TO app_admin USING (true) WITH CHECK (true);
CREATE POLICY cart_admin        ON cart        FOR ALL TO app_admin USING (true) WITH CHECK (true);
CREATE POLICY cart_items_admin  ON cart_items  FOR ALL TO app_admin USING (true) WITH CHECK (true);
