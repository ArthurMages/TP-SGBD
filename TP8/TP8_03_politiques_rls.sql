-- TP8 - 3. Les quatre politiques RLS
-- À exécuter avec nova_admin après TP8_02_roles_permissions.sql.

-- Affectations : chaque commercial ne lit que sa propre ligne
ALTER TABLE atelier_rls.affectations ENABLE ROW LEVEL SECURITY;

CREATE POLICY affectation_personnelle
ON atelier_rls.affectations
FOR SELECT
TO rls_commercial
USING (utilisateur = current_user);

-- Clients : RLS activée (sans politique applicable, aucune ligne n'est accessible)
ALTER TABLE atelier_rls.clients ENABLE ROW LEVEL SECURITY;

-- Lecture : lignes de l'agence du compte connecté
CREATE POLICY clients_lecture_agence
ON atelier_rls.clients
FOR SELECT
TO rls_commercial
USING (
    EXISTS (
        SELECT 1 FROM atelier_rls.affectations AS a
        WHERE a.utilisateur = current_user
          AND a.agence_id = clients.agence_id
    )
);

-- Insertion : la nouvelle ligne doit appartenir à l'agence du compte
CREATE POLICY clients_insertion_agence
ON atelier_rls.clients
FOR INSERT
TO rls_commercial
WITH CHECK (
    EXISTS (
        SELECT 1 FROM atelier_rls.affectations AS a
        WHERE a.utilisateur = current_user
          AND a.agence_id = clients.agence_id
    )
);

-- Modification : la ligne ciblée (USING) et la ligne modifiée (WITH CHECK) doivent être de l'agence
CREATE POLICY clients_modification_agence
ON atelier_rls.clients
FOR UPDATE
TO rls_commercial
USING (
    EXISTS (
        SELECT 1 FROM atelier_rls.affectations AS a
        WHERE a.utilisateur = current_user
          AND a.agence_id = clients.agence_id
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM atelier_rls.affectations AS a
        WHERE a.utilisateur = current_user
          AND a.agence_id = clients.agence_id
    )
);

-- Contrôle
SELECT schemaname, tablename, policyname, roles, cmd,
       qual AS condition_using, with_check AS condition_with_check
FROM pg_policies
WHERE schemaname = 'atelier_rls'
ORDER BY tablename, policyname;
