# LumiStock

**Product-level customer composition and inventory decisions in e-commerce.**

Two products can sell the same number of units in a week but to very different buyers: one mostly to first-time customers, the other mostly to a few wholesalers who reorder every month. LumiStock asks whether this difference in *who buys* a product is associated with differences in its demand pattern, and whether it can help set better stock levels.

```
Customer-level history → Product-level customer composition → Demand characteristics → Inventory decisions
```

The study uses observational data, so all results are described as associations, not causal effects.

> **Status (December 2026):** data cleaning, time-sliced customer segmentation, cohort retention, basket analysis and the weekly calendar are done, and a first version of the static website (`src/`, in Chinese) presents these results. Product composition, demand classification, forecasting and inventory simulation are in progress.

## Data

[UCI Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii): 1,067,371 transaction lines from a UK online gift retailer, 2009-12-01 to 2011-12-09. Many of its customers are wholesalers, which matters when reading "high-frequency customer" results.

## Pipeline

Every data step is a standalone DuckDB SQL file that reads parquet and writes parquet/JSON, so each step can be run and checked on its own.

| Step | File | What it does | Main output |
|---|---|---|---|
| 00 | `sql/00_load_raw.sql` | Load both Excel sheets, convert types, remove nothing | `data/processed/raw_transactions.parquet` |
| 01 | `sql/01_explore.sql` | Exploration that justifies each cleaning rule (read-only) | printed results |
| 02 | `sql/02_clean.sql` | 8 cleaning steps, each logged with rows, units and revenue removed | `clean_transactions.parquet`, `cancellations.parquet`, `outputs/cleaning_log.json` |
| 03 | `sql/03_customers.sql` | Weekly customer segments (new / repeat / high-frequency) using **only past history** | `customer_week_segments.parquet`, `outputs/segment_weekly_summary.json` |
| 04 | `sql/04_cohort_retention.sql` | Monthly cohort retention matrix | `outputs/cohort_retention.json` |
| 05 | `sql/05_basket.sql` | Product association rules (support, confidence, lift) | `outputs/basket_rules.json` |
| 06 | `sql/06_week_calendar.sql` | Trading calendar (closed / partial / edge weeks), product × week panel, sample selection | `week_calendar.parquet`, `product_week_panel.parquet`, `outputs/sample_selection.json` |
| 90 | `sql/90_site_export.sql` | Reshape results of 02–06 into small JSON files for the website, then re-check the key numbers | `outputs/site/*.json` |

### Cleaning summary

From `outputs/cleaning_log.json`:

| # | Step | Rows removed | Rows after |
|---|---|---:|---:|
| 0 | Raw data | – | 1,067,371 |
| 1 | Remove the overlap between the two Excel sheets (2010-12-01 to 12-09) | 22,523 | 1,044,848 |
| 2 | Normalise stock codes and descriptions (e.g. `85123a` → `85123A`) | 0 | 1,044,848 |
| 3 | Remove exact duplicate lines | 11,812 | 1,033,036 |
| 4 | Remove orders fully cancelled within 24 hours (one-to-one matching) | 1,433 | 1,031,603 |
| 5 | Remove cancellation invoices (`C…`) | 19,104 | 1,012,499 |
| 6 | Remove other non-positive quantities (stock adjustments) | 3,393 | 1,009,106 |
| 7 | Remove non-positive prices | 2,626 | 1,006,480 |
| 8 | Remove non-product codes (postage, fees, manual adjustments) | 4,609 | 1,001,871 |

1,001,871 lines (93.86%) remain. Lines without a customer ID (22.6% of lines but only 6.3% of units) stay in product demand but are left out of composition measures.

## Key decisions

- **No look-ahead in segmentation.** A customer's segment in week *t* is computed only from purchases before week *t*, using a 26-week look-back window (`RANGE BETWEEN INTERVAL 182 DAY PRECEDING AND INTERVAL 7 DAY PRECEDING`). The first 26 weeks are a warm-up period. The high-frequency threshold (≥ 6 orders in 26 weeks, about one order a month) was chosen from warm-up data only, and thresholds of 3 and 13 are used as robustness checks.
- **Cancellations matched to orders.** An order line cancelled in full by the same customer within 24 hours is treated as a mistaken order and removed. Later cancellations are treated as returns and the original sale is kept. Matching is one-to-one.
- **Composition by units, not head count.** A product's composition is the share of its units bought by each customer segment.
- **Zero-filling only where a product is on sale.** Weekly series are filled with zeros only between a product's first and last sales week. The two Christmas closure weeks are treated as missing, not as zero demand, and the incomplete first and last weeks are dropped.

## First results

- **Retention:** across complete cohorts, 20.9% of customers buy again in the month after their first purchase. Retention falls to its lowest point, 13.4%, in month 10 and rises again to 18.4% in month 12, which suggests an annual reorder cycle.
- **Baskets:** the strongest association rules link variants of the same product line (lift ≈ 46), which suggests that wholesale buyers order whole collections together.
- **Segments:** after the warm-up period, repeat customers account for 44.6% of units, high-frequency customers for 38.0%, new customers for 10.6% and lines without a customer ID for 6.8%.

## Reproduce

Requires Python 3.12. The first run of step 00 needs internet access to install DuckDB's Excel extension.

```bash
python -m venv .venv
.venv/Scripts/python -m pip install -r requirements.txt   # macOS/Linux: .venv/bin/python
```

Download `online_retail_II.xlsx` from the UCI link above into `data/raw/`, then run the steps in order from the project root:

```bash
python analysis/run_sql.py sql/00_load_raw.sql
python analysis/run_sql.py sql/02_clean.sql
python analysis/run_sql.py sql/01_explore.sql      # optional; section 11 needs step 02
python analysis/run_sql.py sql/03_customers.sql
python analysis/run_sql.py sql/04_cohort_retention.sql
python analysis/run_sql.py sql/05_basket.sql
python analysis/run_sql.py sql/06_week_calendar.sql
python analysis/run_sql.py sql/90_site_export.sql
```

To build and view the website (requires Node.js and pnpm):

```bash
pnpm install
pnpm build
pnpm preview
```

## Repository layout

```
sql/         numbered DuckDB queries (the data pipeline)
analysis/    Python runner and, later, models and simulation
docs/        exploration findings and method notes
outputs/     JSON results used by the website and the thesis
data/        raw and processed data (not committed; see data/README.md)
src/         static website (React + Vite + Recharts); every number is read from outputs/
```

## Tech stack

DuckDB SQL for data preparation; Python (pandas, scikit-learn, LightGBM) for modelling; React + Vite + Recharts for a static website.
