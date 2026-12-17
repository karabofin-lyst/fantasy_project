library(dplyr)

fixture_stats <- DBI::dbGetQuery(con, "
  SELECT player_id, gameweek, fixture_id, minutes,
         total_points, expected_goals, expected_assists
  FROM public.player_gameweek_stats
")

stopifnot(anyDuplicated(fixture_stats[c("player_id", "fixture_id")]) == 0L)

weekly <- fixture_stats |>
  group_by(player_id, gameweek) |>
  summarise(
    actual_points = sum(total_points),
    minutes = sum(minutes),
    xg = sum(expected_goals),
    xa = sum(expected_assists),
    .groups = "drop"
  )

prior_3gw <- function(gw, f) {
  vapply(gw, function(target) {
    idx <- which(gw >= target - 3L & gw < target)
    if (length(idx) == 0L) return(NA_real_)
    f(idx)
  }, numeric(1))
}

per90 <- function(events, minutes) {
  exposure <- sum(minutes)
  if (is.na(exposure) || exposure <= 0) return(NA_real_)
  90 * sum(events) / exposure
}

build_features <- function(weekly) {
  weekly |>
    arrange(player_id, gameweek) |>
    group_by(player_id) |>
    mutate(
      history_gw_3    = prior_3gw(gameweek, length),
      points_avg_3gw  = prior_3gw(gameweek, \(i) mean(actual_points[i])),
      minutes_avg_3gw = prior_3gw(gameweek, \(i) mean(minutes[i])),
      xg_per90_3gw    = prior_3gw(gameweek, \(i) per90(xg[i], minutes[i])),
      xa_per90_3gw    = prior_3gw(gameweek, \(i) per90(xa[i], minutes[i]))
    ) |>
    ungroup() |>
    select(player_id, gameweek, actual_points, history_gw_3,
           points_avg_3gw, minutes_avg_3gw, xg_per90_3gw, xa_per90_3gw)
}

features <- build_features(weekly)
