-- ===== Données de référence (écrites à la main) =====
INSERT INTO category (name, description) VALUES
    ('Smartphones', 'Téléphones mobiles et accessoires'),
    ('Ordinateurs', 'Ordinateurs portables et de bureau'),
    ('Audio', 'Casques, enceintes et audio'),
    ('Photo', 'Appareils photo et caméras'),
    ('Télévision', 'Téléviseurs et écrans'),
    ('Électroménager', 'Gros et petit électroménager'),
    ('Cuisine', 'Ustensiles et robots de cuisine'),
    ('Mobilier', 'Meubles pour la maison'),
    ('Décoration', 'Décoration intérieure'),
    ('Vêtements homme', 'Mode homme'),
    ('Vêtements femme', 'Mode femme'),
    ('Chaussures', 'Chaussures toutes catégories'),
    ('Sport', 'Articles de sport'),
    ('Jouets', 'Jouets et jeux'),
    ('Livres', 'Livres et romans'),
    ('Papeterie', 'Fournitures scolaires et bureau'),
    ('Beauté', 'Beauté et soins'),
    ('Jardin', 'Outils de jardinage'),
    ('Auto', 'Pièces et accessoires auto'),
    ('Bricolage', 'Outillage et bricolage');

-- 50 vendeurs (déterministes ; repris dans mongodb/01_collections.js)
INSERT INTO seller (name, city)
SELECT 'Boutique ' || i,
       (ARRAY['Alger','Oran','Constantine','Blida','Annaba','Sétif','Batna','Tlemcen'])[1 + (i % 8)]
FROM generate_series(1, 50) AS i;

-- ===== Entités générées de façon DÉTERMINISTE =====
-- Les mêmes formules sont reprises dans mongodb/01_collections.js :
-- le catalogue MongoDB est donc dérivé du même domaine (mêmes ids, noms, prix, tags, avis).

-- 5000 clients
INSERT INTO customer (first_name, last_name, email, phone, address, created_at)
SELECT
    (ARRAY['Ahmed','Sara','Yacine','Amina','Karim','Lina','Mohamed','Nour','Rania','Walid','Imene','Samir'])[1 + (i % 12)],
    (ARRAY['Benali','Haddad','Bouzid','Mansouri','Cherif','Saadi','Khelifi','Meziane','Boudiaf','Larbi','Zerrouki','Belkacem'])[1 + ((i * 7) % 12)],
    'client' || i || '@emarket.dz',
    '055' || lpad(i::text, 7, '0'),
    ROW('Rue ' || (1 + i % 150) || ', Cité ' || (1 + i % 30),
        (ARRAY['Alger','Oran','Constantine','Blida','Annaba','Sétif','Batna','Tlemcen'])[1 + (i % 8)],
        lpad((((i % 8) + 1) * 1000)::text, 5, '0'),
        'Algérie')::address_type,
    TIMESTAMP '2024-01-01' + (i % 600) * INTERVAL '1 day'
FROM generate_series(1, 5000) AS i;

-- 20000 produits (20 catégories, tags de type tableau)
INSERT INTO product (name, description, price, stock_quantity, category_id, seller_id, created_at, tags)
SELECT
    (ARRAY['Smartphone','Laptop','Casque','Appareil photo','Téléviseur','Aspirateur','Robot cuisine','Canapé','Lampe','Chemise','Robe','Baskets','Tapis de sport','Puzzle','Roman','Cahier','Crème','Tondeuse','Batterie','Perceuse'])[1 + ((i - 1) % 20)] || ' ' || (ARRAY['Pro','Ultra','Classic','Smart','Eco','Max','Lite','Premium'])[1 + (i % 8)] || ' ' || i,
    'Description du produit ' || i,
    (500 + (i * 7919) % 99500) / 100.0,
    10 + (i * 13) % 190,
    1 + ((i - 1) % 20),
    1 + (i % 50),
    TIMESTAMP '2025-01-01' + (i % 500) * INTERVAL '1 day',
    CASE WHEN i % 100 = 0
         THEN ARRAY[(ARRAY['nouveau','promo','populaire','eco','garantie','livraison-gratuite','bestseller','import','local','premium'])[1 + (i % 10)], (ARRAY['nouveau','promo','populaire','eco','garantie','livraison-gratuite','bestseller','import','local','premium'])[1 + ((i * 3 + 1) % 10)], 'edition-limitee']
         ELSE ARRAY[(ARRAY['nouveau','promo','populaire','eco','garantie','livraison-gratuite','bestseller','import','local','premium'])[1 + (i % 10)], (ARRAY['nouveau','promo','populaire','eco','garantie','livraison-gratuite','bestseller','import','local','premium'])[1 + ((i * 3 + 1) % 10)]]
    END
FROM generate_series(1, 20000) AS i;

-- Avis : 0 à 3 par produit (i % 4), déterministes
INSERT INTO review (customer_id, product_id, rating, comment, review_date)
SELECT
    ((p * 31 + k * 17) % 5000) + 1,
    p,
    1 + ((p + 3 * k) % 5),
    (ARRAY['Décevant','Moyen','Conforme à la description','Très bon rapport qualité/prix','Excellent produit'])[1 + ((p + 3 * k) % 5)],
    DATE '2025-01-01' + ((p * 13 + k * 7) % 600)
FROM generate_series(1, 20000) AS p
CROSS JOIN generate_series(0, 3) AS k
WHERE k < (p % 4);

-- Paniers de démonstration (clients 1 à 20)
INSERT INTO cart (customer_id) SELECT i FROM generate_series(1, 20) AS i;
INSERT INTO cart_items (cart_id, product_id, quantity)
SELECT c, ((c * 37 + j * 101) % 20000) + 1, 1 + (c + j) % 3
FROM generate_series(1, 20) AS c CROSS JOIN generate_series(1, 3) AS j;

-- ===== Quelques commandes de démonstration, passées par les procédures =====
-- (elles exercent donc les triggers : total, audit, stock)
SET app.customer_id = '1';
CALL create_order_multi(1, ARRAY[ROW(1,2)::order_line, ROW(2,1)::order_line], NULL);
SET app.customer_id = '2';
CALL create_order_multi(2, ARRAY[ROW(3,1)::order_line], NULL);
SET app.customer_id = '3';
CALL create_order_multi(3, ARRAY[ROW(4,3)::order_line, ROW(5,1)::order_line, ROW(6,2)::order_line], NULL);
SET app.customer_id = '1';
CALL create_order_multi(1, ARRAY[ROW(7,1)::order_line], NULL);
SET app.customer_id = '4';
CALL create_order_multi(4, ARRAY[ROW(8,2)::order_line], NULL);
SET app.customer_id = '1';
CALL pay_order(1, 'card');
SET app.customer_id = '2';
CALL pay_order(2, 'bank_transfer');
SET app.customer_id = '3';
CALL pay_order(3, 'cash_on_delivery');
SET app.customer_id = '4';
CALL pay_order(5, 'card');
CALL cancel_order(5);          -- commande payée puis annulée : paiement remboursé, stock remis
UPDATE orders SET status = 'shipped'   WHERE order_id = 1;
UPDATE orders SET status = 'delivered' WHERE order_id = 1;

ANALYZE;