-- =============================================================================
-- TP5 - Nova Services : compte de supervision
-- À exécuter avec nova_admin dans la base nova_services.
-- Aucun mot de passe dans ce script : il est défini à part (pgAdmin ou \password).
-- =============================================================================

CREATE ROLE nova_monitor
    LOGIN
    INHERIT
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    NOREPLICATION
    NOBYPASSRLS;

-- Accès à la base
GRANT CONNECT
ON DATABASE nova_services
TO nova_monitor;

-- Rôle prédéfini : lecture des vues et statistiques de fonctionnement,
-- sans droit de lecture sur les tables métier.
GRANT pg_monitor
TO nova_monitor;
