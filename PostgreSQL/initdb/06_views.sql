-- Vue 1 : résumé des commandes (security_invoker : la RLS de l'appelant s'applique)
CREATE OR REPLACE VIEW v_order_summary
WITH (security_invoker = true) AS
SELECT
    o.order_id,
    c.customer_id,
    c.first_name,
    c.last_name,
    o.order_date,
    o.status,
    o.total_amount,
    COALESCE(SUM(oi.quantity), 0) AS items_count,
    p.status AS payment_status
FROM orders o
JOIN customer c ON c.customer_id = o.customer_id
LEFT JOIN order_items oi ON oi.order_id = o.order_id
LEFT JOIN payment p ON p.order_id = o.order_id
GROUP BY o.order_id, c.customer_id, p.payment_id;

-- Vue 2 : note moyenne et nombre d'avis par produit
CREATE OR REPLACE VIEW v_product_rating AS
SELECT
    p.product_id,
    p.name,
    p.price,
    COUNT(r.review_id) AS review_count,
    ROUND(AVG(r.rating), 2) AS avg_rating
FROM product p
LEFT JOIN review r ON r.product_id = p.product_id
GROUP BY p.product_id;

-- Vue matérialisée : chiffre d'affaires par catégorie et par mois
-- (requête d'agrégation coûteuse -> précalculée ; rafraîchie par refresh_reports())
CREATE MATERIALIZED VIEW mv_sales_by_category_month AS
SELECT
    cat.category_id,
    cat.name AS category,
    date_trunc('month', o.order_date)::date AS month,
    COUNT(DISTINCT o.order_id) AS orders_count,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.quantity * oi.unit_price) AS revenue
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id
JOIN product p ON p.product_id = oi.product_id
JOIN category cat ON cat.category_id = p.category_id
WHERE o.status <> 'cancelled'
GROUP BY cat.category_id, cat.name, date_trunc('month', o.order_date)
WITH DATA;

CREATE UNIQUE INDEX uq_mv_sales_category_month
    ON mv_sales_by_category_month (category_id, month);

CREATE OR REPLACE PROCEDURE refresh_reports()
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    REFRESH MATERIALIZED VIEW mv_sales_by_category_month;
END;
$$;
