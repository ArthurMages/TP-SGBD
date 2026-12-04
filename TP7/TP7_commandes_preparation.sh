#!/bin/bash
# TP7 phase 1 - étapes 5 à 8 (terminal ADMIN)
. ~/nova-services-db/scripts/tp7_lib.sh
{
etape "ETAPE 5 - Session administrateur"
admin <<'SQL'
\set AUTOCOMMIT on
SELECT current_database(), current_user, clock_timestamp();
SELECT schemaname, tablename FROM pg_tables WHERE schemaname = 'ventes' ORDER BY tablename;
SELECT rolname, rolsuper FROM pg_roles WHERE rolname = current_user;
SQL
etape "ETAPE 6 - Vue de diagnostic limitée"
admin <<'SQL'
-- vérification préalable : les objets n'existent pas encore
SELECT count(*) AS schema_existe FROM pg_namespace WHERE nspname = 'diagnostic_prestataire';
CREATE SCHEMA diagnostic_prestataire AUTHORIZATION nova_admin;
REVOKE ALL ON SCHEMA diagnostic_prestataire FROM PUBLIC;
CREATE VIEW diagnostic_prestataire.etat_tables AS
SELECT
    schemaname,
    relname AS table_nom,
    n_live_tup AS lignes_estimees,
    n_dead_tup AS lignes_mortes_estimees,
    last_analyze,
    last_autoanalyze,
    last_vacuum,
    last_autovacuum
FROM pg_catalog.pg_stat_user_tables
WHERE schemaname = 'ventes';
REVOKE ALL ON diagnostic_prestataire.etat_tables FROM PUBLIC;
SELECT * FROM diagnostic_prestataire.etat_tables;
SQL
etape "ETAPE 7.1 - Rôle de permissions"
admin <<'SQL'
SELECT count(*) AS roles_existants FROM pg_roles WHERE rolname IN ('nova_diagnostic_temp', 'presta_lea_martin');
CREATE ROLE nova_diagnostic_temp NOLOGIN;
GRANT CONNECT ON DATABASE nova_services TO nova_diagnostic_temp;
GRANT USAGE ON SCHEMA diagnostic_prestataire TO nova_diagnostic_temp;
GRANT SELECT ON diagnostic_prestataire.etat_tables TO nova_diagnostic_temp;
SQL
etape "ETAPE 7.2 - Compte nominatif"
admin <<'SQL'
CREATE ROLE presta_lea_martin
WITH
    NOLOGIN
    INHERIT
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    NOREPLICATION
    NOBYPASSRLS
    CONNECTION LIMIT 2;
GRANT nova_diagnostic_temp TO presta_lea_martin;
\du presta_lea_martin
SQL
etape "ETAPE 7.3 - Mot de passe"
echo "SET password_encryption = 'scram-sha-256';"
echo "\password presta_lea_martin      (saisi deux fois dans un pseudo-terminal, sortie non conservée)"
( sleep 4; printf '%s\n' "$PRESTA_LEA_PASSWORD"; sleep 2; printf '%s\n' "$PRESTA_LEA_PASSWORD"; sleep 3 ) | \
  script -qec "docker compose exec postgres psql -X -U nova_admin -d nova_services -c \"SET password_encryption = 'scram-sha-256'\" -c '\password presta_lea_martin'" /dev/null >/dev/null 2>&1
echo "(code retour : $?)"
admin <<'SQL'
-- contrôle sans afficher le secret : seul le type de hachage est affiché
SELECT rolname, split_part(rolpassword, '$', 1) AS type_hachage FROM pg_authid WHERE rolname = 'presta_lea_martin';
SQL
etape "ETAPE 8.1 - Journalisation ciblée"
admin <<'SQL'
ALTER ROLE presta_lea_martin SET log_statement = 'all';
SELECT r.rolname, s.setconfig FROM pg_db_role_setting s JOIN pg_roles r ON r.oid = s.setrole WHERE r.rolname = 'presta_lea_martin';
SQL
etape "ETAPE 8.2 - Activation pendant dix minutes"
admin <<'SQL'
DO $$
BEGIN
    EXECUTE format(
        'ALTER ROLE presta_lea_martin LOGIN VALID UNTIL %L',
        clock_timestamp() + interval '10 minutes'
    );
END
$$;
SELECT
    rolname,
    rolcanlogin,
    rolconnlimit,
    rolvaliduntil,
    clock_timestamp() AS heure_serveur
FROM pg_roles
WHERE rolname = 'presta_lea_martin';
SQL
} 2>&1 | tee "$P/TP7_preuves_admin.txt"
