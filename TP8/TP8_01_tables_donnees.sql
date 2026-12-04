-- TP8 - 1. Schéma, tables et données fictives de l'atelier RLS
-- À exécuter avec nova_admin dans nova_services, psql en autocommit (\set AUTOCOMMIT on).

CREATE SCHEMA atelier_rls AUTHORIZATION nova_admin;
REVOKE ALL ON SCHEMA atelier_rls FROM PUBLIC;

CREATE TABLE atelier_rls.agences (
    id integer PRIMARY KEY,
    nom varchar(100) NOT NULL UNIQUE
);

INSERT INTO atelier_rls.agences (id, nom)
VALUES (1, 'Bordeaux'), (2, 'Lyon'), (3, 'Paris');

CREATE TABLE atelier_rls.clients (
    id bigserial PRIMARY KEY,
    agence_id integer NOT NULL REFERENCES atelier_rls.agences(id),
    nom varchar(100) NOT NULL,
    email varchar(150) NOT NULL
);

INSERT INTO atelier_rls.clients (agence_id, nom, email)
VALUES
    (1, 'Client Bordeaux A', 'bordeaux.a@example.test'),
    (1, 'Client Bordeaux B', 'bordeaux.b@example.test'),
    (2, 'Client Lyon A', 'lyon.a@example.test'),
    (2, 'Client Lyon B', 'lyon.b@example.test'),
    (3, 'Client Paris A', 'paris.a@example.test'),
    (3, 'Client Paris B', 'paris.b@example.test');

-- Association compte PostgreSQL -> agence, administrée par nova_admin uniquement
CREATE TABLE atelier_rls.affectations (
    utilisateur name PRIMARY KEY,
    agence_id integer NOT NULL REFERENCES atelier_rls.agences(id)
);

-- Contrôle : six clients, deux par agence
SELECT c.id, a.nom AS agence, c.nom, c.email
FROM atelier_rls.clients AS c
JOIN atelier_rls.agences AS a ON a.id = c.agence_id
ORDER BY c.id;
