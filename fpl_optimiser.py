import pandas as pd
import pulp

SQUAD = {1: 2, 2: 5, 3: 5, 4: 3}
XI_MIN = {1: 1, 2: 3, 3: 2, 4: 1}
XI_MAX = {1: 1, 2: 5, 3: 5, 4: 3}


def solve_squad(df, budget_tenths=1000, bench_weight=0.1):
    df = df.reset_index(drop=True)
    idx = list(df.index)
    ep = df["expected_points"].astype(float)

    prob = pulp.LpProblem("fpl_squad", pulp.LpMaximize)
    x = pulp.LpVariable.dicts("squad", idx, cat="Binary")
    s = pulp.LpVariable.dicts("xi", idx, cat="Binary")
    c = pulp.LpVariable.dicts("captain", idx, cat="Binary")

    prob += pulp.lpSum(
        ep[i] * (s[i] + c[i]) + bench_weight * ep[i] * (x[i] - s[i]) for i in idx
    )
    prob += pulp.lpSum(x[i] for i in idx) == 15
    prob += pulp.lpSum(s[i] for i in idx) == 11
    prob += pulp.lpSum(c[i] for i in idx) == 1
    prob += pulp.lpSum(int(df.at[i, "cost"]) * x[i] for i in idx) <= budget_tenths

    for pos, n in SQUAD.items():
        members = [i for i in idx if df.at[i, "position_id"] == pos]
        prob += pulp.lpSum(x[i] for i in members) == n
        prob += pulp.lpSum(s[i] for i in members) >= XI_MIN[pos]
        prob += pulp.lpSum(s[i] for i in members) <= XI_MAX[pos]

    for _, grp in df.groupby("team_id"):
        prob += pulp.lpSum(x[i] for i in grp.index) <= 3

    for i in idx:
        prob += s[i] <= x[i]
        prob += c[i] <= s[i]

    prob.solve(pulp.PULP_CBC_CMD(msg=False))
    status = pulp.LpStatus[prob.status]
    if status != "Optimal":
        raise RuntimeError(f"Solver status: {status}")

    return df.assign(
        in_squad=[pulp.value(x[i]) > 0.5 for i in idx],
        starts=[pulp.value(s[i]) > 0.5 for i in idx],
        captain=[pulp.value(c[i]) > 0.5 for i in idx],
    )