import argparse
import os

import numpy as np
import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, text

from fpl_optimiser import solve_squad

load_dotenv()
engine = create_engine(
    f"postgresql+psycopg2://{os.getenv('DB_USER')}:{os.getenv('DB_PASSWORD')}"
    f"@{os.getenv('DB_HOST')}:{os.getenv('DB_PORT')}/{os.getenv('DB_NAME')}"
)

parser = argparse.ArgumentParser()
parser.add_argument("--random-draws", type=int, default=30)
args = parser.parse_args()

with engine.connect() as conn:
    bt = pd.read_sql(text("""
        SELECT target_gameweek, player_id, model_version,
               expected_points, actual_points
        FROM public.backtest_predictions"""), conn)
    prices = pd.read_sql(text("""
        SELECT player_id, gameweek AS target_gameweek, max(value) AS cost
        FROM public.player_gameweek_stats GROUP BY 1, 2"""), conn)
    info = pd.read_sql(text("""
        SELECT player_id, team_id, element_type AS position_id
        FROM public.players"""), conn)

df = bt.merge(prices, on=["player_id", "target_gameweek"]).merge(info, on="player_id")
df["cost"] = df["cost"].astype(int)
df["expected_points"] = df["expected_points"].astype(float)
df["actual_points"] = df["actual_points"].astype(float)


def realised(sq):
    return (sq.loc[sq["starts"], "actual_points"].sum()
            + sq.loc[sq["captain"], "actual_points"].sum())


rows = []
for (gw, mv), grp in df.groupby(["target_gameweek", "model_version"]):
    rows.append({"gameweek": gw, "strategy": mv, "points": realised(solve_squad(grp))})

for gw, grp in df[df["model_version"] == "pred_full"].groupby("target_gameweek"):
    pts = [realised(solve_squad(
               grp.assign(expected_points=np.random.default_rng(seed).random(len(grp)))))
           for seed in range(args.random_draws)]
    rows.append({"gameweek": gw, "strategy": "random_valid_squad",
                 "points": float(np.mean(pts))})

table = pd.DataFrame(rows).pivot(index="gameweek", columns="strategy", values="points")
print(table.round(1).to_string())
print("\nMean points per gameweek:")
print(table.mean().round(2).sort_values(ascending=False).to_string())

os.makedirs("output", exist_ok=True)
table.to_csv("output/optimiser_backtest_by_gameweek.csv")