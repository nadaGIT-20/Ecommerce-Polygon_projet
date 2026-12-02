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