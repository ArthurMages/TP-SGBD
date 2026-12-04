SELECT sum(sqrt(i::double precision))
FROM generate_series(1, 200000) AS g(i);
