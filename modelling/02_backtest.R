library(dplyr)
library(tidyr)
library(ggplot2)

source("00_connect.R")
source("01_build_features.R")   # creates `features`

predictors <- c("points_avg_3gw", "minutes_avg_3gw",
                "xg_per90_3gw", "xa_per90_3gw")
f_full <- reformulate(predictors, response = "actual_points")
f_one  <- actual_points ~ points_avg_3gw

ctx_predictors <- c(predictors, "position", "home_share", "avg_fdr")
f_ctx <- reformulate(ctx_predictors, response = "actual_points")

# Same rows for every model: complete cases only
eligible <- features |>
  filter(if_all(all_of(c("actual_points", ctx_predictors)), \(x) !is.na(x)))

first_test_gw <- 6L
test_gws <- first_test_gw:max(eligible$gameweek)

run_fold <- function(gw) {
  train <- filter(eligible, gameweek < gw)
  test  <- filter(eligible, gameweek == gw)
  fit_full <- lm(f_full, data = train)
  fit_one  <- lm(f_one,  data = train)
  fit_ctx  <- lm(f_ctx,  data = train)
  test |>
    mutate(
      test_gw     = gw,
      n_train     = nrow(train),
      pred_mean   = mean(train$actual_points),
      pred_recent = points_avg_3gw,
      pred_one    = predict(fit_one,  newdata = test),
      pred_full   = predict(fit_full, newdata = test),
      pred_ctx    = predict(fit_ctx,  newdata = test)
    ) |>
    select(player_id, test_gw, n_train, actual_points, starts_with("pred_"))
}

preds <- bind_rows(lapply(test_gws, run_fold))
stopifnot("pred_ctx" %in% names(preds))

model_labels <- c(
  pred_mean   = "Training mean",
  pred_recent = "Last-3-GW average",
  pred_one    = "Regression: avg only",
  pred_full   = "Regression: full",
  pred_ctx    = "Regression: + position & fixture"
)

long <- preds |>
  pivot_longer(starts_with("pred_"), names_to = "model", values_to = "pred") |>
  mutate(err = pred - actual_points,
         model = factor(model_labels[model], levels = model_labels))

metrics <- function(d) {
  summarise(d, rows = n(), mae = mean(abs(err)),
            rmse = sqrt(mean(err^2)), bias = mean(err), .groups = "drop")
}

by_gw   <- long |> group_by(model, test_gw) |> metrics()
overall <- long |> group_by(model) |> metrics() |> arrange(mae)

# Coverage: how many player rows each fold could score
coverage <- features |>
  filter(gameweek %in% test_gws) |>
  count(test_gw = gameweek, name = "rows_available") |>
  left_join(count(preds, test_gw, name = "rows_scored"), by = "test_gw")

# Does the full model beat the recent average? Positive = full model better.
gain <- preds |>
  mutate(gain = abs(pred_recent - actual_points) - abs(pred_full - actual_points)) |>
  group_by(player_id) |>
  summarise(s = sum(gain), n = n(), .groups = "drop")

set.seed(42)
boot <- replicate(2000, {
  i <- sample(nrow(gain), replace = TRUE)
  sum(gain$s[i]) / sum(gain$n[i])
})
gain_summary <- data.frame(
  mae_gain = sum(gain$s) / sum(gain$n),
  ci_low = unname(quantile(boot, 0.025)),
  ci_high = unname(quantile(boot, 0.975))
)

dir.create("output", showWarnings = FALSE)
write.csv(overall,  "output/backtest_overall.csv", row.names = FALSE)
write.csv(by_gw,    "output/backtest_by_gameweek.csv", row.names = FALSE)
write.csv(coverage, "output/backtest_coverage.csv", row.names = FALSE)

p <- ggplot(by_gw, aes(test_gw, mae, colour = model)) +
  geom_line() + geom_point() +
  labs(x = "Gameweek forecast", y = "MAE (FPL points)", colour = NULL,
       title = "Expanding-window backtest: forecast error by gameweek")
ggsave("output/backtest_mae_by_gw.png", p, width = 8, height = 5, dpi = 150)

print(overall); print(coverage); print(gain_summary)

paired_gain <- function(base, alt) {
  g <- preds |>
    mutate(gain = abs(.data[[base]] - actual_points) -
             abs(.data[[alt]]  - actual_points)) |>
    group_by(player_id) |>
    summarise(s = sum(gain), n = n(), .groups = "drop")
  set.seed(42)
  b <- replicate(2000, {
    i <- sample(nrow(g), replace = TRUE)
    sum(g$s[i]) / sum(g$n[i])
  })
  data.frame(comparison = paste(alt, "vs", base),
             mae_gain = sum(g$s) / sum(g$n),
             ci_low  = unname(quantile(b, 0.025)),
             ci_high = unname(quantile(b, 0.975)))
}

bind_rows(
  paired_gain("pred_recent", "pred_full"),
  paired_gain("pred_one",    "pred_full"),
  paired_gain("pred_recent", "pred_one")
)

rank_check <- long |>
  filter(model != "Training mean") |>
  group_by(model, test_gw) |>
  summarise(spearman = cor(pred, actual_points, method = "spearman"),
            top20_actual = mean(actual_points[order(-pred)][1:20]),
            .groups = "drop") |>
  group_by(model) |>
  summarise(across(c(spearman, top20_actual), mean))
print(rank_check)
paired_gain("pred_full", "pred_ctx")

bt <- preds |>
  select(player_id, target_gameweek = test_gw, actual_points,
         pred_recent, pred_one, pred_full, pred_ctx) |>
  pivot_longer(starts_with("pred_"), names_to = "model_version",
               values_to = "expected_points") |>
  mutate(player_id = as.integer(player_id),
         target_gameweek = as.integer(target_gameweek))
DBI::dbWriteTable(con, DBI::Id(schema = "public", table = "backtest_predictions"),
                  bt, overwrite = TRUE)