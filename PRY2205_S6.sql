-- CASO 1: REPORTERIA DE CLIENTES
SELECT
    INITCAP(TRIM(c.pnombre) || ' ' ||
            TRIM(c.appaterno) || ' ' ||
            NVL(TRIM(c.apmaterno), '')) AS "Nombre Cliente",
    TO_CHAR(c.numrun, 'FM99G999G999',
            'NLS_NUMERIC_CHARACTERS='',.''')
        || '-' || UPPER(c.dvrun) AS "RUT Cliente",
    TO_CHAR(c.fecha_inscripcion, 'MON-YYYY',
            'NLS_DATE_LANGUAGE=SPANISH') AS "Fecha Inscripción",
    CASE
        WHEN c.cod_region IN (1, 2, 3, 4, 15)
            THEN 'Zona Norte'
        WHEN c.cod_region IN (5, 6, 7, 8, 13, 16)
            THEN 'Zona Centro'
        WHEN c.cod_region IN (9, 10, 11, 12, 14)
            THEN 'Zona Sur'
        ELSE 'Sin Clasificar'
    END AS "Zona cliente",
    tip.nombre_tipo_cliente AS "Tipo cliente",
    COUNT(tr.nro_transaccion) AS "Transacciones",
    tc.nro_tarjeta AS "Número tarjeta",
    TO_CHAR(tc.cupo_compra, 'FM$999G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.''') AS "Cupo compra",
    TO_CHAR(tc.cupo_disp_compra, 'FM$999G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.''') AS "Cupo disponible",
    NVL(ROUND(tc.cupo_disp_compra /
        NULLIF(tc.cupo_compra, 0) * 100), 0)
        AS "Disponibilidad %"
FROM cliente c
JOIN tarjeta_cliente tc
    ON c.numrun = tc.numrun
JOIN tipo_cliente tip
    ON c.cod_tipo_cliente = tip.cod_tipo_cliente
JOIN transaccion_tarjeta_cliente tr
    ON tc.nro_tarjeta = tr.nro_tarjeta
WHERE EXTRACT(YEAR FROM tr.fecha_transaccion) =
      EXTRACT(YEAR FROM SYSDATE) - 1
AND tc.nro_tarjeta IN (
    SELECT t.nro_tarjeta
    FROM transaccion_tarjeta_cliente t
    WHERE EXTRACT(YEAR FROM t.fecha_transaccion) =
          EXTRACT(YEAR FROM SYSDATE) - 1
    GROUP BY t.nro_tarjeta
    HAVING COUNT(t.nro_transaccion) >= &min_transacciones
    INTERSECT
    SELECT t.nro_tarjeta
    FROM transaccion_tarjeta_cliente t
    WHERE EXTRACT(YEAR FROM t.fecha_transaccion) =
          EXTRACT(YEAR FROM SYSDATE) - 1
    AND t.cod_tptran_tarjeta IN (102, 103)
)
GROUP BY c.pnombre,
         c.appaterno,
         c.apmaterno,
         c.numrun,
         c.dvrun,
         c.fecha_inscripcion,
         c.cod_region,
         tip.nombre_tipo_cliente,
         tc.nro_tarjeta,
         tc.cupo_compra,
         tc.cupo_disp_compra
ORDER BY "Transacciones" DESC,
         "Zona cliente" ASC,
         "Nombre Cliente" ASC;
-- CASO 2: RESUMEN DE COMPRAS Y AVANCES
-- Insercion de los registros en la tabla resumen

INSERT INTO resumen_compra_avance_puntos (
    run_cliente,
    nombre_cliente,
    monto_compras_avances,
    categorizacion_cliente,
    puntos
)
SELECT
    TO_CHAR(c.numrun, 'FM00G000G000',
        'NLS_NUMERIC_CHARACTERS='',.''')
        || '-' || LOWER(c.dvrun) AS RUN_CLIENTE,
    INITCAP(TRIM(c.pnombre) || ' ' ||
        NVL(TRIM(c.snombre) || ' ', '') ||
        TRIM(c.appaterno) ||
        NVL(' ' || TRIM(c.apmaterno), ''))
        AS NOMBRE_CLIENTE,
    TO_CHAR(NVL(SUM(tr.monto_total_transaccion), 0),
        'FM$999G999G999G990',
        'NLS_NUMERIC_CHARACTERS='',.''')
        AS MONTO_COMPRAS_AVANCES,
    CASE
        WHEN NVL(SUM(tr.monto_total_transaccion), 0) < 100000
            THEN 'SIN CATEGORIA'
        WHEN SUM(tr.monto_total_transaccion) <= 1000000
            THEN 'BRONCE'
        WHEN SUM(tr.monto_total_transaccion) <= 4000000
            THEN 'PLATA'
        WHEN SUM(tr.monto_total_transaccion) <= 8000000
            THEN 'SILVER'
        WHEN SUM(tr.monto_total_transaccion) <= 15000000
            THEN 'GOLD'
        ELSE 'PLATINUM'
    END AS CATEGORIZACION_CLIENTE,
    0 AS PUNTOS
FROM cliente c
JOIN tarjeta_cliente tc
    ON c.numrun = tc.numrun
LEFT JOIN transaccion_tarjeta_cliente tr
    ON tc.nro_tarjeta = tr.nro_tarjeta
    AND EXTRACT(YEAR FROM tr.fecha_transaccion) =
        EXTRACT(YEAR FROM SYSDATE) - 1
WHERE c.fecha_inscripcion >=
      ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -120)
AND c.fecha_inscripcion < TRUNC(SYSDATE, 'YYYY')
GROUP BY c.numrun,
         c.dvrun,
         c.pnombre,
         c.snombre,
         c.appaterno,
         c.apmaterno;

-- Confirmacion de los cambios

COMMIT;

-- Verificacion de los registros insertados

SELECT *
FROM resumen_compra_avance_puntos
ORDER BY nombre_cliente ASC;

-- CASO 3: ACTUALIZACION DE PUNTOS

-- Actualizacion de puntos de los clientes beneficiarios

UPDATE resumen_compra_avance_puntos r
SET puntos = (
    SELECT ROUND(
        NVL(SUM(tr.monto_total_transaccion), 0)
        / 10000 * 250
    )
    FROM cliente c
    JOIN tarjeta_cliente tc
        ON c.numrun = tc.numrun
    JOIN transaccion_tarjeta_cliente tr
        ON tc.nro_tarjeta = tr.nro_tarjeta
    WHERE r.run_cliente =
        TO_CHAR(c.numrun, 'FM00G000G000',
            'NLS_NUMERIC_CHARACTERS='',.''')
        || '-' || LOWER(c.dvrun)
    AND EXTRACT(YEAR FROM tr.fecha_transaccion) =
        EXTRACT(YEAR FROM SYSDATE) - 1
)
WHERE r.categorizacion_cliente <> 'SIN CATEGORIA'
AND EXISTS (
    SELECT 1
    FROM tarjeta_cliente tc
    JOIN cliente c
        ON tc.numrun = c.numrun
    WHERE r.run_cliente =
        TO_CHAR(c.numrun, 'FM00G000G000',
            'NLS_NUMERIC_CHARACTERS='',.''')
        || '-' || LOWER(c.dvrun)
    AND tc.cupo_compra >= 1000000
);

-- Confirmacion de los cambios

COMMIT;

-- Verificacion de los puntos actualizados

SELECT *
FROM resumen_compra_avance_puntos
ORDER BY nombre_cliente ASC;