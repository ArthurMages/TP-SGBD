#!/bin/bash
# TP2 - Tests complémentaires de la matrice des permissions (cases non testées dans TP2_preuves_tests.txt).
# À lancer dans la VM depuis ~/nova-services-db. Connexions TCP réelles avec chaque compte.
cd ~/nova-services-db
set -a; . ./.env; set +a

run() { # run <user> <password> <titre> <sql>
  echo; echo "===== [$1] $3 ====="
  docker compose exec -T -e PGPASSWORD="$2" postgres \
    psql -h 127.0.0.1 -U "$1" -d nova_services -e -c "$4" 2>&1
}
admin() { run nova_admin "$POSTGRES_PASSWORD" "$1" "$2"; }
alice() { run alice_analyste "$ALICE_PASSWORD" "$1" "$2"; }

echo "Date : $(date '+%Y-%m-%d %H:%M:%S')"

echo; echo "################ ALICE ################"
alice "Identité" "SELECT current_database(), session_user, current_user;"
alice "Ajouter une commande" "INSERT INTO ventes.commandes (client_id, statut) SELECT 1, 'en_attente' WHERE FALSE;"
alice "Ajouter une ligne de commande" "INSERT INTO ventes.lignes_commande (commande_id, produit_id, quantite, prix_unitaire) SELECT 1, 1, 1, 49.90 WHERE FALSE;"
alice "Modifier le statut d'une commande" "UPDATE ventes.commandes SET statut = statut WHERE FALSE;"
alice "Modifier le prix d'un produit" "UPDATE ventes.produits SET prix = prix WHERE FALSE;"
alice "Créer une table dans ventes" "CREATE TABLE ventes.tp2_creation_interdite (id INTEGER);"
admin "Création de la table de test" "CREATE TABLE ventes.tp2_test_suppression (id INTEGER PRIMARY KEY);"
alice "Supprimer une table de l'administrateur" "DROP TABLE ventes.tp2_test_suppression;"
admin "Nettoyage" "DROP TABLE ventes.tp2_test_suppression;"

echo; echo "################ APPLICATION ################"
echo; echo "===== [nova_app] Ajouter une commande et sa ligne, puis ROLLBACK ====="
docker compose exec -T -e PGPASSWORD="$NOVA_APP_PASSWORD" postgres \
  psql -h 127.0.0.1 -U nova_app -d nova_services -e 2>&1 <<'SQL'
SELECT session_user;
BEGIN;
INSERT INTO ventes.commandes (client_id, statut) VALUES (1, 'en_attente') RETURNING id, client_id, statut;
INSERT INTO ventes.lignes_commande (commande_id, produit_id, quantite, prix_unitaire)
SELECT MAX(id), 1, 1, 49.90 FROM ventes.commandes RETURNING commande_id, produit_id, quantite;
ROLLBACK;
SQL

echo; echo "################ ETAT FINAL ################"
admin "Comptage" "SELECT 'clients' AS table_nom, COUNT(*) AS nombre FROM ventes.clients UNION ALL SELECT 'produits', COUNT(*) FROM ventes.produits UNION ALL SELECT 'commandes', COUNT(*) FROM ventes.commandes UNION ALL SELECT 'lignes_commande', COUNT(*) FROM ventes.lignes_commande;"
admin "Tables du schéma ventes" "SELECT table_name FROM information_schema.tables WHERE table_schema = 'ventes' ORDER BY table_name;"
