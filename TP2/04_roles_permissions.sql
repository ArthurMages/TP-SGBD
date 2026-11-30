-- =============================================================================
-- TP2 - Nova Services : création des rôles et attribution des permissions
-- À exécuter avec nova_admin dans la base nova_services.
-- Aucun mot de passe dans ce script : ils sont définis à part (pgAdmin ou \password).
-- =============================================================================

-- Étape 2 — Groupes (NOLOGIN)
CREATE ROLE nova_lecture NOLOGIN;
CREATE ROLE nova_application NOLOGIN;

-- Étape 2 — Comptes (LOGIN)
CREATE ROLE alice_analyste
    LOGIN
    INHERIT
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    NOREPLICATION
    NOBYPASSRLS;

CREATE ROLE nova_app
    LOGIN
    INHERIT
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    NOREPLICATION
    NOBYPASSRLS;

-- Étape 3 — Affectation des comptes aux groupes
GRANT nova_lecture TO alice_analyste;
GRANT nova_application TO nova_app;

-- Étape 4.1 — Retrait des accès implicites de PUBLIC
REVOKE ALL PRIVILEGES ON DATABASE nova_services FROM PUBLIC;
REVOKE ALL PRIVILEGES ON SCHEMA ventes FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA ventes FROM PUBLIC;

-- Étape 4.2 — Accès à la base et au schéma
GRANT CONNECT ON DATABASE nova_services TO nova_lecture, nova_application;
GRANT USAGE ON SCHEMA ventes TO nova_lecture, nova_application;

-- Étape 5.1 — Consultation
GRANT SELECT
ON TABLE
    ventes.clients,
    ventes.produits,
    ventes.commandes,
    ventes.lignes_commande
TO nova_lecture, nova_application;

-- Étape 5.2 — Insertions applicatives (pas de produits)
GRANT INSERT
ON TABLE
    ventes.clients,
    ventes.commandes,
    ventes.lignes_commande
TO nova_application;

-- Étape 5.3 — Modifications limitées à certaines colonnes
GRANT UPDATE (stock) ON TABLE ventes.produits TO nova_application;
GRANT UPDATE (statut) ON TABLE ventes.commandes TO nova_application;

-- Vérification des appartenances
SELECT
    groupe.rolname AS groupe,
    membre.rolname AS membre
FROM pg_auth_members AS appartenance
JOIN pg_roles AS groupe ON groupe.oid = appartenance.roleid
JOIN pg_roles AS membre ON membre.oid = appartenance.member
WHERE groupe.rolname IN ('nova_lecture', 'nova_application')
ORDER BY groupe.rolname, membre.rolname;
