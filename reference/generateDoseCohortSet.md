# Generate a set of drug cohorts based on daily dose

Creates cohorts from drug exposure records with the specified concepts
and daily dose ranges. Daily doses are calculated using drug strength,
quantity and exposure duration, and doses from overlapping records are
added together. A cohort is defined for each combination of concept set,
dose range and dose unit. Cohort dates are restricted to observation
periods.

## Usage

``` r
generateDoseCohortSet(
  cdm,
  conceptSet,
  name,
  doseRange,
  ingredient = NULL,
  nameStyle = "{concept_set}_{dose_range}_{dose_unit}",
  subsetCohort = NULL,
  subsetCohortId = NULL
)

doseCohort(
  cdm,
  conceptSet,
  name,
  doseRange,
  ingredient = NULL,
  nameStyle = "{concept_set}_{dose_range}_{dose_unit}",
  subsetCohort = NULL,
  subsetCohortId = NULL
)
```

## Arguments

- cdm:

  A `cdm_reference` object.

- conceptSet:

  List of concepts to be included.

- name:

  Name of the new cohort table, it must be a length 1 character vector.

- doseRange:

  Named list of numeric vectors of length two giving the lower and upper
  daily dose limits. The lower limit is included and the upper limit is
  excluded, for example, `list(low = c(0, 1000), high = c(1000, Inf))`.
  Limits must use the units of the calculated daily dose.

- ingredient:

  Ingredient OMOP concept ID used to calculate daily dose. Supply a
  single numeric ID for all concept sets, a numeric vector with one ID
  per concept set, or a named list with one ID per concept set. If
  `NULL`, an ingredient is inferred for each concept set using
  [`getCommonIngredient()`](https://darwin-eu.github.io/DrugUtilisation/reference/getCommonIngredient.md)
  with `proportion = 0.85`.

- nameStyle:

  Character string specifying cohort names. The placeholders
  `{concept_set}`, `{dose_range}` and `{dose_unit}` refer to the concept
  set name, dose range name and dose unit, respectively.

- subsetCohort:

  Name of a cohort table in `cdm` used to restrict drug exposure records
  to individuals in that table. If `NULL`, no restriction is applied.
  Only membership is used; exposure dates are not restricted to the
  subset cohort dates.

- subsetCohortId:

  Cohort definition IDs in `subsetCohort` to include. If `NULL`, all
  cohort definition IDs are included.

## Value

`generateDoseCohortSet()` returns the cdm reference with the new cohort
table added. `doseCohort()` returns the new `cohort_table` object.

## Examples

``` r
# \donttest{
library(DrugUtilisation)
library(CodelistGenerator)

cdm <- mockDrugUtilisation()

druglist <- getDrugIngredientCodes(
  cdm = cdm,
  name = "acetaminophen",
  nameStyle = "{concept_name}"
)

# Acetaminophen daily doses in this mock database are in milligrams.
doseRanges <- list(low = c(0, 1000), high = c(1000, Inf))

cdm <- generateDoseCohortSet(
  cdm = cdm,
  conceptSet = druglist,
  name = "dose_cohorts",
  doseRange = doseRanges
)
#> ℹ Ingredient determined from conceptSet:
#> • `acetaminophen`: acetaminophen (1125315)
#> ℹ Subsetting drug_exposure table

cdm$dose_cohorts
#> # A tibble: 7 × 4
#>   cohort_definition_id subject_id cohort_start_date cohort_end_date
#>                  <int>      <int> <date>            <date>         
#> 1                    1          2 1976-07-24        1987-10-01     
#> 2                    1          6 2021-03-02        2021-03-31     
#> 3                    1          7 2008-01-26        2009-11-07     
#> 4                    2          1 2021-06-15        2021-07-02     
#> 5                    2          4 2019-04-15        2019-05-16     
#> 6                    2          9 2019-09-29        2019-10-17     
#> 7                    2         10 2022-06-15        2022-06-15     

# Return the cohort table directly.
cohort <- doseCohort(
  cdm = cdm,
  conceptSet = druglist,
  name = "acetaminophen_dose",
  doseRange = doseRanges,
  ingredient = 1125315
)
#> ℹ Subsetting drug_exposure table

cohort
#> # A tibble: 7 × 4
#>   cohort_definition_id subject_id cohort_start_date cohort_end_date
#>                  <int>      <int> <date>            <date>         
#> 1                    1          2 1976-07-24        1987-10-01     
#> 2                    1          6 2021-03-02        2021-03-31     
#> 3                    1          7 2008-01-26        2009-11-07     
#> 4                    2          1 2021-06-15        2021-07-02     
#> 5                    2          4 2019-04-15        2019-05-16     
#> 6                    2          9 2019-09-29        2019-10-17     
#> 7                    2         10 2022-06-15        2022-06-15     
# }
```
