library(DBI)
library(RPostgres)

readRenviron("/Users/karabokupane/Documents/FPL project/fpl_model/.env")

con <- dbConnect(
  Postgres(),
  host     = Sys.getenv("DB_HOST"),
  port     = as.integer(Sys.getenv("DB_PORT")),
  dbname   = Sys.getenv("DB_NAME"),
  user     = Sys.getenv("DB_USER"),
  password = Sys.getenv("DB_PASSWORD")
)

dbListTables(con)
dbGetQuery(con, "SELECT COUNT(*) AS n FROM player_gameweek_stats")