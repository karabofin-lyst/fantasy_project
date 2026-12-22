library(dplyr)

source("00_connect.R")
source("01_build_features.R")   # weekly, features, build_features(), add_context()

base_predictors <- c("points_avg_3gw", "minutes_avg_3gw",
                     "xg_per90_3gw", "xa_per90_3gw")
ctx_predictors  <- c(base_predictors, "position", "home_share", "avg_fdr")
models <- list(lm_full_3gw_v1 = base_predictors,
               lm_ctx_3gw_v2  = ctx_predictors)

last_gw <- max(weekly$gameweek)
next_gw <- last_gw + 1L
message("Latest gameweek in data: ", last_gw, " -> forecasting GW", next_gw)

first_ko <- DBI::dbGetQuery(con,
                            "SELECT min(kickoff_time) AS ko FROM public.fixtures WHERE gameweek = $1",
                            params = list(as.integer(next_gw)))$ko
stopifnot(inherits(first_ko, "POSIXct"), !is.na(first_ko))
allow_late <- FALSE
if (!allow_late && Sys.time() >= first_ko) {
  stop("GW", next_gw, " kicked off at ",
       format(first_ko, tz = "Africa/Johannesburg"), "; forecast not written.")
}

next_rows <- weekly |>
  distinct(player_id) |>
  mutate(gameweek = next_gw, actual_points = NA_real_,
         minutes = NA_real_, xg = NA_real_, xa = NA_real_)

next_features <- build_features(bind_rows(weekly, next_rows)) |>
  add_context() |>
  filter(gameweek == next_gw)

DBI::dbExecute(con, "
  CREATE TABLE IF NOT EXISTS public.predictions (
    target_gameweek integer          NOT NULL,
    player_id       integer          NOT NULL,
    model_version   text             NOT NULL,
    expected_points double precision,
    created_at      timestamptz      NOT NULL DEFAULT now(),
    PRIMARY KEY (target_gameweek, player_id, model_version)
  )")

dir.create("output", showWarnings = FALSE)

for (mv in names(models)) {
  vars  <- models[[mv]]
  train <- features |>
    filter(if_all(all_of(c("actual_points", vars)), \(x) !is.na(x)))
  fit <- lm(reformulate(vars, response = "actual_points"), data = train)
  
  forecast <- next_features |>
    mutate(expected_points = as.numeric(predict(fit, newdata = next_features)))
  stopifnot(nrow(forecast) == n_distinct(weekly$player_id))
  message(mv, ": ", sum(!is.na(forecast$expected_points)), " of ",
          nrow(forecast), " players forecast (n_train = ", nrow(train), ")")
  
  out <- forecast |>
    transmute(target_gameweek = as.integer(next_gw),
              player_id       = as.integer(player_id),
              model_version   = mv,
              expected_points)
  
  DBI::dbWithTransaction(con, {
    DBI::dbExecute(con,
                   "DELETE FROM public.predictions
       WHERE target_gameweek = $1 AND model_version = $2",
                   params = list(as.integer(next_gw), mv))
    DBI::dbAppendTable(con, DBI::Id(schema = "public", table = "predictions"), out)
  })
  
  write.csv(broom::tidy(fit),
            file.path("output", paste0("coefficients_", mv, ".csv")),
            row.names = FALSE)
  print(summary(fit))
}