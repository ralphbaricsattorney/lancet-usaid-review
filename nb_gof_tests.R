library(MASS)

disagg <- read.csv("data/mortality_data/disaggregated_deaths_by_year_by_country.csv")
all_cause <- read.csv("data/mortality_data/all_cause_deaths_by_year_by_country.csv")
pop <- read.csv("data/other_data/population.csv")
names(pop) <- c("country_name", "country_code", "year", "population")

disagg <- merge(
  disagg, pop[, c("country_name", "year", "population")],
  by.x = c("location_name", "year"),
  by.y = c("country_name", "year")
)

all_cause_m <- merge(
  all_cause, pop[, c("country_name", "year", "population")],
  by.x = c("location_name", "year"),
  by.y = c("country_name", "year")
)
all_cause_m$cause_name <- "All causes"
names(all_cause_m)[names(all_cause_m) == "all_cause_deaths"] <- "deaths"

cols <- c("location_name", "year", "cause_name", "deaths", "population")
combined <- rbind(disagg[, cols], all_cause_m[, cols])
combined <- combined[
  !is.na(combined$deaths) &
    !is.na(combined$population) &
    combined$population > 0,
]

have_nortest <- requireNamespace("nortest", quietly = TRUE)

fit_nb <- function(sub, use_fe) {
  form <- if (use_fe) {
    deaths ~ factor(location_name) + offset(log(population))
  } else {
    deaths ~ 1 + offset(log(population))
  }
  tryCatch(suppressWarnings(glm.nb(form, data = sub)),
           error = function(e) NULL)
}

# Randomized quantile residuals for a discrete distribution.
# Under a correctly specified NB, these are standard normal.
qres_nb <- function(y, mu, theta) {
  a <- pnbinom(y - 1, size = theta, mu = mu)
  b <- pnbinom(y,     size = theta, mu = mu)
  u <- runif(length(y), a, b)
  u <- pmin(pmax(u, 1e-12), 1 - 1e-12)
  qnorm(u)
}

test_nb_fit <- function(sub) {
  sub <- sub[sub$deaths >= 0, ]
  base <- data.frame(
    n = nrow(sub),
    zeros = sum(sub$deaths == 0),
    mean_deaths = mean(sub$deaths),
    var_deaths = var(sub$deaths),
    model = NA_character_,
    theta = NA_real_,
    obs_zero_frac = mean(sub$deaths == 0),
    exp_zero_frac = NA_real_,
    p_zero = NA_real_,
    ks_D = NA_real_,
    p_ks = NA_real_,
    ad_A = NA_real_,
    p_ad = NA_real_,
    nb_fits = NA
  )
  if (nrow(sub) < 20) return(base)

  fit <- fit_nb(sub, use_fe = TRUE); model_used <- "FE (country)"
  if (is.null(fit)) { fit <- fit_nb(sub, use_fe = FALSE); model_used <- "intercept-only" }
  if (is.null(fit)) return(base)

  mu <- fitted(fit)
  theta <- fit$theta
  y <- sub$deaths

  set.seed(1)
  z <- qres_nb(y, mu, theta)

  ks <- suppressWarnings(ks.test(z, "pnorm"))

  ad_stat <- NA_real_; p_ad <- NA_real_
  if (have_nortest) {
    ad <- tryCatch(nortest::ad.test(z), error = function(e) NULL)
    if (!is.null(ad)) { ad_stat <- as.numeric(ad$statistic); p_ad <- ad$p.value }
  }

  # Zero-inflation / deflation: observed vs expected zero fraction under fitted NB
  p0_i <- dnbinom(0, size = theta, mu = mu)
  exp_zero_frac <- mean(p0_i)
  # Variance of the sum of independent Bernoullis with heterogeneous p
  var_sum <- sum(p0_i * (1 - p0_i))
  obs_zeros <- sum(y == 0)
  se_frac <- sqrt(var_sum) / length(y)
  z_zero <- (mean(y == 0) - exp_zero_frac) / max(se_frac, 1e-12)
  p_zero <- 2 * pnorm(-abs(z_zero))

  # Overall verdict: NB fits if KS not rejected AND zero test not rejected
  # (using AD when available in place of KS for more power)
  primary_p <- if (!is.na(p_ad)) p_ad else ks$p.value
  fits <- (primary_p > 0.05) && (p_zero > 0.05)

  base$model <- model_used
  base$theta <- theta
  base$exp_zero_frac <- exp_zero_frac
  base$p_zero <- p_zero
  base$ks_D <- as.numeric(ks$statistic)
  base$p_ks <- ks$p.value
  base$ad_A <- ad_stat
  base$p_ad <- p_ad
  base$nb_fits <- fits
  base
}

causes <- sort(unique(disagg$cause_name))
causes <- c(causes, "All causes")

results <- do.call(rbind, lapply(causes, function(c) {
  cat("Testing:", c, "\n")
  r <- test_nb_fit(combined[combined$cause_name == c, ])
  cbind(cause_name = c, r)
}))

options(scipen = 6, digits = 4)
cat("\n===== Does NB fit? (randomized quantile residuals) =====\n")
cat("Model: deaths ~ factor(location_name) + offset(log(population))\n\n")

# Print compact
disp <- results[, c("cause_name", "n", "zeros", "theta",
                    "obs_zero_frac", "exp_zero_frac", "p_zero",
                    "ks_D", "p_ks", "ad_A", "p_ad", "nb_fits")]
print(disp, row.names = FALSE)

cat("\nInterpretation:\n")
cat(" theta         : NB dispersion parameter (from glm.nb).\n")
cat(" obs/exp_zero  : Observed vs NB-predicted fraction of zero-death rows.\n")
cat(" p_zero        : Test of observed = expected zeros under fitted NB. Small => zero-inflation/deflation.\n")
cat(" ks_D, p_ks    : Kolmogorov-Smirnov of quantile residuals vs N(0,1). Small p => NB rejected.\n")
cat(" ad_A, p_ad    : Anderson-Darling of quantile residuals vs N(0,1) (more powerful; small p => reject).\n")
cat(" nb_fits       : TRUE iff both the residual normality test and the zero test fail to reject at 0.05.\n")

write.csv(results, "nb_gof_results.csv", row.names = FALSE)
cat("\nWrote nb_gof_results.csv\n")
