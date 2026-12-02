-- Types composites (doivent exister avant les tables qui les utilisent)

-- Adresse d'un client (colonne composite de la table customer)
CREATE TYPE address_type AS (
    street VARCHAR(100),
    city VARCHAR(50),
    postal_code VARCHAR(20),
    country VARCHAR(50)
);

-- Ligne de commande (utilisée en tableau par la procédure create_order_multi)
CREATE TYPE order_line AS (
    product_id INTEGER,
    quantity INTEGER
);
