# Arquitetura — meu fluxo (mini-projeto IQVIA)

Pipeline real: arquivos Excel → carga com Python no BigQuery → transformação SQL no dataset (dimensões e fato com `fk_sk_produto`) → tabelas para dashboard → Looker Studio.

```mermaid
%%{init: {
  "theme": "base",
  "themeVariables": {
    "background": "#050014",
    "primaryColor": "#1a0a2e",
    "primaryTextColor": "#e8dcff",
    "primaryBorderColor": "#00f5ff",
    "secondaryColor": "#12061f",
    "tertiaryColor": "#0d0221",
    "lineColor": "#7df9ff",
    "arrowheadColor": "#ff2a6d",
    "textColor": "#d4c4f7",
    "fontFamily": "ui-sans-serif, system-ui, sans-serif"
  },
  "flowchart": {
    "curve": "basis",
    "padding": 12
  }
}}%%
flowchart LR
  subgraph extract["⚡ EXTRACT"]
    X1["filial-brick_sample.xlsx"]
    X2["MS_12_2022_sample.xlsx"]
  end

  subgraph load["⚡ LOAD — upload_data_BQ.py"]
    PY["pandas + google-cloud-bigquery<br/>LoadJobConfig WRITE_TRUNCATE"]
    STG1[("stg_filial_brick_raw")]
    STG2[("stg_ms_raw")]
    PY --> STG1
    PY --> STG2
  end

  subgraph transform["⚡ TRANSFORM — create_and_transform_dataset.sql"]
    DIM1[("dim_brick")]
    DIM2[("dim_filial")]
    SCD[("dim_produto_scd2")]
    FACT[("fact_vendas_iqvia")]
    STG1 --> DIM1
    STG1 --> DIM2
    DIM1 --> DIM2
    STG2 --> SCD
    STG2 --> FACT
    DIM1 --> FACT
    SCD -->|fk_sk_produto| FACT
  end

  subgraph viz["⚡ DASHBOARD — CTEs_dashboard.sql"]
    DASH[("fact_vendas_iqvia_dashboard")]
    PIZZA1[("pizza_consolidado_total")]
    PIZZA2[("pizza_produto_destaque")]
    BARRAS[("grafico_barras_top_produtos")]
    STATS[("estatisticas_gerais")]
    FACT --> DASH
    DIM1 --> DASH
    DASH --> PIZZA1
    DASH --> PIZZA2
    DASH --> BARRAS
    DASH --> STATS
  end

  subgraph consume["⚡ CONSUMO"]
    LK["Looker Studio<br/>fontes: tabelas do dashboard"]
  end

  X1 --> PY
  X2 --> PY
  PIZZA1 --> LK
  PIZZA2 --> LK
  BARRAS --> LK
  STATS --> LK
  DASH --> LK

  %% Arestas neon: traco ciano grosso; aresta fk_sk_produto (9a ligacao) em magenta
  linkStyle default stroke:#00fff7,stroke-width:3px
  linkStyle 8 stroke:#ff00ea,stroke-width:4px

  classDef cyberExtract fill:#12082a,stroke:#00f5ff,stroke-width:2px,color:#9bf6ff
  classDef cyberLoad fill:#1a0528,stroke:#ff2a6d,stroke-width:2px,color:#ffc9e6
  classDef cyberStaging fill:#0a1628,stroke:#00fff0,stroke-width:2px,color:#7df9ff
  classDef cyberModel fill:#14061f,stroke:#b967ff,stroke-width:2px,color:#e0b8ff
  classDef cyberScd fill:#2a0a32,stroke:#ff00ea,stroke-width:2px,color:#ff9eed
  classDef cyberViz fill:#1a0f2e,stroke:#fcee0a,stroke-width:2px,color:#fff8b8
  classDef cyberConsume fill:#061a12,stroke:#39ff14,stroke-width:3px,color:#b8ffc4

  class X1,X2 cyberExtract
  class PY cyberLoad
  class STG1,STG2 cyberStaging
  class DIM1,DIM2,FACT cyberModel
  class SCD cyberScd
  class DASH,PIZZA1,PIZZA2,BARRAS,STATS cyberViz
  class LK cyberConsume

  style extract fill:#080018,stroke:#00e5ff,stroke-width:2px,color:#00e5ff
  style load fill:#080018,stroke:#ff2a6d,stroke-width:2px,color:#ff6b9d
  style transform fill:#080018,stroke:#b967ff,stroke-width:2px,color:#d4a5ff
  style viz fill:#080018,stroke:#fcee0a,stroke-width:2px,color:#fff066
  style consume fill:#080018,stroke:#39ff14,stroke-width:2px,color:#5cff5c
```

## Resumo por etapa

| Etapa | O que acontece |
|-------|----------------|
| **Extract** | Planilhas de amostra na pasta `samples/`. |
| **Load** | `upload_data_BQ.py` normaliza nomes de colunas e envia só o necessário para as tabelas `stg_*` no dataset `clamed_iqvia_dataset`. |
| **Transform** | `create_and_transform_dataset.sql` na ordem: `dim_brick` → `dim_filial` → `dim_produto_scd2` → `fact_vendas_iqvia`. O fato faz `LEFT JOIN` em `dim_produto_scd2` (`ean` = `id_produto_original`, `flag_ativo`) e grava `fk_sk_produto`. |
| **Dashboard** | `CTEs_dashboard.sql` materializa tabelas a partir do fato (join com `dim_brick`; base expõe também `fk_sk_produto` para cruzar com a dim produto no Looker). |
| **Looker** | Conecta ao BigQuery e usa essas tabelas como fonte dos gráficos. |

**Observação:** A **carga** de `dim_produto_scd2` usa apenas `stg_ms_raw` (sem `dim_brick`). Já o **fato** combina `stg_ms_raw` + `dim_brick` e ainda **referencia** a dim produto via `fk_sk_produto` (join no próprio `CREATE` do fato), como no SQL.
