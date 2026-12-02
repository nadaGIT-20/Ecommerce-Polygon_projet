// 9 requêtes MongoDB sur product_catalog (dont 5 agrégations). Rejouable : Q9 est idempotent.
//   docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin < mongodb/02_queries.js

db = db.getSiblingDB("emarket");
const show = (title, cursorOrArray) => {
  print("\n=== " + title);
  const docs = cursorOrArray.toArray ? cursorOrArray.toArray() : cursorOrArray;
  docs.forEach(d => print(JSON.stringify(d)));
};

// Q1 — Filtre + tri : smartphones en promotion de moins de 300, du moins cher au plus cher
show("Q1 smartphones en promo < 300",
  db.product_catalog.find(
    { "category.name": "Smartphones", tags: "promo", price: { $lt: 300 } },
    { name: 1, price: 1, tags: 1 }
  ).sort({ price: 1 }).limit(5));

// Q2 — Requête sur un document imbriqué : high-tech de marque Sony avec 24 mois de garantie ou plus
show("Q2 specs imbriquées (marque + garantie)",
  db.product_catalog.find(
    { "specs.brand": "Sony", "specs.warranty_months": { $gte: 24 } },
    { name: 1, "specs.brand": 1, "specs.warranty_months": 1, price: 1 }
  ).limit(5));

// Q3 — Agrégation : prix moyen, stock total et note moyenne par catégorie (top 5 par note)
show("Q3 agrégation par catégorie",
  db.product_catalog.aggregate([
    { $group: {
        _id: "$category.name",
        produits: { $sum: 1 },
        prix_moyen: { $avg: "$price" },
        stock_total: { $sum: "$stock_quantity" },
        note_moyenne: { $avg: "$rating.avg" } } },
    { $sort: { note_moyenne: -1 } },
    { $limit: 5 },
    { $project: { produits: 1, stock_total: 1,
                  prix_moyen: { $round: ["$prix_moyen", 2] },
                  note_moyenne: { $round: ["$note_moyenne", 2] } } }
  ]));

// Q4 — Agrégation avec $unwind : répartition des notes dans les avis intégrés
show("Q4 distribution des notes ($unwind sur reviews)",
  db.product_catalog.aggregate([
    { $unwind: "$reviews" },
    { $group: { _id: "$reviews.rating", nb_avis: { $sum: 1 } } },
    { $sort: { _id: 1 } }
  ]));

// Q5 — Agrégation avec $unwind sur les tags : les 5 tags les plus fréquents
show("Q5 tags les plus fréquents",
  db.product_catalog.aggregate([
    { $unwind: "$tags" },
    { $group: { _id: "$tags", total: { $sum: 1 } } },
    { $sort: { total: -1 } },
    { $limit: 5 }
  ]));

// Q6 — $bucket : histogramme des prix (facette de navigation du catalogue)
show("Q6 tranches de prix ($bucket)",
  db.product_catalog.aggregate([
    { $bucket: { groupBy: "$price", boundaries: [0, 200, 400, 600, 800, 1000],
                 default: "autre", output: { produits: { $sum: 1 } } } }
  ]));

// Q7 — Alerte de stock faible, avec plan d'exécution (utilise l'index stock_quantity)
show("Q7 stock faible (< 15)",
  db.product_catalog.find({ stock_quantity: { $lt: 15 } }, { name: 1, stock_quantity: 1 })
    .sort({ stock_quantity: 1 }).limit(5));
const plan = db.product_catalog.find({ stock_quantity: { $lt: 15 } }).explain("executionStats");
print("Q7 plan : " + plan.queryPlanner.winningPlan.stage + " / " +
      JSON.stringify(plan.queryPlanner.winningPlan.inputStage ? plan.queryPlanner.winningPlan.inputStage.stage : "") +
      " — docs examinés : " + plan.executionStats.totalDocsExamined);

// Q8 — Agrégation par vendeur : top 5 des vendeurs par nombre de produits et prix moyen
show("Q8 top vendeurs (agrégation par seller)",
  db.product_catalog.aggregate([
    { $group: { _id: "$seller.name", ville: { $first: "$seller.city" }, produits: { $sum: 1 },
                prix_moyen: { $avg: "$price" } } },
    { $sort: { produits: -1, _id: 1 } },
    { $limit: 5 },
    { $project: { ville: 1, produits: 1, prix_moyen: { $round: ["$prix_moyen", 2] } } }
  ]));

// Q9 — Mise à jour en masse IDEMPOTENTE : créer une information promotionnelle dérivée.
// IMPORTANT : le prix canonique `price` n'est jamais modifié dans MongoDB ; PostgreSQL reste la source de vérité.
const res = db.product_catalog.updateMany(
  { tags: "edition-limitee" },
  [ { $set: {
      promotion: {
        discount_percent: 10,
        display_price: { $round: [{ $multiply: ["$price", 0.9] }, 2] },
        label: "Edition limitée -10 %"
      }
    } } ]
);
print("\n=== Q9 updateMany promotion dérivée (idempotent, prix source inchangé) : " + res.modifiedCount + " documents modifiés");

