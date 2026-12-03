#!/bin/bash
# TP3 bonus - Sauvegarde "à la pgAdmin" : pg_dump exécuté DANS le conteneur pgAdmin,
# fichier écrit dans l'espace de stockage de pgAdmin (comme le menu Backup… en format Custom).
cd ~/nova-services-db
set -a; . ./.env; set +a
export TZ=Europe/Paris
PGA=nova-services-db-pgadmin-1
STOCKAGE="/var/lib/pgadmin/storage/${PGADMIN_DEFAULT_EMAIL/@/_}"
FICHIER="$STOCKAGE/nova_services_pgadmin_$(date +%Y%m%d_%H%M%S).backup"

echo "################ BONUS TP3 - Backup pgAdmin ($(date '+%F %T')) ################"
echo "Espace de stockage pgAdmin : $STOCKAGE"
docker exec "$PGA" mkdir -p "$STOCKAGE"

echo; echo "\$ /usr/local/pgsql-17/pg_dump --file $FICHIER --host postgres --port 5432 --username nova_admin --format=c --verbose nova_services"
docker exec -e PGPASSWORD="$POSTGRES_PASSWORD" "$PGA" /usr/local/pgsql-17/pg_dump \
  --file "$FICHIER" --host postgres --port 5432 --username nova_admin \
  --no-password --format=c --verbose nova_services 2>&1 | tail -15
echo "Code de retour : ${PIPESTATUS[0]}"

echo; echo "===== Le fichier est DANS le conteneur pgAdmin ====="
docker exec "$PGA" ls -l "$STOCKAGE"
echo; echo "===== Archive lisible par pg_restore (extrait) ====="
docker exec "$PGA" /usr/local/pgsql-17/pg_restore --list "$FICHIER" | grep -E "dbname|Format|SCHEMA|TABLE DATA|ACL" | head -15

echo; echo "===== Il n'est PAS dans le dossier backups/ du projet ====="
ls -l backups/

echo; echo "===== Il est physiquement dans le volume Docker pgadmin_data ====="
docker volume inspect nova-services-db_pgadmin_data --format 'Volume pgadmin_data -> {{.Mountpoint}}'
sudo ls -l "$(docker volume inspect nova-services-db_pgadmin_data --format '{{.Mountpoint}}')/storage/${PGADMIN_DEFAULT_EMAIL/@/_}"

echo; echo "===== Copie vers le dossier protégé backups/ + empreinte ====="
umask 077
docker cp "$PGA:$FICHIER" backups/
B="backups/$(basename "$FICHIER")"
sha256sum "$B" > "$B.sha256"; sha256sum -c "$B.sha256"
ls -l backups/

# Correction des droits de la copie (faite après coup, preuve ajoutée le 2026-12-03)
chmod 600 backups/nova_services_pgadmin_20261130_145027.backup
ls -l backups/nova_services_pgadmin_20261130_145027.backup
