# Generate a set of drug cohorts based on given concepts

Adds a new cohort table to the cdm reference with individuals who have
drug exposure records with the specified concepts. Cohort start and end
dates will be based on drug record start and end dates, respectively.
Records that overlap or have fewer days between them than the specified
gap era will be concatenated into a single cohort entry.

## Usage

``` r
generateDrugUtilisationCohortSet(
  cdm,
  name,
  conceptSet,
  gapEra = 1,
  subsetCohort = NULL,
  subsetCohortId = NULL,
  numberExposures = FALSE,
  daysPrescribed = FALSE
)
```

## Arguments

- cdm:

  A `cdm_reference` object.

- name:

  Name of the new cohort table, it must be a length 1 character vector.

- conceptSet:

  List of concepts to be included.

- gapEra:

  Number of days between two continuous exposures to be considered in
  the same era.

- subsetCohort:

  Cohort table to subset.

- subsetCohortId:

  Cohort definition IDs to use from `subsetCohort`.

- numberExposures:

  Whether to include 'number_exposures' (number of drug exposure records
  between indexDate and censorDate).

- daysPrescribed:

  Whether to include 'days_prescribed' (number of days prescribed used
  to create each era).

## Value

The function returns the cdm reference provided with the addition of the
new cohort table.

## Examples

``` r
# \donttest{
library(DrugUtilisation)
library(CodelistGenerator)
library(dplyr, warn.conflicts = FALSE)

cdm <- mockDrugUtilisation()

druglist <- getDrugIngredientCodes(cdm = cdm,
                                   name = c("acetaminophen", "metformin"),
                                   nameStyle = "{concept_name}")

cdm <- generateDrugUtilisationCohortSet(cdm = cdm,
                                        name = "drug_cohorts",
                                        conceptSet = druglist,
                                        gapEra = 30,
                                        numberExposures = TRUE,
                                        daysPrescribed = TRUE)
#> ℹ Subsetting drug_exposure table
#> ℹ Checking whether any record needs to be dropped.
#> ℹ Collapsing overlaping records.
#> ℹ Collapsing records with gapEra = 30 days.

cdm$drug_cohorts |>
  glimpse()
#> Rows: 8
#> Columns: 6
#> $ cohort_definition_id <int> 1, 1, 1, 2, 2, 2, 2, 2
#> $ subject_id           <int> 2, 8, 8, 1, 4, 8, 10, 10
#> $ cohort_start_date    <date> 2010-12-02, 2006-05-06, 1994-10-03, 2004-07-06, 2…
#> $ cohort_end_date      <date> 2012-08-07, 2009-02-08, 2005-03-18, 2008-09-08, 2…
#> $ number_exposures     <int> 1, 1, 1, 2, 1, 2, 1, 2
#> $ days_prescribed      <int> 615, 1010, 3820, 2862, 606, 9121, 171, 598
# }
```
