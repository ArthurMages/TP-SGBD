-- =============================================================================
-- TP2 - Historique des requêtes exécutées (dans l'ordre), avec le compte utilisé
-- Connexions réelles : psql -h 127.0.0.1 -U <compte> -d nova_services
-- Résultats correspondants : TP2_preuves_tests.txt
-- =============================================================================

-- [nova_admin] Création des rôles et permissions : voir 04_roles_permissions.sql
-- [nova_admin] Mots de passe définis à part (ALTER ROLE ... PASSWORD '***'), non reproduits ici


-- ETAPE 1
-- [nova_admin] Identité
SELECT current_database() AS base, session_user AS compte_connecte, current_user AS role_actif;

-- [nova_admin] Comptage
SELECT 'clients' AS table_nom, COUNT(*) AS nombre FROM ventes.clients UNION ALL SELECT 'produits', COUNT(*) FROM ventes.produits UNION ALL SELECT 'commandes', COUNT(*) FROM ventes.commandes UNION ALL SELECT 'lignes_commande', COUNT(*) FROM ventes.lignes_commande;


-- ETAPE 6
-- [alice_analyste] Identité Alice
SELECT current_database(), session_user, current_user;

-- [nova_app] Identité App
SELECT current_database(), session_user, current_user;


-- ETAPE 7 - ALICE
-- [alice_analyste] 12.1 Lecture
SELECT id, nom, email, ville FROM ventes.clients ORDER BY id;

-- [alice_analyste] 12.2 UPDATE stock
UPDATE ventes.produits SET stock = stock WHERE FALSE;

-- [alice_analyste] 12.3 INSERT client
INSERT INTO ventes.clients (nom, email, ville) SELECT 'Test Alice', 'test-alice@example.com', 'Bordeaux' WHERE FALSE;

-- [alice_analyste] 12.4 DELETE commandes
DELETE FROM ventes.commandes WHERE FALSE;


-- ETAPE 8 - APPLICATION
-- [nova_app] 13.1 INSERT client puis ROLLBACK
BEGIN;
INSERT INTO ventes.clients (nom, email, ville) VALUES ('Client Test TP2', 'client-test-tp2@example.com', 'Bordeaux') RETURNING id, nom, email;
ROLLBACK;
SELECT * FROM ventes.clients WHERE email = 'client-test-tp2@example.com';

-- [nova_app] 13.2 UPDATE stock puis ROLLBACK
SELECT id, nom, stock FROM ventes.produits WHERE nom = 'Clavier';
BEGIN;
UPDATE ventes.produits SET stock = stock + 1 WHERE nom = 'Clavier' RETURNING id, nom, stock;
ROLLBACK;
SELECT id, nom, stock FROM ventes.produits WHERE nom = 'Clavier';

-- [nova_app] 13.3 UPDATE statut
UPDATE ventes.commandes SET statut = statut WHERE FALSE;

-- [nova_app] 13.4 UPDATE prix
UPDATE ventes.produits SET prix = prix WHERE FALSE;

-- [nova_app] 13.5 DELETE commandes
DELETE FROM ventes.commandes WHERE FALSE;


-- ETAPE 9 - STRUCTURE
-- [nova_admin] 14.1 Création table test
CREATE TABLE ventes.tp2_test_suppression (id INTEGER PRIMARY KEY);

-- [nova_app] 14.2 DROP table admin
DROP TABLE ventes.tp2_test_suppression;

-- [nova_app] 14.3 CREATE table
CREATE TABLE ventes.tp2_creation_interdite (id INTEGER);

-- [nova_admin] 14.4 Nettoyage
DROP TABLE ventes.tp2_test_suppression;


-- ETAPE 10 - REVOKE / GRANT
-- [nova_admin] REVOKE UPDATE(stock)
REVOKE UPDATE (stock) ON TABLE ventes.produits FROM nova_application;

-- [nova_app] UPDATE stock après REVOKE
UPDATE ventes.produits SET stock = stock WHERE FALSE;

-- [nova_admin] GRANT UPDATE(stock)
GRANT UPDATE (stock) ON TABLE ventes.produits TO nova_application;

-- [nova_app] UPDATE stock après GRANT
UPDATE ventes.produits SET stock = stock WHERE FALSE;


-- ETAPE 11 - PERMISSIONS EFFECTIVES
-- [nova_admin] Alice
SELECT has_database_privilege('alice_analyste','nova_services','CONNECT') AS alice_connexion, has_schema_privilege('alice_analyste','ventes','USAGE') AS alice_schema, has_table_privilege('alice_analyste','ventes.clients','SELECT') AS alice_lecture, has_table_privilege('alice_analyste','ventes.clients','INSERT') AS alice_insertion;

-- [nova_admin] Application
SELECT has_column_privilege('nova_app','ventes.produits','stock','UPDATE') AS modification_stock, has_column_privilege('nova_app','ventes.produits','prix','UPDATE') AS modification_prix, has_table_privilege('nova_app','ventes.commandes','DELETE') AS suppression_commandes;


-- ETAPE 12 - DESACTIVATION
-- [nova_admin] NOLOGIN
ALTER ROLE alice_analyste NOLOGIN;

-- [alice_analyste] Connexion Alice désactivée
SELECT 1;

-- [nova_admin] Fermeture sessions Alice
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE usename = 'alice_analyste' AND pid <> pg_backend_pid();

-- [nova_admin] LOGIN
ALTER ROLE alice_analyste LOGIN;


-- VERIF PSQL (section 18)
-- [alice_analyste] Vérification psql
SELECT current_database(), session_user, current_user;
SELECT COUNT(*) FROM ventes.clients;
DELETE FROM ventes.commandes WHERE FALSE;


-- BONUS - DEFAULT PRIVILEGES
-- [nova_admin] ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES FOR ROLE nova_admin IN SCHEMA ventes GRANT SELECT ON TABLES TO nova_lecture;

-- [nova_admin] Création tp2_evenements
CREATE TABLE ventes.tp2_evenements (id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY, description TEXT NOT NULL); INSERT INTO ventes.tp2_evenements (description) VALUES ('Vérification des permissions par défaut');

-- [alice_analyste] Lecture tp2_evenements
SELECT * FROM ventes.tp2_evenements;

-- [nova_admin] Nettoyage bonus
DROP TABLE ventes.tp2_evenements; ALTER DEFAULT PRIVILEGES FOR ROLE nova_admin IN SCHEMA ventes REVOKE SELECT ON TABLES FROM nova_lecture;


-- ETAT FINAL
-- [nova_admin] Tables ventes
SELECT table_name FROM information_schema.tables WHERE table_schema='ventes' ORDER BY 1;

-- [nova_admin] Rôles
SELECT rolname, rolcanlogin FROM pg_roles WHERE rolname IN ('nova_lecture','nova_application','alice_analyste','nova_app') ORDER BY 1;

-- [nova_admin] Transactions ouvertes
SELECT count(*) AS transactions_ouvertes FROM pg_stat_activity WHERE state LIKE 'idle in transaction%';

-- [nova_admin] Stock clavier / nb clients
SELECT (SELECT stock FROM ventes.produits WHERE nom='Clavier') AS stock_clavier, (SELECT COUNT(*) FROM ventes.clients) AS nb_clients;

