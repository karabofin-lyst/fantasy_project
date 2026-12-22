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

player_info <- DBI::dbGetQuery(con,
                               "SELECT player_id, team_id, element_type FROM public.players") |>
  mutate(position = factor(element_type, levels = 1:4,
                           labels = c("GK", "DEF", "MID", "FWD"))) |>
  select(player_id, team_id, position)

team_context <- DBI::dbGetQuery(con, "
  SELECT team_id, gameweek,
         count(*)::int         AS n_fixtures,
         avg(is_home)::float   AS home_share,
         avg(fdr)::float       AS avg_fdr
  FROM (
    SELECT team_h AS team_id, gameweek, 1 AS is_home, team_h_difficulty AS fdr
    FROM public.fixtures WHERE gameweek IS NOT NULL
    UNION ALL
    SELECT team_a, gameweek, 0, team_a_difficulty
    FROM public.fixtures WHERE gameweek IS NOT NULL
  ) f
  GROUP BY team_id, gameweek")

add_context <- function(df) {
  df |>
    left_join(player_info,  by = "player_id") |>
    left_join(team_context, by = c("team_id", "gameweek"))
}

features <- add_context(build_features(weekly))