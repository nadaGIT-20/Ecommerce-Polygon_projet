// MongoDB : catalogue produits (collection product_catalog) du domaine E-Market.
//   docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin < mongodb/01_collections.js
//
// Le catalogue est DÉRIVÉ de PostgreSQL : mêmes product_id, noms, prix, stocks, tags et avis
// (mêmes formules déterministes que postgres/initdb/08_seed.sql). Ce que MongoDB ajoute et que
// PostgreSQL ne modélise pas : des "specs" qui varient selon la catégorie (document imbriqué)
// et les avis intégrés dans le document produit (une seule lecture pour afficher une fiche).
// PostgreSQL reste la source de vérité transactionnelle (prix, stock, commandes).

db = db.getSiblingDB("emarket");
db.product_catalog.drop();

const CATS = ["Smartphones","Ordinateurs","Audio","Photo","Télévision","Électroménager","Cuisine","Mobilier","Décoration","Vêtements homme","Vêtements femme","Chaussures","Sport","Jouets","Livres","Papeterie","Beauté","Jardin","Auto","Bricolage"];
const NOUNS = ["Smartphone","Laptop","Casque","Appareil photo","Téléviseur","Aspirateur","Robot cuisine","Canapé","Lampe","Chemise","Robe","Baskets","Tapis de sport","Puzzle","Roman","Cahier","Crème","Tondeuse","Batterie","Perceuse"];
const ADJ = ["Pro","Ultra","Classic","Smart","Eco","Max","Lite","Premium"];
const TAGS = ["nouveau","promo","populaire","eco","garantie","livraison-gratuite","bestseller","import","local","premium"];
const COMMENTS = ["Décevant","Moyen","Conforme à la description","Très bon rapport qualité/prix","Excellent produit"];
const N_PRODUCTS = 20000;
const CITIES = ["Alger","Oran","Constantine","Blida","Annaba","Sétif","Batna","Tlemcen"];   // villes des vendeurs (comme 08_seed.sql)
const N_CUSTOMERS = 5000;

const BRANDS = ["Samsung", "Condor", "Apple", "Sony", "Lenovo", "LG"];
const MATERIALS = ["bois", "métal", "plastique", "verre"];
const COLORS = ["noir", "blanc", "bleu", "rouge", "vert", "gris"];
const FABRICS = ["coton", "lin", "polyester"];
const LANGS = ["français", "arabe", "anglais"];
const SIZES = ["S", "M", "L", "XL"];
const DAY = 86400000;
const D2025 = Date.UTC(2025, 0, 1);

// Groupes de catégories -> forme des specs (c'est ici que le modèle document est utile)
function specsFor(i, cat) {
  if (cat <= 6) {        // high-tech et électroménager
    return {
      brand: BRANDS[i % 6],
      warranty_months: 6 * (1 + (i % 6)),
      power_w: 5 + (i % 20) * 10,
      connectivity: i % 2 === 0 ? ["wifi", "bluetooth"] : ["wifi"]
    };
  }
  if (cat <= 9 || cat === 18 || cat === 19 || cat === 20) {   // maison, jardin, auto, bricolage
    return {
      material: MATERIALS[i % 4],
      dimensions_cm: { w: 20 + (i % 80), h: 10 + (i % 60), d: 5 + (i % 40) },
      weight_kg: 1 + (i % 25)
    };
  }
  if (cat <= 13 || cat === 17) {   // mode, sport, beauté
    return {
      sizes: SIZES.slice(0, 2 + (i % 3)),
      color: COLORS[i % 6],
      material: FABRICS[i % 3]
    };
  }
  return {               // jouets, livres, papeterie
    language: LANGS[i % 3],
    pages: 50 + ((i * 3) % 600),
    age_min: (i % 4) * 3
  };
}
function buildProduct(i) {
  const cat = 1 + ((i - 1) % 20);
  const tags = [TAGS[i % 10], TAGS[(i * 3 + 1) % 10]];
  if (i % 100 === 0) tags.push("edition-limitee");

  const reviews = [];
  for (let k = 0; k < (i % 4); k++) {
    const rating = 1 + ((i + 3 * k) % 5);
    reviews.push({
      customer_id: ((i * 31 + k * 17) % N_CUSTOMERS) + 1,
      rating: rating,
      comment: COMMENTS[(i + 3 * k) % 5],
      review_date: new Date(D2025 + ((i * 13 + k * 7) % 600) * DAY)
    });
  }
  const sum = reviews.reduce((s, r) => s + r.rating, 0);

  return {
    _id: i,                                   // = product_id PostgreSQL
    name: NOUNS[cat - 1] + " " + ADJ[i % 8] + " " + i,
    description: "Description du produit " + i,
    price: (500 + (i * 7919) % 99500) / 100,
    stock_quantity: 10 + (i * 13) % 190,
    category: { id: cat, name: CATS[cat - 1] },
    seller: { id: 1 + (i % 50), name: "Boutique " + (1 + (i % 50)), city: CITIES[(1 + (i % 50)) % 8] },
    tags: tags,
    specs: specsFor(i, cat),
    reviews: reviews,
    rating: { count: reviews.length, avg: reviews.length ? Math.round(sum / reviews.length * 100) / 100 : null },
    created_at: new Date(D2025 + (i % 500) * DAY)
  };
}

// Validation de schéma (JSON Schema) : champs communs obligatoires, specs libres
db.createCollection("product_catalog", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "name", "price", "stock_quantity", "category", "seller", "tags", "specs"],
      properties: {
        price: { bsonType: ["double", "int"], minimum: 0 },
        stock_quantity: { bsonType: "int", minimum: 0 },
        category: { bsonType: "object", required: ["id", "name"] },
        tags: { bsonType: "array", items: { bsonType: "string" } },
        specs: { bsonType: "object" },
        reviews: { bsonType: "array" }
      }
    }
  }
});

let batch = [];
for (let i = 1; i <= N_PRODUCTS; i++) {
  batch.push(buildProduct(i));
  if (batch.length === 1000) { db.product_catalog.insertMany(batch); batch = []; }
}
if (batch.length) db.product_catalog.insertMany(batch);

// Index
db.product_catalog.createIndex({ "category.id": 1, price: 1 });
db.product_catalog.createIndex({ tags: 1 });                 // index multikey sur le tableau
db.product_catalog.createIndex({ "specs.brand": 1 });
db.product_catalog.createIndex({ "seller.id": 1 });
db.product_catalog.createIndex({ stock_quantity: 1 });
db.product_catalog.createIndex({ name: "text" });

print("product_catalog : " + db.product_catalog.countDocuments() + " documents");
