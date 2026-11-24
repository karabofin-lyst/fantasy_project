import json
import os
import time

import requests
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

BASE = "https://fantasy.premierleague.com/api"
session = requests.Session()
session.headers.update({"User-Agent": "Mozilla/5.0 (personal FPL modelling project)"})


def get_json(path):
    r = session.get(f"{BASE}/{path}", timeout=30)
    r.raise_for_status()
    return r.json()


def save_raw(conn, endpoint, payload, gameweek=None):
    conn.execute(
        text("INSERT INTO raw_snapshots (endpoint, gameweek, payload) "
             "VALUES (:e, :g, CAST(:p AS JSONB))"),
        {"e": endpoint, "g": gameweek, "p": json.dumps(payload)},
    )


def upsert(conn, table, cols, key_cols, rows):
    if not rows:
        return
    updates = ", ".join(f"{c}=EXCLUDED.{c}" for c in cols if c not in key_cols)
    sql = (f"INSERT INTO {table} ({', '.join(cols)}) "
           f"VALUES ({', '.join(':' + c for c in cols)}) "
           f"ON CONFLICT ({', '.join(key_cols)}) DO UPDATE SET {updates}")
    conn.execute(text(sql), rows)


def num(x):
    return None if x in (None, "") else float(x)


# 1. Reference data: teams, players, fixtures
bootstrap = get_json("bootstrap-static/")
fixtures = get_json("fixtures/")

team_rows = [{
    "team_id": t["id"], "name": t["name"], "short_name": t["short_name"],
    "strength": t.get("strength", t.get("strength_overall_home")),
    "strength_attack_home": t.get("strength_attack_home"),
    "strength_attack_away": t.get("strength_attack_away"),
    "strength_defence_home": t.get("strength_defence_home"),
    "strength_defence_away": t.get("strength_defence_away"),
} for t in bootstrap["teams"]]

player_rows = [{
    "player_id": e["id"], "first_name": e["first_name"],
    "second_name": e["second_name"], "web_name": e["web_name"],
    "team_id": e["team"], "element_type": e["element_type"],
    "now_cost": e["now_cost"], "status": e["status"],
    "chance_of_playing_next_round": e.get("chance_of_playing_next_round"),
} for e in bootstrap["elements"]]

fixture_rows = [{
    "fixture_id": f["id"], "gameweek": f["event"],
    "kickoff_time": f["kickoff_time"],
    "team_h": f["team_h"], "team_a": f["team_a"],
    "team_h_difficulty": f["team_h_difficulty"],
    "team_a_difficulty": f["team_a_difficulty"],
    "team_h_score": f["team_h_score"], "team_a_score": f["team_a_score"],
    "finished": f["finished"],
} for f in fixtures]

with engine.begin() as conn:
    save_raw(conn, "bootstrap-static", bootstrap)
    save_raw(conn, "fixtures", fixtures)
    upsert(conn, "teams", list(team_rows[0]), ["team_id"], team_rows)
    upsert(conn, "players", list(player_rows[0]), ["player_id"], player_rows)
    upsert(conn, "fixtures", list(fixture_rows[0]), ["fixture_id"], fixture_rows)

print(f"Loaded {len(team_rows)} teams, {len(player_rows)} players, {len(fixture_rows)} fixtures")

# 2. Per-player gameweek history (only finished fixtures)
finished_ids = {f["id"] for f in fixtures if f["finished"]}

STAT_COLS = [
    "player_id", "gameweek", "fixture_id", "opponent_team", "minutes", "starts",
    "goals_scored", "assists", "clean_sheets", "goals_conceded", "own_goals",
    "penalties_saved", "penalties_missed", "yellow_cards", "red_cards", "saves",
    "bonus", "bps", "clearances_blocks_interceptions", "tackles", "recoveries",
    "defensive_contribution", "expected_goals", "expected_assists",
    "expected_goal_involvements", "expected_goals_conceded", "total_points",
    "value", "selected", "transfers_in", "transfers_out", "transfers_balance",
    "was_home", "influence", "creativity", "threat", "ict_index",
]
RENAMED = {"player_id": "element", "gameweek": "round", "fixture_id": "fixture",
           "opponent_team": "opponent_team"}
FLOATS = {"expected_goals", "expected_assists", "expected_goal_involvements",
          "expected_goals_conceded", "influence", "creativity", "threat", "ict_index"}


def to_row(h):
    row = {}
    for c in STAT_COLS:
        v = h[RENAMED.get(c, c)]
        row[c] = num(v) if c in FLOATS else v
    return row


active = [e["id"] for e in bootstrap["elements"] if e["minutes"] > 0]
failures = []

for i, pid in enumerate(active, 1):
    try:
        summary = get_json(f"element-summary/{pid}/")
        rows = [to_row(h) for h in summary["history"] if h["fixture"] in finished_ids]
        with engine.begin() as conn:
            save_raw(conn, f"element-summary/{pid}", summary)
            upsert(conn, "player_gameweek_stats", STAT_COLS,
                   ["player_id", "fixture_id"], rows)
    except Exception as exc:
        failures.append((pid, str(exc)))
    if i % 50 == 0:
        print(f"{i}/{len(active)} players done")
    time.sleep(0.15)

print(f"Done. {len(failures)} failures: {failures[:5]}")