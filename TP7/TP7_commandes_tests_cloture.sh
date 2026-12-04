#!/bin/bash
# TP7 phases 2 à 8 : bash tp7_phases.sh <phase>. Chaque phase ajoute sa sortie à tp7/TP7_preuves_*.txt
. ~/nova-services-db/scripts/tp7_lib.sh
case "$1" in
b_mauvais)   # étape 9 : terminal PRESTATAIRE B, mauvais mot de passe avant expiration
  { etape "ETAPE 9 - PRESTATAIRE B : mauvais mot de passe avant expiration"; presta_b mauvais; } | tee -a "$P/TP7_preuves_prestataire_B.txt" ;;
a_tests)     # étape 10 : terminal PRESTATAIRE A, bon mot de passe, tests de permissions
  sessionA_start
  sessionA <<'SQL'
\echo ===== ETAPE 10 - Session A ouverte avec le bon mot de passe =====
SET application_name = 'tp11_prestataire_a';
SELECT session_user, current_user, current_database(), pg_backend_pid(), clock_timestamp();
\echo ----- Test autorisé : vue de diagnostic -----
SELECT * FROM diagnostic_prestataire.etat_tables;
\echo ----- Test interdit : données clients -----
SELECT * FROM ventes.clients LIMIT 1;
\echo ----- Test interdit : modification -----
UPDATE ventes.produits SET stock = stock WHERE false;
\echo ----- Test interdit : création d objet -----
CREATE TABLE diagnostic_prestataire.test_intervention (id integer);
SQL
  cat "$P/TP7_session_A.txt" ;;
observer)    # étape 11 : terminal ADMIN + journaux
  { etape "ETAPE 11 - Observation de la session"
  admin <<'SQL'
SELECT pid, usename, application_name, client_addr, backend_start, state
FROM pg_stat_activity WHERE usename = 'presta_lea_martin';
SQL
  } | tee -a "$P/TP7_preuves_admin.txt"
  { echo "\$ docker compose logs --since=10m postgres   ($(date -u '+%F %T') UTC)"; docker compose logs --no-log-prefix --since=10m postgres 2>&1; } > "$P/TP7_journaux_postgres.txt"
  grep -n -E 'presta_lea_martin|tp11|statement:' "$P/TP7_journaux_postgres.txt" ;;
expiration)  # étape 12 : échéance à deux minutes
  { etape "ETAPE 12 - Échéance ramenée à deux minutes"
  admin <<'SQL'
DO $$
BEGIN
    EXECUTE format(
        'ALTER ROLE presta_lea_martin VALID UNTIL %L',
        clock_timestamp() + interval '2 minutes'
    );
END
$$;
SELECT clock_timestamp() AS maintenant, rolvaliduntil AS expiration, rolvaliduntil - clock_timestamp() AS temps_restant
FROM pg_roles WHERE rolname = 'presta_lea_martin';
SQL
  } | tee -a "$P/TP7_preuves_admin.txt" ;;
expire_ok)   # étape 12 suite : contrôle de l'échéance, puis tests B et A
  { etape "ETAPE 12 - Contrôle de l'échéance"
  admin <<'SQL'
SELECT clock_timestamp() AS maintenant, rolvaliduntil, clock_timestamp() > rolvaliduntil AS mot_de_passe_expire
FROM pg_roles WHERE rolname = 'presta_lea_martin';
SQL
  } | tee -a "$P/TP7_preuves_admin.txt"
  { etape "ETAPE 12.1 - PRESTATAIRE B : bon mot de passe après expiration"; presta_b bon; } | tee -a "$P/TP7_preuves_prestataire_B.txt"
  sessionA <<'SQL'
\echo ===== ETAPE 12.2 - Session A après expiration du mot de passe =====
SELECT clock_timestamp();
SELECT * FROM diagnostic_prestataire.etat_tables;
SQL
  tail -n 25 "$P/TP7_session_A.txt" ;;
nologin)     # étape 13.1
  { etape "ETAPE 13.1 - Désactivation des nouvelles connexions"
  admin <<'SQL'
ALTER ROLE presta_lea_martin NOLOGIN PASSWORD NULL;
SELECT rolname, rolcanlogin FROM pg_roles WHERE rolname = 'presta_lea_martin';
SELECT rolname, rolpassword IS NULL AS mot_de_passe_retire FROM pg_authid WHERE rolname = 'presta_lea_martin';
SQL
  } | tee -a "$P/TP7_preuves_admin.txt"
  sessionA <<'SQL'
\echo ===== ETAPE 13.1 - Session A après NOLOGIN =====
SELECT clock_timestamp();
SELECT * FROM diagnostic_prestataire.etat_tables;
SQL
  tail -n 20 "$P/TP7_session_A.txt" ;;
terminer)    # étape 13.2
  { etape "ETAPE 13.2 - Fermeture explicite des sessions"
  admin <<'SQL'
SELECT pid, datname, usename, application_name, state
FROM pg_stat_activity WHERE usename = 'presta_lea_martin';
SELECT pid, pg_terminate_backend(pid, 5000) AS session_terminee
FROM pg_stat_activity
WHERE usename = 'presta_lea_martin'
  AND pid <> pg_backend_pid();
SQL
  } | tee -a "$P/TP7_preuves_admin.txt"
  sessionA <<'SQL'
\echo ===== ETAPE 13.2 - Session A après pg_terminate_backend =====
SELECT clock_timestamp();
SQL
  sleep 2; tail -n 15 "$P/TP7_session_A.txt"
  pkill -f "tail -n +1 -f $P/A_cmds.sql" ;;
cloture)     # étape 14
  { etape "ETAPE 14 - Retrait des permissions et contrôle de clôture"
  admin <<'SQL'
REVOKE nova_diagnostic_temp FROM presta_lea_martin;
SELECT rolname, rolcanlogin, pg_has_role(rolname, 'nova_diagnostic_temp', 'MEMBER') AS membre_diagnostic
FROM pg_roles WHERE rolname = 'presta_lea_martin';
SELECT has_table_privilege('presta_lea_martin', 'diagnostic_prestataire.etat_tables', 'SELECT') AS lecture_vue_autorisee;
SELECT count(*) AS sessions_restantes FROM pg_stat_activity WHERE usename = 'presta_lea_martin';
SELECT clock_timestamp() AS heure_cloture;
SQL
  } | tee -a "$P/TP7_preuves_admin.txt"
  { etape "ETAPE 14 - PRESTATAIRE B : nouvelle tentative après clôture"; presta_b bon; } | tee -a "$P/TP7_preuves_prestataire_B.txt"
  { echo "\$ docker compose logs --since=30m postgres   ($(date -u '+%F %T') UTC)"; docker compose logs --no-log-prefix --since=30m postgres 2>&1; } > "$P/TP7_journaux_postgres.txt" ;;
suppression) # étape 16 (option)
  { etape "ETAPE 16 - Vérifications avant suppression"
  admin <<'SQL'
-- objets possédés par le compte dans la base
SELECT c.relname FROM pg_class c JOIN pg_roles r ON r.oid = c.relowner WHERE r.rolname = 'presta_lea_martin';
-- dépendances partagées dans toutes les bases du cluster (droits directs, propriétés, réglages)
SELECT d.datname, s.classid::regclass AS catalogue, s.deptype
FROM pg_shdepend s JOIN pg_roles r ON r.oid = s.refobjid LEFT JOIN pg_database d ON d.oid = s.dbid
WHERE r.rolname = 'presta_lea_martin';
-- appartenances dans les deux sens
SELECT roleid::regrole AS role_parent, member::regrole AS membre FROM pg_auth_members
WHERE roleid = 'presta_lea_martin'::regrole OR member = 'presta_lea_martin'::regrole;
-- réglage par rôle encore présent
SELECT s.setconfig FROM pg_db_role_setting s JOIN pg_roles r ON r.oid = s.setrole WHERE r.rolname = 'presta_lea_martin';
DROP ROLE presta_lea_martin;
SELECT count(*) AS compte_restant FROM pg_roles WHERE rolname = 'presta_lea_martin';
SELECT rolname, rolcanlogin FROM pg_roles WHERE rolname = 'nova_diagnostic_temp';
SQL
  } | tee -a "$P/TP7_preuves_admin.txt" ;;
esac
