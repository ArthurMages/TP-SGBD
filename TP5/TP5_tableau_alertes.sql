-- TP5 - Nova Services : tableau d'alertes
-- À exécuter dans psql avec nova_monitor, puis \watch 5 pour l'actualiser.
\pset pager off

WITH sessions AS (
    SELECT
        pid,
        state,
        query_start,
        state_change,
        pg_blocking_pids(pid) AS bloqueurs
    FROM pg_stat_activity
    WHERE datname = current_database()
      AND backend_type = 'client backend'
      AND pid <> pg_backend_pid()
),
mesures AS (
    SELECT
        'Requetes actives > 10 secondes' AS indicateur,
        COUNT(*) AS nombre
    FROM sessions
    WHERE state = 'active'
      AND clock_timestamp() - query_start > INTERVAL '10 seconds'

    UNION ALL

    SELECT
        'Sessions bloquees',
        COUNT(*)
    FROM sessions
    WHERE cardinality(bloqueurs) > 0

    UNION ALL

    SELECT
        'Transactions inactives > 30 secondes',
        COUNT(*)
    FROM sessions
    WHERE state LIKE 'idle in transaction%'
      AND clock_timestamp() - state_change > INTERVAL '30 seconds'
)
SELECT
    indicateur,
    nombre,
    CASE
        WHEN nombre > 0 THEN 'ALERTE'
        ELSE 'OK'
    END AS etat
FROM mesures
ORDER BY indicateur;
