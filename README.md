# lancet-usaid-review

This is the data and code underlying the reproduction analysis written up [here](https://goflaw.substack.com/p/i-tried-reproducing-that-lancet-study?r=41a8s8).

## Data Assembly

`pip` install the polars requirement inside a fresh conda environment

`pip install -r requirements.txt`

The intermediate data problems are already checked in in `data`. To recreate the mortality data run

`python make_gbd_mortality.py` and to create the USAID disbursement and exposure data run

`python make_usaid_disbursements.py`

and then run `python join.py` to join them together into the flat files in `/data/flattened_files`

## Regressions

Each regression model variant is instantiated as a method in `regressions.R`. You can load up whatever
flattened data file you want and call the desired regression method to analyze it.

## Diagnostics

`nb_gof_tests.R` tests whether the negative-binomial specification actually fits, per
cause of death, on country fixed effects — comparing observed vs expected zero fractions
and running KS and Anderson-Darling tests. Results are written to `nb_gof_results.csv`
(`nb_fits` is the per-cause verdict). Requires `MASS`.

`countrySelectionSimulation.R` probes how sensitive the estimates are to which countries
enter the sample. Requires `fixest`, `ggplot2`, `viridis`, `patchwork`, and expects the
flattened CSV in the working directory.

## Data sources

All inputs are checked in under `data/` (30 MB total) — nothing needs re-downloading to
reproduce the analysis. For provenance:

| Path | Source |
|---|---|
| `data/mortality_data/IHME-GBD_2021_DATA-*.csv` | IHME Global Burden of Disease 2021, GBD Results Tool (https://vizhub.healthdata.org/gbd-results/) |
| `data/exposure_data/us_foreign_aid_funding.csv` | ForeignAssistance.gov complete country/sector dataset |
| `data/other_data/population.csv` | World Bank WDI total population |
| `data/other_data/incomes.csv` | World Bank income-group classification |

`make_gbd_mortality.py` and `make_usaid_disbursements.py` regenerate the derived tables
from the first two; `join.py` produces `data/flattened_data/`.
