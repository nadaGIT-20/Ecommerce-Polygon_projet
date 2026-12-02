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
