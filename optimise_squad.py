import argparse
import os
from pathlib import Path

import pandas as pd
import pulp
from dotenv import load_dotenv
from sqlalchemy import create_engine, text

load_dotenv()
required = ["DB_USER", "DB_PASSWORD", "DB_HOST", "DB_PORT", "DB_NAME"]
missing = [k for k in required if not os.getenv(k)]
if missing:
    raise SystemExit(f"Missing environment variables: {missing}")

engine = create_engine(
    f"postgresql+psycopg2://{os.getenv('DB_USER')}:{os.getenv('DB_PASSWORD')}"
    f"@{os.getenv('DB_HOST')}:{os.getenv('DB_PORT')}/{os.getenv('DB_NAME')}"
)

parser = argparse.ArgumentParser()
parser.add_argument("--gw", type=int, default=None)
parser.add_argument("--model", default="lm_full_3gw_v1")
args = parser.parse_args()

BUDGET_TENTHS = 1000
BENCH_WEIGHT = 0.35
POS = {1: "GK", 2: "DEF", 3: "MID", 4: "FWD"}
SQUAD = {1: 2, 2: 5, 3: 5, 4: 3}
XI_MIN = {1: 1, 2: 3, 3: 2, 4: 1}
XI_MAX = {1: 1, 2: 5, 3: 5, 4: 3}

with engine.connect() as conn:
    gw = args.gw or conn.execute(
        text("SELECT max(target_gameweek) FROM public.predictions")
    ).scalar_one()
    df = pd.read_sql(
        text("""
            SELECT f.player_id, f.web_name, t.short_name AS team, f.team_id,
                   f.position_id, f.price_m::float AS price_m, f.status,
                   f.expected_points::float AS expected_points
            FROM public.v_forecast f
            JOIN public.teams t USING (team_id)
            WHERE f.target_gameweek = :gw AND f.model_version = :mv
              AND f.status = 'a' AND f.expected_points IS NOT NULL
        """),
        conn, params={"gw": int(gw), "mv": args.model},
    )

df = df.reset_index(drop=True)
df["cost"] = (df["price_m"] * 10).round().astype(int)
print(f"GW{gw}, model {args.model}: {len(df)} candidate players")

idx = list(df.index)
prob = pulp.LpProblem("fpl_squad", pulp.LpMaximize)
x = pulp.LpVariable.dicts("squad", idx, cat="Binary")
s = pulp.LpVariable.dicts("xi", idx, cat="Binary")
c = pulp.LpVariable.dicts("captain", idx, cat="Binary")

ep = df["expected_points"]
prob += pulp.lpSum(
    ep[i] * (s[i] + c[i]) + BENCH_WEIGHT * ep[i] * (x[i] - s[i]) for i in idx
)

prob += pulp.lpSum(x[i] for i in idx) == 15
prob += pulp.lpSum(s[i] for i in idx) == 11
prob += pulp.lpSum(c[i] for i in idx) == 1
prob += pulp.lpSum(df.at[i, "cost"] * x[i] for i in idx) <= BUDGET_TENTHS

for pos, n in SQUAD.items():
    members = [i for i in idx if df.at[i, "position_id"] == pos]
    prob += pulp.lpSum(x[i] for i in members) == n
    prob += pulp.lpSum(s[i] for i in members) >= XI_MIN[pos]
    prob += pulp.lpSum(s[i] for i in members) <= XI_MAX[pos]

for team_id, grp in df.groupby("team_id"):
    prob += pulp.lpSum(x[i] for i in grp.index) <= 3

for i in idx:
    prob += s[i] <= x[i]
    prob += c[i] <= s[i]

prob.solve(pulp.PULP_CBC_CMD(msg=False))
status = pulp.LpStatus[prob.status]
if status != "Optimal":
    raise SystemExit(f"Solver status: {status}")

df["in_squad"] = [pulp.value(x[i]) > 0.5 for i in idx]
df["starts"] = [pulp.value(s[i]) > 0.5 for i in idx]
df["captain"] = [pulp.value(c[i]) > 0.5 for i in idx]

pick = df[df["in_squad"]].copy()
pick["pos"] = pick["position_id"].map(POS)
pick = pick.sort_values(["starts", "position_id", "expected_points"],
                        ascending=[False, True, False])
cols = ["web_name", "team", "pos", "price_m", "expected_points", "starts", "captain"]

xi_points = pick.loc[pick.starts, "expected_points"].sum()
cap_bonus = pick.loc[pick.captain, "expected_points"].sum()
print(pick[cols].to_string(index=False))
print(f"\nCost: £{pick['price_m'].sum():.1f}m | "
      f"XI expected points: {xi_points:.2f} | with captain: {xi_points + cap_bonus:.2f}")

Path("output").mkdir(exist_ok=True)
pick[cols].to_csv(f"output/squad_gw{gw}_{args.model}.csv", index=False)