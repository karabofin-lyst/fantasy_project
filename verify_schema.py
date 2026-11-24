from dotenv import load_dotenv
import os
from sqlalchemy import create_engine, inspect

load_dotenv()

engine = create_engine(
    f"postgresql+psycopg2://{os.getenv('DB_USER')}:{os.getenv('DB_PASSWORD')}"
    f"@{os.getenv('DB_HOST')}:{os.getenv('DB_PORT')}/{os.getenv('DB_NAME')}"
)

expected = {
    "raw_snapshots", "teams", "players", "fixtures",
    "player_gameweek_stats", "managers", "manager_gameweek_history",
}

found = set(inspect(engine).get_table_names(schema="public"))

print("Found:  ", sorted(found))
print("Missing:", sorted(expected - found) or "none")