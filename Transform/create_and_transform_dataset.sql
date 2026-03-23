--Tabelas:
-- 1) `root-isotope-490823-b1.clamed_iqvia_dataset.stg_filial_brick_raw`
--    - brick (STRING)
--    - cod_filial (STRING/INT64)
--
-- 2) `root-isotope-490823-b1.clamed_iqvia_dataset.stg_ms_raw`
--    - brick (STRING)
--    - ean (STRING/INT64)
--    - cod_prod_catarinense (STRING/INT64)
--    - vol_concorrente_indep (NUMERIC/FLOAT64)
--    - vol_concorrente_rede (NUMERIC/FLOAT64)
--    - vol_clamed_pp (NUMERIC/FLOAT64)
--
-- Ordem: dim_brick -> dim_filial -> dim_produto_scd2 -> fact_vendas_iqvia (fk_sk_produto -> sk_produto)
--
-- =========================================================
-- 1) DIM_BRICK
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.dim_brick` AS
SELECT
  ROW_NUMBER() OVER (ORDER BY brick) AS id_brick,
  brick,
  CURRENT_TIMESTAMP() AS data_cadastro
FROM (
  SELECT DISTINCT TRIM(CAST(brick AS STRING)) AS brick
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.stg_filial_brick_raw`
  WHERE brick IS NOT NULL
) -- O Bloco representa quais territórios brick existem no staging, limpos e sem duplicata?
;

-- =========================================================
-- 2) DIM_FILIAL
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.dim_filial` AS
WITH filial_base AS (
  SELECT
    TRIM(CAST(brick AS STRING)) AS brick,
    TRIM(CAST(cod_filial AS STRING)) AS filial
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.stg_filial_brick_raw`
  WHERE brick IS NOT NULL
    AND cod_filial IS NOT NULL
),
filial_com_fk AS (
  SELECT
    f.filial,
    b.id_brick AS fk_brick
  FROM filial_base f
  JOIN `root-isotope-490823-b1.clamed_iqvia_dataset.dim_brick` b
    ON f.brick = b.brick
  GROUP BY f.filial, b.id_brick
)
SELECT
  ROW_NUMBER() OVER (ORDER BY fk_brick, filial) AS id_filial,
  filial,
  fk_brick,
  CURRENT_TIMESTAMP() AS data_cadastro
FROM filial_com_fk
;

-- =========================================================
-- 3) DIM_PRODUTO_SCD2 (antes do fato: chave para fk_sk_produto)
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.dim_produto_scd2` (
  sk_produto INT64,
  id_produto_original STRING,
  valor_produto NUMERIC,
  data_inicio_validade TIMESTAMP,
  data_fim_validade TIMESTAMP,
  flag_ativo BOOL
)
AS
WITH produto_por_ean AS (
  SELECT
    TRIM(CAST(ean AS STRING)) AS id_produto_original,
    SUM(COALESCE(SAFE_CAST(vol_clamed_pp AS NUMERIC), 0)) AS valor_produto
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.stg_ms_raw`
  WHERE TRIM(CAST(ean AS STRING)) IS NOT NULL
    AND TRIM(CAST(ean AS STRING)) != ''
  GROUP BY id_produto_original
)
SELECT
  ROW_NUMBER() OVER (ORDER BY id_produto_original) AS sk_produto,
  id_produto_original,
  valor_produto,
  CURRENT_TIMESTAMP() AS data_inicio_validade,
  CAST(NULL AS TIMESTAMP) AS data_fim_validade,
  TRUE AS flag_ativo
FROM produto_por_ean
;

-- =========================================================
-- 4) FACT_VENDAS_IQVIA (fk_sk_produto -> dim_produto_scd2, versao ativa)
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia` AS
WITH ms_base AS (
  SELECT
    TRIM(CAST(brick AS STRING)) AS brick,
    TRIM(CAST(ean AS STRING)) AS ean,
    TRIM(CAST(cod_prod_catarinense AS STRING)) AS cod_prod_catarinense,
    COALESCE(SAFE_CAST(vol_concorrente_indep AS NUMERIC), 0) AS vol_concorrente_indep,
    COALESCE(SAFE_CAST(vol_concorrente_rede AS NUMERIC), 0) AS vol_concorrente_rede,
    COALESCE(SAFE_CAST(vol_clamed_pp AS NUMERIC), 0) AS vol_clamed_pp
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.stg_ms_raw`
  WHERE brick IS NOT NULL
    AND ean IS NOT NULL
),
ms_com_fk AS (
  SELECT
    b.id_brick AS fk_brick,
    m.ean,
    m.cod_prod_catarinense,
    m.vol_concorrente_indep,
    m.vol_concorrente_rede,
    m.vol_clamed_pp
  FROM ms_base m
  JOIN `root-isotope-490823-b1.clamed_iqvia_dataset.dim_brick` b
    ON m.brick = b.brick
),
ms_dedup AS (
  SELECT
    *,
    ROW_NUMBER() OVER (
      PARTITION BY fk_brick, ean
      ORDER BY ean
    ) AS rn
  FROM ms_com_fk
)
SELECT
  ROW_NUMBER() OVER (ORDER BY m.fk_brick, m.ean) AS id_venda,
  m.fk_brick,
  p.sk_produto AS fk_sk_produto,
  m.ean,
  m.cod_prod_catarinense,
  m.vol_concorrente_indep,
  m.vol_concorrente_rede,
  m.vol_clamed_pp,
  (m.vol_concorrente_indep + m.vol_concorrente_rede + m.vol_clamed_pp) AS vol_total_mercado,
  COALESCE(
    SAFE_DIVIDE(
      m.vol_clamed_pp,
      NULLIF((m.vol_concorrente_indep + m.vol_concorrente_rede + m.vol_clamed_pp), 0)
    ),
    0
  ) AS participacao_clamed,
  CURRENT_TIMESTAMP() AS data_carga
FROM ms_dedup m
LEFT JOIN `root-isotope-490823-b1.clamed_iqvia_dataset.dim_produto_scd2` p
  ON m.ean = p.id_produto_original
  AND p.flag_ativo
WHERE m.rn = 1
;