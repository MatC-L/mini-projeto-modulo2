-- =============================================================================
-- PostgreSQL: modelo equivalente ao BigQuery
-- (Transform/create_and_transform_dataset.sql + staging do load).
--
-- IMPORTANTE (pgAdmin / PostgreSQL):
--   * Crie ou use um DATABASE com o nome que quiser (ex.: clamed_iqvia_dataset).
--   * DATABASE e SCHEMA sao coisas diferentes: o schema padrao e "public".
--   * Conecte-se a esse database e execute este script — as tabelas vao para
--     o schema public (nao e necessario criar um schema homonimo ao database).
--
-- Uso: ERD Editor / diagrama ER. Apenas DDL; sem dados.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Staging — upload_data_BQ.py → stg_* (sem FK para dimensoes)
-- -----------------------------------------------------------------------------
CREATE TABLE public.stg_filial_brick_raw (
    brick           TEXT,
    cod_filial      TEXT
);

CREATE TABLE public.stg_ms_raw (
    brick                   TEXT,
    ean                     TEXT,
    cod_prod_catarinense    TEXT,
    vol_concorrente_indep   NUMERIC,
    vol_concorrente_rede    NUMERIC,
    vol_clamed_pp           NUMERIC
);

-- -----------------------------------------------------------------------------
-- 1) dim_brick
-- -----------------------------------------------------------------------------
CREATE TABLE public.dim_brick (
    id_brick        BIGINT PRIMARY KEY,
    brick           TEXT NOT NULL UNIQUE,
    data_cadastro   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- -----------------------------------------------------------------------------
-- 2) dim_filial
-- -----------------------------------------------------------------------------
CREATE TABLE public.dim_filial (
    id_filial       BIGINT PRIMARY KEY,
    filial          TEXT NOT NULL,
    fk_brick        BIGINT NOT NULL REFERENCES public.dim_brick (id_brick),
    data_cadastro   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (filial, fk_brick)
);

-- -----------------------------------------------------------------------------
-- 3) dim_produto_scd2
-- -----------------------------------------------------------------------------
CREATE TABLE public.dim_produto_scd2 (
    sk_produto              BIGINT PRIMARY KEY,
    id_produto_original     TEXT NOT NULL,
    valor_produto           NUMERIC,
    data_inicio_validade    TIMESTAMPTZ NOT NULL,
    data_fim_validade       TIMESTAMPTZ,
    flag_ativo              BOOLEAN NOT NULL
);

CREATE INDEX idx_dim_produto_scd2_natural_ativo
    ON public.dim_produto_scd2 (id_produto_original)
    WHERE flag_ativo = TRUE;

-- -----------------------------------------------------------------------------
-- 4) fact_vendas_iqvia
-- -----------------------------------------------------------------------------
CREATE TABLE public.fact_vendas_iqvia (
    id_venda                BIGINT PRIMARY KEY,
    fk_brick                BIGINT NOT NULL REFERENCES public.dim_brick (id_brick),
    fk_sk_produto           BIGINT REFERENCES public.dim_produto_scd2 (sk_produto),
    ean                     TEXT NOT NULL,
    cod_prod_catarinense    TEXT,
    vol_concorrente_indep   NUMERIC NOT NULL DEFAULT 0,
    vol_concorrente_rede    NUMERIC NOT NULL DEFAULT 0,
    vol_clamed_pp           NUMERIC NOT NULL DEFAULT 0,
    vol_total_mercado       NUMERIC,
    participacao_clamed     NUMERIC,
    data_carga              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (fk_brick, ean)
);

CREATE INDEX idx_fact_vendas_fk_brick
    ON public.fact_vendas_iqvia (fk_brick);

CREATE INDEX idx_fact_vendas_fk_produto
    ON public.fact_vendas_iqvia (fk_sk_produto);

COMMENT ON TABLE public.fact_vendas_iqvia IS 'Mirror logico do fato BigQuery; ERD / documentacao.';
