-- =============================================================================
-- TP1 - Nova Services : Requêtes réalisées pendant le TP
-- Base cible : nova_services
-- Exécuter les blocs individuellement dans le Query Tool de pgAdmin.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Étape 4 — Vérification de la base active et de l'utilisateur
-- -----------------------------------------------------------------------------
SELECT
    current_database() AS base_actuelle,
    current_user AS utilisateur,
    version() AS version_postgresql;

-- -----------------------------------------------------------------------------
-- Étape 6 — Vérifier les quantités importées
-- -----------------------------------------------------------------------------
SELECT 'clients' AS table_nom, COUNT(*) AS nombre
FROM ventes.clients

UNION ALL

SELECT 'produits', COUNT(*)
FROM ventes.produits

UNION ALL

SELECT 'commandes', COUNT(*)
FROM ventes.commandes

UNION ALL

SELECT 'lignes_commande', COUNT(*)
FROM ventes.lignes_commande;

-- -----------------------------------------------------------------------------
-- Étape 7 — Consulter les données
-- -----------------------------------------------------------------------------

-- 10.1. Afficher les clients
SELECT id, nom, email, ville
FROM ventes.clients
ORDER BY id;

-- 10.2. Afficher les clients de Bordeaux
SELECT nom, email
FROM ventes.clients
WHERE ville = 'Bordeaux'
ORDER BY nom;

-- 10.3. Afficher les produits du plus cher au moins cher
SELECT nom, prix, stock
FROM ventes.produits
ORDER BY prix DESC;

-- 10.4. Afficher les commandes avec le nom du client
SELECT
    co.id AS numero_commande,
    cl.nom AS client,
    co.date_commande,
    co.statut
FROM ventes.commandes AS co
JOIN ventes.clients AS cl
    ON cl.id = co.client_id
ORDER BY co.id;

-- 10.5. Calculer le montant de chaque commande
SELECT
    co.id AS numero_commande,
    cl.nom AS client,
    SUM(lc.quantite * lc.prix_unitaire) AS montant
FROM ventes.commandes AS co
JOIN ventes.clients AS cl
    ON cl.id = co.client_id
JOIN ventes.lignes_commande AS lc
    ON lc.commande_id = co.id
GROUP BY co.id, cl.nom
ORDER BY co.id;

-- Mini-exercice (10) — Produits dont le stock est inférieur à 35
SELECT id, nom, prix, stock
FROM ventes.produits
WHERE stock < 35
ORDER BY stock ASC, id ASC;

-- -----------------------------------------------------------------------------
-- Étape 8 — Ajouter un client et une commande
-- -----------------------------------------------------------------------------

-- 11.1. Ajouter un client
INSERT INTO ventes.clients (nom, email, ville)
VALUES ('Farid Moreau', 'farid@example.com', 'Toulouse')
RETURNING id, nom, email;

-- 11.2. Créer sa commande
INSERT INTO ventes.commandes (client_id, statut)
SELECT id, 'en_attente'
FROM ventes.clients
WHERE email = 'farid@example.com'
RETURNING id, client_id, statut;

-- 11.3. Vérifier
SELECT
    co.id,
    cl.nom,
    co.statut
FROM ventes.commandes AS co
JOIN ventes.clients AS cl
    ON cl.id = co.client_id
WHERE cl.email = 'farid@example.com';

-- Mini-exercice (11) — Ajouter deux claviers à cette commande
-- 1) Retrouver l'identifiant de la commande de Farid Moreau
SELECT co.id AS commande_id
FROM ventes.commandes AS co
JOIN ventes.clients AS cl
    ON cl.id = co.client_id
WHERE cl.email = 'farid@example.com';

-- 2) Retrouver l'identifiant du clavier
SELECT id AS produit_id, nom, prix
FROM ventes.produits
WHERE nom = 'Clavier';

-- 3) Insérer la ligne (quantité = 2, prix_unitaire = 49.90)
INSERT INTO ventes.lignes_commande (commande_id, produit_id, quantite, prix_unitaire)
SELECT co.id, pr.id, 2, 49.90
FROM ventes.commandes AS co
JOIN ventes.clients AS cl
    ON cl.id = co.client_id
CROSS JOIN ventes.produits AS pr
WHERE cl.email = 'farid@example.com'
  AND pr.nom = 'Clavier'
RETURNING commande_id, produit_id, quantite, prix_unitaire;

-- 4) Relancer la requête de calcul des montants (attendu : 99.80 pour Farid Moreau)
SELECT
    co.id AS numero_commande,
    cl.nom AS client,
    SUM(lc.quantite * lc.prix_unitaire) AS montant
FROM ventes.commandes AS co
JOIN ventes.clients AS cl
    ON cl.id = co.client_id
JOIN ventes.lignes_commande AS lc
    ON lc.commande_id = co.id
GROUP BY co.id, cl.nom
ORDER BY co.id;

-- -----------------------------------------------------------------------------
-- Étape 9 — Tester l'intégrité des données (erreurs attendues)
-- Décommenter et exécuter séparément avec Auto-commit activé.
-- -----------------------------------------------------------------------------

-- 12.1. Essayer d'insérer un prix négatif (rejet par produits_prix_positif)
-- INSERT INTO ventes.produits (nom, prix, stock)
-- VALUES ('Produit incorrect', -10.00, 5);

-- 12.2. Essayer de réutiliser un email (rejet par clients_email_unique)
-- INSERT INTO ventes.clients (nom, email, ville)
-- VALUES ('Autre Alice', 'alice@example.com', 'Lille');

-- 12.3. Essayer de créer une commande pour un client inexistant (rejet par commandes_client_fk)
-- INSERT INTO ventes.commandes (client_id, statut)
-- VALUES (999999, 'en_attente');

-- 12.4. Essayer de supprimer un client ayant des commandes (rejet par commandes_client_fk)
-- DELETE FROM ventes.clients
-- WHERE email = 'alice@example.com';

-- -----------------------------------------------------------------------------
-- Étape 10 — Annuler une modification (transaction)
-- -----------------------------------------------------------------------------

-- 13.1. Consulter le stock initial (attendu : 40)
SELECT nom, stock
FROM ventes.produits
WHERE nom = 'Clavier';

-- 13.2. Commencer une transaction et modifier le stock (attendu dans la transaction : 38)
BEGIN;

UPDATE ventes.produits
SET stock = stock - 2
WHERE nom = 'Clavier';

SELECT nom, stock
FROM ventes.produits
WHERE nom = 'Clavier';

-- 13.3. Annuler la modification
ROLLBACK;

-- 13.4. Vérifier le retour à la valeur initiale (attendu : 40)
SELECT nom, stock
FROM ventes.produits
WHERE nom = 'Clavier';

-- -----------------------------------------------------------------------------
-- Étape 11 — Réaliser les premiers contrôles d'administration
-- -----------------------------------------------------------------------------

-- 14.1. Lister les tables du schéma
SELECT table_schema, table_name
FROM information_schema.tables
WHERE table_schema = 'ventes'
  AND table_type = 'BASE TABLE'
ORDER BY table_name;

-- 14.2. Consulter la taille de la base
SELECT
    current_database() AS base,
    pg_size_pretty(
        pg_database_size(current_database())
    ) AS taille;

-- 14.3. Consulter la taille totale de chaque table
SELECT
    relname AS table_nom,
    pg_size_pretty(
        pg_total_relation_size(relid)
    ) AS taille_totale
FROM pg_stat_user_tables
WHERE schemaname = 'ventes'
ORDER BY pg_total_relation_size(relid) DESC;

-- -----------------------------------------------------------------------------
-- Étape 12 — Vérifier la persistance des données
-- -----------------------------------------------------------------------------

-- 15.1 & 15.4. Relever le nombre de clients (attendu : 6)
SELECT COUNT(*) AS nombre_clients
FROM ventes.clients;
