-- TP7 - Accès temporaire du prestataire (demande DEM-TP11-001, Léa Martin)
-- À exécuter avec nova_admin dans nova_services, psql en autocommit (\set AUTOCOMMIT on), sans BEGIN global.
-- Aucun mot de passe dans ce fichier : il est saisi à part avec \password.

------------------------------------------------------------------
-- 1. Vue de diagnostic limitée (étape 6)
------------------------------------------------------------------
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

------------------------------------------------------------------
-- 2. Rôle de permissions (étape 7.1)
------------------------------------------------------------------
CREATE ROLE nova_diagnostic_temp NOLOGIN;
GRANT CONNECT ON DATABASE nova_services TO nova_diagnostic_temp;
GRANT USAGE ON SCHEMA diagnostic_prestataire TO nova_diagnostic_temp;
GRANT SELECT ON diagnostic_prestataire.etat_tables TO nova_diagnostic_temp;

------------------------------------------------------------------
-- 3. Compte nominatif, créé désactivé (étape 7.2)
------------------------------------------------------------------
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

-- Mot de passe (étape 7.3), saisi deux fois de façon interactive :
SET password_encryption = 'scram-sha-256';
-- \password presta_lea_martin

------------------------------------------------------------------
-- 4. Traçabilité puis activation pour dix minutes (étape 8)
------------------------------------------------------------------
ALTER ROLE presta_lea_martin SET log_statement = 'all';

DO $$
BEGIN
    EXECUTE format(
        'ALTER ROLE presta_lea_martin LOGIN VALID UNTIL %L',
        clock_timestamp() + interval '10 minutes'
    );
END
$$;

SELECT rolname, rolcanlogin, rolconnlimit, rolvaliduntil, clock_timestamp() AS heure_serveur
FROM pg_roles WHERE rolname = 'presta_lea_martin';

------------------------------------------------------------------
-- 5. Échéance raccourcie pour le test (étape 12)
------------------------------------------------------------------
DO $$
BEGIN
    EXECUTE format(
        'ALTER ROLE presta_lea_martin VALID UNTIL %L',
        clock_timestamp() + interval '2 minutes'
    );
END
$$;

------------------------------------------------------------------
-- 6. Procédure de révocation (étapes 13 et 14), dans cet ordre
------------------------------------------------------------------
-- 6.1 Bloquer les nouvelles connexions et retirer le mot de passe
ALTER ROLE presta_lea_martin NOLOGIN PASSWORD NULL;

-- 6.2 Fermer les sessions encore ouvertes de ce compte uniquement
SELECT pid, pg_terminate_backend(pid, 5000) AS session_terminee
FROM pg_stat_activity
WHERE usename = 'presta_lea_martin'
  AND pid <> pg_backend_pid();

-- 6.3 Retirer le rôle de permissions
REVOKE nova_diagnostic_temp FROM presta_lea_martin;

-- 6.4 Contrôles de clôture (attendu : f, f, f, 0)
SELECT rolname, rolcanlogin, pg_has_role(rolname, 'nova_diagnostic_temp', 'MEMBER') AS membre_diagnostic
FROM pg_roles WHERE rolname = 'presta_lea_martin';
SELECT has_table_privilege('presta_lea_martin', 'diagnostic_prestataire.etat_tables', 'SELECT') AS lecture_vue_autorisee;
SELECT count(*) AS sessions_restantes FROM pg_stat_activity WHERE usename = 'presta_lea_martin';

------------------------------------------------------------------
-- 7. Option : suppression définitive après vérification (étape 16)
------------------------------------------------------------------
SELECT c.relname FROM pg_class c JOIN pg_roles r ON r.oid = c.relowner WHERE r.rolname = 'presta_lea_martin';
SELECT d.datname, s.classid::regclass AS catalogue, s.deptype
FROM pg_shdepend s JOIN pg_roles r ON r.oid = s.refobjid LEFT JOIN pg_database d ON d.oid = s.dbid
WHERE r.rolname = 'presta_lea_martin';
SELECT roleid::regrole AS role_parent, member::regrole AS membre FROM pg_auth_members
WHERE roleid = 'presta_lea_martin'::regrole OR member = 'presta_lea_martin'::regrole;
DROP ROLE presta_lea_martin;
-- nova_diagnostic_temp et la vue sont conservés pour une future intervention.
