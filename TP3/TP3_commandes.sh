#!/bin/bash
# TP3 - Sauvegarde, restauration et reprise. À lancer dans la VM depuis ~/nova-services-db.
cd ~/nova-services-db
set -a; . ./.env; set +a
export TZ=Europe/Paris

heure() { date '+%Y-%m-%d %H:%M:%S'; }
titre() { echo; echo "################ $1 ################"; }
sql() { # sql <base> <titre> <requete>  (nova_admin, connexion locale du conteneur)
  echo; echo "===== [nova_admin @ $1] $2 ====="
  docker compose exec -T postgres psql -U nova_admin -d "$1" -e -c "$3" 2>&1
}

REF_COUNTS="SELECT 'clients' AS table_nom, COUNT(*) AS nombre FROM ventes.clients UNION ALL SELECT 'produits', COUNT(*) FROM ventes.produits UNION ALL SELECT 'commandes', COUNT(*) FROM ventes.commandes UNION ALL SELECT 'lignes_commande', COUNT(*) FROM ventes.lignes_commande;"
REF_TOTAL="SELECT COALESCE(SUM(quantite * prix_unitaire), 0) AS montant_total FROM ventes.lignes_commande;"
REF_PAR_CMD="SELECT co.id AS commande, cl.nom AS client, COALESCE(SUM(lc.quantite * lc.prix_unitaire), 0) AS montant FROM ventes.commandes AS co JOIN ventes.clients AS cl ON cl.id = co.client_id LEFT JOIN ventes.lignes_commande AS lc ON lc.commande_id = co.id GROUP BY co.id, cl.nom ORDER BY co.id;"
controles() { sql "$1" "Nombre de lignes" "$REF_COUNTS"; sql "$1" "Montant total" "$REF_TOTAL"; sql "$1" "Montant par commande" "$REF_PAR_CMD"; }

titre "ETAPE 2 - Environnement ($(heure))"
docker compose ps --format '{{.Service}} : {{.Status}}'
sql nova_services "Identité" "SELECT current_database() AS base, session_user AS compte, current_user AS role_actif;"
sql nova_services "Rôles du TP2" "SELECT rolname, rolcanlogin FROM pg_roles WHERE rolname IN ('nova_admin','alice_analyste','nova_app','nova_lecture','nova_application') ORDER BY rolname;"

titre "ETAPE 3 - Etat de référence (nova_services)"
controles nova_services

titre "ETAPE 4 - Sauvegarde"
umask 077
mkdir -p backups
chmod 700 backups
echo "\$ grep backups .gitignore"; grep -x 'backups/' .gitignore
TP3_DATE=$(date +%Y%m%d_%H%M%S)
TP3_BACKUP="backups/nova_services_${TP3_DATE}.dump"
printf 'Nom de la sauvegarde : %s\n' "$TP3_BACKUP"
echo "Début sauvegarde : $(heure)"
if docker compose exec -T postgres pg_dump -U nova_admin -d nova_services --format=custom > "${TP3_BACKUP}.partial"
then
  mv "${TP3_BACKUP}.partial" "$TP3_BACKUP"
  printf 'Sauvegarde créée : %s\n' "$TP3_BACKUP"
else
  printf 'ÉCHEC : ne pas utiliser le fichier .partial.\n'; exit 1
fi

titre "ETAPE 5 - Vérification du fichier"
echo "\$ ls -lh $TP3_BACKUP"; ls -lh "$TP3_BACKUP"
echo; echo "\$ pg_restore --list < $TP3_BACKUP"
docker compose exec -T postgres pg_restore --list < "$TP3_BACKUP"
echo; echo "\$ sha256sum"
sha256sum "$TP3_BACKUP" > "${TP3_BACKUP}.sha256"
cat "${TP3_BACKUP}.sha256"
sha256sum -c "${TP3_BACKUP}.sha256"

titre "ETAPE 6 - Export des rôles (sans mots de passe)"
TP3_GLOBALS="backups/globals_${TP3_DATE}.sql"
if docker compose exec -T postgres pg_dumpall -U nova_admin --globals-only --no-role-passwords > "${TP3_GLOBALS}.partial"
then
  mv "${TP3_GLOBALS}.partial" "$TP3_GLOBALS"
  printf 'Objets globaux exportés : %s\n' "$TP3_GLOBALS"
else
  printf 'ÉCHEC de l’export des objets globaux.\n'
fi
echo "--- Contenu ---"; cat "$TP3_GLOBALS"
echo "--- Recherche de mots de passe dans l'export ---"; grep -ci password "$TP3_GLOBALS" || true

titre "ETAPE 7 - Copie pour l'incident"
sql postgres "Création nova_services_incident" "CREATE DATABASE nova_services_incident WITH OWNER = nova_admin TEMPLATE = template0;"
sql postgres "Accès" "REVOKE ALL PRIVILEGES ON DATABASE nova_services_incident FROM PUBLIC;"
sql postgres "Accès" "GRANT CONNECT ON DATABASE nova_services_incident TO nova_lecture, nova_application;"
echo; echo "\$ pg_restore --dbname=nova_services_incident --single-transaction --exit-on-error"
docker compose exec -T postgres pg_restore -U nova_admin --dbname=nova_services_incident --single-transaction --exit-on-error < "$TP3_BACKUP"
echo "Code de retour : $?"
sql nova_services_incident "Base active" "SELECT current_database();"
controles nova_services_incident

titre "ETAPE 8 - Donnée ajoutée après la sauvegarde"
sql nova_services_incident "Ajout client" "INSERT INTO ventes.clients (nom, email, ville) VALUES ('Client après sauvegarde', 'apres-sauvegarde-tp3@example.com', 'Bordeaux');"
sql nova_services_incident "Vérification" "SELECT id, nom, email FROM ventes.clients WHERE email = 'apres-sauvegarde-tp3@example.com';"

titre "ETAPE 9 - Suppression accidentelle"
sql nova_services_incident "Base et compte" "SELECT current_database(), current_user;"
TP3_INCIDENT=$(heure)
echo "Heure de l'incident : $TP3_INCIDENT"
echo; echo "===== [nova_admin @ nova_services_incident] DELETE protégé ====="
docker compose exec -T postgres psql -U nova_admin -d nova_services_incident -e 2>&1 <<'SQL'
DO $tp3$
BEGIN
    IF current_database() <> 'nova_services_incident' THEN
        RAISE EXCEPTION 'Mauvaise base : utiliser nova_services_incident.';
    END IF;
    DELETE FROM ventes.lignes_commande;
END;
$tp3$;
SQL
sql nova_services_incident "Lignes restantes" "SELECT COUNT(*) AS lignes_restantes FROM ventes.lignes_commande;"
sql nova_services_incident "Commandes restantes" "SELECT COUNT(*) AS commandes_restantes FROM ventes.commandes;"

titre "ETAPE 10 - Restauration dans une nouvelle base"
sql postgres "Création nova_services_restauree" "CREATE DATABASE nova_services_restauree WITH OWNER = nova_admin TEMPLATE = template0;"
sql postgres "Accès" "REVOKE ALL PRIVILEGES ON DATABASE nova_services_restauree FROM PUBLIC;"
sql postgres "Accès" "GRANT CONNECT ON DATABASE nova_services_restauree TO nova_lecture, nova_application;"
echo; echo "\$ pg_restore --dbname=nova_services_restauree --clean --if-exists --single-transaction --exit-on-error"
echo "Début restauration : $(heure)"
TP3_RESTORE_DEBUT=$(date +%s.%N)
if docker compose exec -T postgres pg_restore -U nova_admin --dbname=nova_services_restauree --clean --if-exists --single-transaction --exit-on-error < "$TP3_BACKUP"
then
  TP3_RESTORE_FIN=$(date +%s.%N)
  printf 'Restauration terminée en %s secondes.\n' "$(echo "$TP3_RESTORE_FIN - $TP3_RESTORE_DEBUT" | bc | xargs printf '%.2f')"
else
  printf 'ÉCHEC : restauration annulée. Examiner les erreurs avant de poursuivre.\n'
fi

titre "ETAPE 11 - Vérification des données restaurées"
sql nova_services_restauree "Base et compte" "SELECT current_database(), current_user;"
controles nova_services_restauree
sql nova_services_restauree "Lignes sans commande" "SELECT COUNT(*) AS lignes_sans_commande FROM ventes.lignes_commande AS lc LEFT JOIN ventes.commandes AS co ON co.id = lc.commande_id WHERE co.id IS NULL;"
sql nova_services_restauree "Lignes sans produit" "SELECT COUNT(*) AS lignes_sans_produit FROM ventes.lignes_commande AS lc LEFT JOIN ventes.produits AS p ON p.id = lc.produit_id WHERE p.id IS NULL;"
sql nova_services_restauree "Client ajouté après sauvegarde" "SELECT * FROM ventes.clients WHERE email = 'apres-sauvegarde-tp3@example.com';"
sql nova_services_incident "(comparaison) même client dans la copie incident" "SELECT id, nom FROM ventes.clients WHERE email = 'apres-sauvegarde-tp3@example.com';"
sql nova_services_restauree "Statistiques" "ANALYZE;"

titre "ETAPE 12 - Permissions du TP2 dans la base restaurée"
sql nova_services_restauree "Droits effectifs" "SELECT has_table_privilege('alice_analyste','ventes.clients','SELECT') AS alice_lecture, has_table_privilege('alice_analyste','ventes.clients','INSERT') AS alice_insertion, has_column_privilege('nova_app','ventes.produits','stock','UPDATE') AS application_stock, has_column_privilege('nova_app','ventes.produits','prix','UPDATE') AS application_prix;"
echo; echo "===== [alice_analyste @ nova_services_restauree] vraie connexion TCP ====="
docker compose exec -T -e PGPASSWORD="$ALICE_PASSWORD" postgres psql -h 127.0.0.1 -U alice_analyste -d nova_services_restauree -e 2>&1 <<'SQL'
SELECT current_database(), current_user;
SELECT COUNT(*) FROM ventes.clients;
UPDATE ventes.produits SET stock = stock + 1 WHERE nom = 'Clavier';
SQL

titre "FIN DES VERIFICATIONS ($(heure))"
sql nova_services "Base de référence intacte" "$REF_COUNTS"
echo "Sauvegarde utilisée : $TP3_BACKUP"
echo "Heure de l'incident : $TP3_INCIDENT"
echo "Fin des vérifications : $(heure)"
ls -l backups/
