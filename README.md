# TP SGBD — Administration et optimisation des données (EPSI B3, 2026–2027)

Base PostgreSQL 17 « Nova Services » sous Docker (PostgreSQL + pgAdmin).

| Dossier | Sujet |
|---|---|
| `TP1/` | Découvrir PostgreSQL : compose.yaml, structure, données et requêtes |
| `TP2/` | Sécuriser les accès : rôles, GRANT/REVOKE, tests avec de vrais comptes |
| `TP3/` | Sauvegarder, restaurer et préparer la reprise (pg_dump / pg_restore) |
| `TP4/` | Optimiser les requêtes (EXPLAIN, index) et organiser le stockage (tablespace) |
| `TP5/` | Superviser PostgreSQL et traiter un incident (pg_stat_activity, blocage, alertes) |
| `TP6/` | Superviser PostgreSQL avec postgres-exporter, Prometheus et Grafana (dashboard, charge pgbench, alerte) |
| `TP7/` | Accorder un accès temporaire à un prestataire (compte nominatif, vue limitée, VALID UNTIL, révocation) |
| `TP8/` | Cloisonner les clients par agence avec la sécurité au niveau des lignes (RLS : USING, WITH CHECK, politiques par commande) |

Chaque dossier contient le compte rendu en PDF (`TPn_rendu.pdf`) avec les résultats et les réponses aux questions. Le dossier TP1 contient aussi le `compose.yaml` et les scripts SQL, le dossier TP6 les fichiers de supervision et les exports JSON des dashboards ; les dossiers TP2 à TP8 contiennent les scripts et commandes utilisés ainsi que les sorties brutes des tests (`.txt`).
Aucun mot de passe, fichier `.env` ni sauvegarde n'est publié.
