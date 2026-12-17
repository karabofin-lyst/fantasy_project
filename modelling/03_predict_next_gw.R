library(dplyr)

source("00_connect.R")
source("01_build_features.R")   # creates `weekly`, `features`, build_features()

predictors    <- c("points_avg_3gw", "minutes_avg_3gw",
                   "xg_per90_3gw", "xa_per90_3gw")
model_version <- "lm_full_3gw_v1"

last_gw <- max(weekly$gameweek)
next_gw <- last_gw + 1L
message("Latest gameweek in data: ", last_gw, " -> forecasting GW", next_gw)

# 1. Fit on every row with a known outcome and complete predictors
train <- features |>
  filter(if_all(all_of(c("actual_points", predictors)), \(x) !is.na(x)))
fit <- lm(reformulate(predictors, response = "actual_points"), data = train)

# 2. One placeholder row per player for the gameweek being forecast
next_rows <- weekly |>
  distinct(player_id) |>
  mutate(gameweek = next_gw, actual_points = NA_real_,
         minutes = NA_real_, xg = NA_real_, xa = NA_real_)

next_features <- build_features(bind_rows(weekly, next_rows)) |>
  filter(gameweek == next_gw)

# 3. predict() returns NA where a predictor is missing
forecast <- next_features |>
  mutate(expected_points = as.numeric(predict(fit, newdata = next_features)),
         has_forecast    = !is.na(expected_points))

stopifnot(nrow(forecast) == n_distinct(weekly$player_id))
message(sum(forecast$has_forecast), " of ", nrow(forecast),
        " players have a forecast")

# 4. Write to PostgreSQL (re-running replaces the same gameweek/model)
DBI::dbExecute(con, "
  CREATE TABLE IF NOT EXISTS public.predictions (
    target_gameweek integer          NOT NULL,
    player_id       integer          NOT NULL,
    model_version   text             NOT NULL,
    expected_points double precision,
    created_at      timestamptz      NOT NULL DEFAULT now(),
    PRIMARY KEY (target_gameweek, player_id, model_version)
  )")

out <- forecast |>
  transmute(target_gameweek = as.integer(next_gw),
            player_id       = as.integer(player_id),
            model_version   = model_version,
            expected_points)

DBI::dbWithTransaction(con, {
  DBI::dbExecute(con,
                 "DELETE FROM public.predictions
     WHERE target_gameweek = $1 AND model_version = $2",
                 params = list(as.integer(next_gw), model_version))
  DBI::dbAppendTable(con, DBI::Id(schema = "public", table = "predictions"), out)
})

# 5. Audit trail for the CV/README
dir.create("output", showWarnings = FALSE)
write.csv(broom::tidy(fit), "output/model_coefficients.csv", row.names = FALSE)

print(summary(fit))
print(forecast |> filter(has_forecast) |> arrange(desc(expected_points)) |>
        select(player_id, expected_points, points_avg_3gw, minutes_avg_3gw) |>
        head(15))

DBI::dbExecute(con, "
  CREATE OR REPLACE VIEW public.v_forecast AS
  SELECT pr.target_gameweek,
         pr.model_version,
         pr.player_id,
         p.web_name,
         p.team_id,
         p.element_type                  AS position_id,
         p.now_cost / 10.0               AS price_m,
         p.status,
         p.chance_of_playing_next_round,
         pr.expected_points
  FROM public.predictions pr
  JOIN public.players p USING (player_id)
")

DBI::dbGetQuery(con, "
  SELECT web_name, position_id, price_m, status,
         chance_of_playing_next_round, round(expected_points::numeric, 2) AS xpts
  FROM public.v_forecast
  WHERE target_gameweek = (SELECT max(target_gameweek) FROM public.predictions)
    AND expected_points IS NOT NULL
  ORDER BY expected_points DESC
  LIMIT 15
")