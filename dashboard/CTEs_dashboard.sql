-- =========================================================
-- 0) Base dashboard (participacao_clamed em 0..100)
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard` AS
SELECT
  f.id_venda,
  f.fk_brick,
  f.fk_sk_produto,
  b.brick,
  f.ean,
  f.cod_prod_catarinense,
  f.vol_concorrente_indep,
  f.vol_concorrente_rede,
  f.vol_clamed_pp,
  COALESCE(
    f.vol_total_mercado,
    (f.vol_concorrente_indep + f.vol_concorrente_rede + f.vol_clamed_pp)
  ) AS vol_total_mercado,
  COALESCE(
    100 * SAFE_DIVIDE(
      f.vol_clamed_pp,
      COALESCE(
        f.vol_total_mercado,
        (f.vol_concorrente_indep + f.vol_concorrente_rede + f.vol_clamed_pp)
      )
    ),
    0
  ) AS participacao_clamed,
  f.data_carga
FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia` f
LEFT JOIN `root-isotope-490823-b1.clamed_iqvia_dataset.dim_brick` b
  ON f.fk_brick = b.id_brick
;

-- =========================================================
-- 1) Pizza: Participação Total de Mercado
-- (categoria, volume, percentual)
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.pizza_consolidado_total` AS
WITH tot AS (
  SELECT SUM(vol_total_mercado) AS total_mercado
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard`
)
SELECT
  categoria,
  volume,
  SAFE_MULTIPLY(SAFE_DIVIDE(volume, tot.total_mercado), 100) AS percentual
FROM (
  SELECT 'Clamed PP' AS categoria, SUM(vol_clamed_pp) AS volume
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard`
  UNION ALL
  SELECT 'Conc. Indep.' AS categoria, SUM(vol_concorrente_indep) AS volume
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard`
  UNION ALL
  SELECT 'Conc. Rede' AS categoria, SUM(vol_concorrente_rede) AS volume
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard`
) x
CROSS JOIN tot
;

-- =========================================================
-- 2) Pizza: Produto com Maior Participação
-- (ean + volumes das 3 categorias)
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.pizza_produto_destaque` AS
SELECT
  ean,
  cod_prod_catarinense,
  vol_clamed_pp,
  vol_concorrente_indep,
  vol_concorrente_rede,
  participacao_clamed
FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard`
ORDER BY participacao_clamed DESC
LIMIT 1
;

-- =========================================================
-- 3) Barras: Top 5 Produtos por Participação Clamed
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.grafico_barras_top_produtos` AS
SELECT
  ean,
  cod_prod_catarinense,
  vol_clamed_pp,
  vol_concorrente_indep,
  vol_concorrente_rede,
  participacao_clamed
FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard`
ORDER BY participacao_clamed DESC
LIMIT 5
;

-- =========================================================
-- 4) Estatísticas Gerais (cards do dashboard)
-- =========================================================
CREATE OR REPLACE TABLE `root-isotope-490823-b1.clamed_iqvia_dataset.estatisticas_gerais` AS
WITH base AS (
  SELECT
    vol_total_mercado,
    vol_clamed_pp,
    vol_concorrente_indep,
    vol_concorrente_rede,
    participacao_clamed
  FROM `root-isotope-490823-b1.clamed_iqvia_dataset.fact_vendas_iqvia_dashboard`
),
ordered AS (
  SELECT
    participacao_clamed,
    ROW_NUMBER() OVER (ORDER BY participacao_clamed) AS rn,
    COUNT(*) OVER () AS n
  FROM base
),
median AS (
  SELECT
    participacao_clamed AS participacao_mediana
  FROM ordered
  WHERE rn = FLOOR((n + 1) / 2)
  LIMIT 1
),
stats AS (
  SELECT
    COUNT(*) AS total_produtos,
    SUM(vol_total_mercado) AS volume_total_mercado,
    AVG(participacao_clamed) AS participacao_media,
    MAX(participacao_clamed) AS participacao_maxima,
    MIN(participacao_clamed) AS participacao_minima,
    SUM(vol_clamed_pp) AS vol_total_clamed,
    SUM(vol_concorrente_indep) + SUM(vol_concorrente_rede) AS vol_total_concorrentes
  FROM base
)
SELECT
  stats.total_produtos,
  stats.volume_total_mercado,
  stats.participacao_media,
  median.participacao_mediana,
  stats.participacao_maxima,
  stats.participacao_minima,
  stats.vol_total_clamed,
  stats.vol_total_concorrentes
FROM stats
CROSS JOIN median
;