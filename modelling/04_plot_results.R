library(readr)
library(dplyr)
library(tidyr)
library(ggplot2)

bt <- read_csv("~/Documents/FPL project/fpl_model/output/optimiser_backtest_by_gameweek.csv",
               show_col_types = FALSE)

labels <- c(
  pred_ctx           = "Position + fixture regression",
  pred_full          = "Full regression",
  pred_one           = "Recent-average-only regression",
  pred_recent        = "Last-3-GW average",
  random_valid_squad = "Random-score baseline"
)

long <- bt |>
  pivot_longer(-gameweek, names_to = "strategy", values_to = "points") |>
  mutate(strategy = factor(strategy, levels = names(labels), labels = labels))

means <- long |>
  group_by(strategy) |>
  summarise(m = mean(points), .groups = "drop")

long <- long |>
  left_join(means, by = "strategy") |>
  mutate(legend = sprintf("%s (mean %.1f)", strategy, m))

p <- ggplot(long, aes(gameweek, points, colour = legend, linetype = legend)) +
  geom_line(linewidth = 0.9) +
  geom_point(size = 1.8) +
  scale_x_continuous(breaks = unique(long$gameweek)) +
  labs(
    title = "Realised points per gameweek by forecasting strategy",
    subtitle = "Retrospective optimiser replay, GW6-16 (11 gameweeks)",
    x = "Gameweek", y = "Realised points (XI + captain bonus)",
    colour = NULL, linetype = NULL
  ) +
  theme_minimal(base_size = 12) +
  theme(legend.position = "bottom", legend.direction = "vertical")

dir.create("../images", showWarnings = FALSE)
ggsave("../images/fpl-results.png", p, width = 8, height = 6, dpi = 200)