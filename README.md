# FPL Expected-Points Model and Squad Optimiser

An end-to-end Fantasy Premier League project that uses Python to ingest FPL data, PostgreSQL to store it, R to forecast player points, and PuLP to select a squad under budget, position and club constraints.

In a retrospective replay of 2026/27 Gameweeks 6–16, the position-and-fixture model's squads averaged **56.1 realised points per gameweek**, compared with **46.5** for the full regression without those features and **45.6** for a last-three-gameweek average. The replay covers 11 gameweeks and does not fully reconstruct the information available at each deadline.

## How it works

| Step | File | What it does |
|---|---|---|
| Ingest | `ingest.py` | Loads player, team, fixture and player-history data into PostgreSQL. |
| Build features | `modelling/01_build_features.R` | Aggregates fixture data to player-gameweeks and computes lagged points, minutes, expected goals and expected assists. Adds position, home share and fixture difficulty for the context model. |
| Backtest forecasts | `modelling/02_backtest.R` | Fits each model on earlier gameweeks and evaluates it on the next one. Exports forecast metrics and writes predictions for the optimiser replay. |
| Forecast the next GW | `modelling/03_predict_next_gw.R` | Fits both regression models and writes versioned forecasts to PostgreSQL. |
| Select a squad | `optimise_squad.py` | Reads forecasts and player details from `v_forecast` and selects a squad, starting XI and captain. |
| Replay squad selection | `backtest_optimiser.py` | Selects squads from historical forecasts and compares their realised points. |
| Plot results | modelling/04_plot_results.R | Draws the per-gameweek replay chart from the exported CSV. |

## Results

### Player-point forecasts

The expanding-window backtest scored 4,153 player-gameweeks across GW6–16, about 81% of the available rows. All models were compared on the same eligible rows. MAE is mean absolute error in FPL points; RMSE gives greater weight to large errors. Spearman measures how well the forecasts rank players. Top-20 points is the average actual score of the 20 highest-ranked players each week.

| Model | MAE | RMSE | Spearman | Top-20 actual points |
|---|---:|---:|---:|---:|
| Training mean | 2.14 | 2.92 | — | — |
| Last-three-GW average | 2.09 | 3.04 | 0.388 | 3.82 |
| Regression: recent average only | 2.01 | 2.81 | 0.388 | 3.82 |
| Regression: full | 1.94 | 2.78 | 0.430 | 3.84 |
| Regression: position + fixture | 1.94 | 2.76 | 0.433 | 4.31 |

The full regression reduced MAE by 0.152 points relative to the last-three-GW average (95% player-cluster bootstrap interval: 0.112 to 0.191). Adding position and fixture features did not clearly improve MAE: the paired gain was −0.005 points (95% interval: −0.017 to 0.007). It did improve observed top-20 results, outperforming the full regression on that measure in 7 of 11 gameweeks.

### Squad optimiser replay

The optimiser selects a fresh 15-player squad each week under a £100m budget, with position quotas and a maximum of three players per club. It selects a legal starting XI and captain, and gives bench forecasts a 10% weight in its objective. The replay score uses realised XI points plus the captain's points a second time; it does not include bench substitutions.

| Forecast strategy | Mean realised points per GW |
|---|---:|
| Position + fixture regression | 56.09 |
| Recent-average-only regression | 46.82 |
| Full regression | 46.55 |
| Last-three-GW average | 45.64 |
| Random-score baseline (30 solves per GW) | 27.83 |

![Realised points per gameweek by strategy](images/fpl-results.png)

The position-and-fixture model beat the full regression in 8 of 11 gameweeks, by 9.55 points per week on average. The approximate paired 95% interval was −0.05 to +19.14 points per week. This is a promising result for squad selection, not a firm estimate of future gains.

## Run locally

### 1. Set up Python and PostgreSQL

From the repository root:

```bash
python -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
cp .env.example .env
```

Fill in `.env` with your local PostgreSQL connection details and keep it out of Git. Create an empty database named `fpl_db` (or use the name you configure in `.env`), then load `sql/schema.sql` using a role with permission to create tables and views. For example, replace `YOUR_DB_USER` with your PostgreSQL username:

```bash
psql -h localhost -p 5432 -U YOUR_DB_USER -d fpl_db \
  -v ON_ERROR_STOP=1 -f sql/schema.sql
python ingest.py
```

### 2. Restore R packages and build forecasts

Open `modelling/fpl-model-r.Rproj` in RStudio. Run this from the `modelling/` working directory:

```r
renv::restore()
source("02_backtest.R")
source("03_predict_next_gw.R")
```

`02_backtest.R` produces the forecast evaluation and prepares `backtest_predictions`. `03_predict_next_gw.R` produces versioned forecasts for squad selection. Both scripts load the connection and feature scripts themselves.

### 3. Select a squad or run the replay

Back in the repository root, with the Python environment active:

```bash
python optimise_squad.py --model lm_ctx_3gw_v2
python backtest_optimiser.py --random-draws 30
```

Use `--model lm_full_3gw_v1` to select a squad with the full regression without position and fixture context. The live optimiser filters to players marked available with a non-missing forecast.

## Limitations

- This is a retrospective, 11-gameweek evaluation. Model choices were informed by the same season, and rerunning ingestion against newer data will not necessarily reproduce the tables above.
- The rolling statistics use earlier gameweeks, but fixture difficulty, position and club membership are not reconstructed from deadline-time snapshots. These joins can introduce look-ahead or misclassify players who changed clubs.
- The replay uses prices recorded in player history and a shared candidate pool with historical rows. It does not reconstruct the exact pre-deadline player pool or injury flags.
- The optimiser rebuilds the squad each week. It does not model an existing squad, selling prices, transfers, points hits, chips, vice-captain substitutions or bench auto-substitutions.
- Blank and double gameweeks are not explicitly modelled as separate playing opportunities.
- The random-score baseline uses the same solver with random input scores. It is a sanity check, not a uniform sample of legal squads or a competitive benchmark.

Unofficial personal project. Not affiliated with Fantasy Premier League or the Premier League.
