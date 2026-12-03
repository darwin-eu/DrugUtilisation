# Keep dose calculations deterministic: each tablet contains 500 mg.
mockDoseCdm <- function() {
  mockDrugUtilisation(
    drug_exposure = dplyr::tibble(
      drug_exposure_id = 1:5,
      person_id = c(1L, 1L, 1L, 2L, 2L),
      drug_concept_id = 1125360L,
      drug_exposure_start_date = as.Date(c(
        "2020-01-01", "2020-01-03", "2020-01-07", "2019-12-30", "2020-01-05"
      )),
      drug_exposure_end_date = as.Date(c(
        "2020-01-04", "2020-01-06", "2020-01-08", "2020-01-02", "2020-01-09"
      )),
      quantity = c(4, 4, 2, 4, 5)
    ),
    observation_period = dplyr::tibble(
      observation_period_id = 1:2,
      person_id = 1:2,
      observation_period_start_date = as.Date("2020-01-01"),
      observation_period_end_date = as.Date(c("2020-01-31", "2020-01-06"))
    ),
    dose_subset = dplyr::tibble(
      cohort_definition_id = 1:2,
      subject_id = 1:2,
      cohort_start_date = as.Date(c("2020-01-20", "2020-01-03")),
      cohort_end_date = as.Date(c("2020-01-21", "2020-01-04"))
    )
  ) |>
    copyCdm()
}

doseCodes <- function() list(acetaminophen = 1125360L)
doseRanges <- function() list(low = c(0, 1000), high = c(1000, Inf))

test_that("dose cohorts sum overlapping doses and merge adjacent range entries", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))

  cdm <- generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges())
  expect_s3_class(cdm, "cdm_reference")
  expect_s3_class(cdm$dose, "cohort_table")
  expect_equal(collectCohort(cdm$dose), dplyr::tibble(
    cohort_definition_id = c(1L, 1L, 1L, 1L, 2L),
    subject_id = c(1L, 1L, 2L, 2L, 1L),
    cohort_start_date = as.Date(c(
      "2020-01-01", "2020-01-05", "2020-01-01", "2020-01-05", "2020-01-03"
    )),
    cohort_end_date = as.Date(c(
      "2020-01-02", "2020-01-08", "2020-01-02", "2020-01-06", "2020-01-04"
    ))
  ))
  set <- settings(cdm$dose)
  expect_equal(set$cohort_name, c("acetaminophen_low_milligram", "acetaminophen_high_milligram"))
  expect_equal(set$concept_set, rep("acetaminophen", 2))
  expect_equal(set$dose_range, c("low", "high"))
  expect_equal(set$dose_unit, rep("milligram", 2))
  expect_equal(cohortCount(cdm$dose)$number_subjects, c(2, 1))
  expect_equal(unclass(cohortCodelist(cdm$dose)), doseCodes())
  codelist <- attr(cdm$dose, "cohort_codelist") |> dplyr::collect() |>
    dplyr::arrange(.data$cohort_definition_id)
  expect_equal(codelist$concept_id, rep(1125360L, 2))
  expect_equal(codelist$codelist_name, rep("acetaminophen", 2))
  expect_equal(colnames(cdm$dose), omopgenerics::cohortColumns("cohort"))
})

test_that("doseCohort returns the same cohort table as generateDoseCohortSet", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  cdm <- generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges(), ingredient = 1125315)
  cohort <- doseCohort(cdm, doseCodes(), "direct_dose", doseRanges(), ingredient = 1125315)
  expect_s3_class(cohort, "cohort_table")
  expect_equal(collectCohort(cohort), collectCohort(cdm$dose))
  expect_equal(settings(cohort), settings(cdm$dose))
})

test_that("dose cohorts support multiple concept sets and custom names", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  codes <- list(first = 1125360L, second = 1125360L)
  cdm <- generateDoseCohortSet(
    cdm, codes, "dose", doseRanges(), ingredient = 1125315,
    nameStyle = "{dose_range}_{concept_set}"
  )
  expect_equal(settings(cdm$dose)$cohort_name, c("low_first", "high_first", "low_second", "high_second"))
  expect_equal(nrow(collectCohort(cdm$dose)), 10L)
  expect_error(generateDoseCohortSet(
    cdm, codes, "invalid_style", doseRanges(), nameStyle = "{dose_range}"
  ), "concept_set")
  expect_error(generateDoseCohortSet(
    cdm, codes, "invalid_style", doseRanges(), nameStyle = "{concept_set}"
  ), "dose_range")
})

test_that("subsetting selects cohort members without clipping their exposure dates", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  for (id in list(1L, "cohort_1")) {
    # Use actual cohort names so this also exercises character ID selection.
    if (is.character(id)) id <- settings(cdm$dose_subset)$cohort_name[1]
    nm <- if (is.character(id)) "subset_by_name" else "subset_by_id"
    cdm <- generateDoseCohortSet(
      cdm, doseCodes(), nm, doseRanges(),
      subsetCohort = "dose_subset", subsetCohortId = id
    )
    expect_equal(unique(collectCohort(cdm[[nm]])$subject_id), 1L)
    expect_equal(min(collectCohort(cdm[[nm]])$cohort_start_date), as.Date("2020-01-01"))
  }
  cohort <- doseCohort(
    cdm, doseCodes(), "second_dose", doseRanges(),
    subsetCohort = "dose_subset", subsetCohortId = 2L
  )
  expect_equal(unique(collectCohort(cohort)$subject_id), 2L)
  cdm <- generateDoseCohortSet(
    cdm, doseCodes(), "all_dose", doseRanges(), subsetCohort = "dose_subset"
  )
  expect_equal(sort(unique(collectCohort(cdm$all_dose)$subject_id)), 1:2)
  expect_error(generateDoseCohortSet(
    cdm, doseCodes(), "invalid_subset", doseRanges(), subsetCohort = "person"
  ))
  expect_error(generateDoseCohortSet(
    cdm, doseCodes(), "invalid_subset", doseRanges(),
    subsetCohort = "dose_subset", subsetCohortId = 99L
  ), "not defined")
})

test_that("empty inputs and non-matching doses produce empty cohort tables", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  for (args in list(
    list(conceptSet = list(), doseRange = doseRanges()),
    list(conceptSet = doseCodes(), doseRange = list()),
    list(conceptSet = list(), doseRange = list()),
    list(conceptSet = doseCodes(), doseRange = list(high = c(2000, Inf))),
    list(conceptSet = list(metformin = 1503327L), doseRange = doseRanges())
  )) {
    result <- do.call(generateDoseCohortSet, c(list(cdm = cdm, name = "empty_dose"), args))
    expect_s3_class(result$empty_dose, "cohort_table")
    expect_equal(nrow(collectCohort(result$empty_dose)), 0L)
    cohort <- do.call(doseCohort, c(list(cdm = cdm, name = "empty_direct"), args))
    expect_s3_class(cohort, "cohort_table")
    expect_equal(nrow(collectCohort(cohort)), 0L)
  }
})

test_that("dose cohort arguments are validated", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  expect_error(generateDoseCohortSet(NULL, doseCodes(), "dose", doseRanges()))
  expect_error(generateDoseCohortSet(cdm, "invalid", "dose", doseRanges()))
  expect_error(generateDoseCohortSet(cdm, doseCodes(), c("a", "b"), doseRanges()))
  expect_error(generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges(), nameStyle = NA_character_))
  expect_error(generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges(), subsetCohort = 1))
  expect_error(generateDoseCohortSet(cdm, doseCodes(), "dose", list(bad = c(1, 1))), "numeric intervals")
})

test_that("dose ranges validate numeric intervals and retain their names", {
  skip_on_cran()
  expect_identical(validateDoseRange(list()), list())
  expect_identical(validateDoseRange(list(a = c(0L, 1L))), list(a = c(0, 1)))
  expect_identical(validateDoseRange(list(all = c(-Inf, Inf))), list(all = c(-Inf, Inf)))
  for (bad in list(list(a = 1), list(a = 1:3), list(a = c("0", "1")),
                   list(a = c(1, 1)), list(a = c(2, 1)), list(a = c(NA, 1)),
                   list(a = c(NaN, 1)))) {
    expect_error(validateDoseRange(bad), "numeric intervals")
  }
  expect_error(validateDoseRange(c(0, 1)))
  expect_error(validateDoseRange(list(c(0, 1))))
})

test_that("ingredients can be inferred or supplied per concept set", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  codes <- list(acetaminophen = 1125360L, metformin = 1503327L)
  expected <- list(acetaminophen = 1125315L, metformin = 1503297L)
  expect_equal(unclass(validateIngredient(NULL, codes, cdm)), expected)
  expect_identical(validateIngredient(c(1125315, 1503297), codes, cdm), expected)
  expect_identical(validateIngredient(expected, codes, cdm), expected)
  expect_identical(validateIngredient(rev(expected), codes, cdm), expected)
  expect_identical(validateIngredient(1125315, list(a = 1125360L, b = 43135274L), cdm), list(a = 1125315L, b = 1125315L))
  expect_error(validateIngredient("acetaminophen", codes, cdm))
  expect_error(validateIngredient(list(acetaminophen = 1125315), codes, cdm))
  expect_error(validateIngredient(list(wrong = 1125315, metformin = 1503297), codes, cdm))
})

test_that("a single missing, ambiguous or invalid ingredient is rejected", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  expect_error(validateIngredient(NULL, list(mixed = c(1125360L, 1503327L)), cdm), "Unable to determine")
  expect_error(validateIngredient(NULL, list(unknown = 8576L), cdm), "Unable to determine")
  for (ingredient in list(list(acetaminophen = numeric()),
                          list(acetaminophen = c(1125315, 1503297)))) {
    expect_error(validateIngredient(ingredient, doseCodes(), cdm), "Only 1 ingredient")
  }
  expect_error(validateIngredient(1125360, doseCodes(), cdm), "Standard OMOP")
  expect_error(validateIngredient(999999, doseCodes(), cdm), "Standard OMOP")
})

test_that("records handle missing end dates, invalid dates and observation periods", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  exposure <- cdm$drug_exposure |> dplyr::collect() |> dplyr::slice(rep(1, 4)) |>
    dplyr::mutate(
      drug_exposure_id = 1:4,
      drug_exposure_start_date = as.Date(c("2020-01-10", "2020-01-12", "2020-02-01", "2019-12-30")),
      drug_exposure_end_date = as.Date(c(NA, "2020-01-11", "2020-02-02", "2020-01-02")),
      quantity = 1
    )
  cdm <- omopgenerics::insertTable(cdm, "drug_exposure", exposure)
  records <- getRecords(cdm, omopgenerics::newCodelist(doseCodes()), "records", NULL, NULL) |>
    dplyr::collect() |> dplyr::arrange(.data$drug_exposure_start_date)
  expect_equal(nrow(records), 2L)
  expect_equal(records$days_exposed, c(4, 1))
  expect_equal(records$drug_exposure_end_date, as.Date(c("2020-01-02", "2020-01-10")))
  cdm <- generateDoseCohortSet(cdm, doseCodes(), "dose", list(all = c(0, Inf)))
  expect_equal(collectCohort(cdm$dose)$cohort_start_date, as.Date(c("2020-01-01", "2020-01-10")))
})

test_that("dose units are identified from amount and numerator strengths", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  codes <- omopgenerics::newCodelist(list(amount = 1125360L, numerator = 2905077L, insulin = 1516978L))
  units <- getDoseUnits(codes, cdm)
  expect_equal(units$amount, "milligram")
  expect_equal(units$numerator, "milligram")
  expect_length(units$insulin, 1L)
  expect_false(is.na(units$insulin))
})

test_that("dose eras sum concurrent records and keep independent groups separate", {
  skip_on_cran()
  records <- dplyr::tibble(
    person_id = c(1L, 1L, 1L, 1L, 1L, 2L),
    observation_period_id = c(1L, 1L, 1L, 2L, 1L, 3L),
    concept_set = c("a", "a", "a", "a", "b", "a"),
    dose_unit = "milligram",
    drug_exposure_start_date = as.Date("2020-01-01") + c(0, 2, 8, 0, 0, 0),
    drug_exposure_end_date = as.Date("2020-01-01") + c(3, 5, 9, 1, 1, 1),
    daily_dose = c(500, 500, NA, 100, 200, 300)
  )
  result <- groupDoseEras(records)
  a <- result |> dplyr::filter(.data$person_id == 1L, .data$observation_period_id == 1L, .data$concept_set == "a")
  expect_equal(a$daily_dose, c(500, 1000, 500))
  expect_equal(a$drug_exposure_start_date, as.Date("2020-01-01") + c(0, 2, 4))
  expect_equal(a$drug_exposure_end_date, as.Date("2020-01-01") + c(1, 3, 5))
  expect_equal(sort(result$daily_dose), c(100, 200, 300, 500, 500, 1000))
  records$daily_dose <- 0
  expect_equal(nrow(groupDoseEras(records)), 0L)
})

test_that("dose range boundaries are lower inclusive and upper exclusive", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  cdm <- omopgenerics::insertTable(cdm, "range_records", dplyr::tibble(
    id = 1:6, daily_dose = c(0, 500, 999, 1000, 2000, NA_real_)
  ))
  result <- addDoseRange(cdm$range_records, doseRanges(), "assigned") |>
    dplyr::collect() |> dplyr::arrange(.data$id)
  expect_equal(result$id, 1:5)
  expect_equal(result$dose_range, c("low", "low", "low", "high", "high"))
  expect_equal(colnames(result), c("id", "dose_range"))
  overlap <- addDoseRange(cdm$range_records, list(a = c(0, 1000), b = c(500, 2000)), "overlap") |>
    dplyr::filter(.data$id == 2) |> dplyr::collect()
  expect_setequal(overlap$dose_range, c("a", "b"))
})

test_that("adjacent eras merge within each person, cohort and observation period", {
  skip_on_cran()
  cohort <- dplyr::tibble(
    cohort_definition_id = c(1L, 1L, 1L, 1L, 2L, 1L),
    subject_id = c(1L, 1L, 1L, 1L, 1L, 2L),
    observation_period_id = c(1L, 1L, 1L, 2L, 1L, 3L),
    cohort_start_date = as.Date("2020-01-01") + c(0, 2, 5, 7, 2, 2),
    cohort_end_date = as.Date("2020-01-01") + c(1, 3, 6, 8, 3, 3)
  )
  class(cohort) <- c("cdm_table", class(cohort))
  result <- erafyNext(cohort[c(4, 3, 2, 6, 5, 1), ])
  first <- result |> dplyr::filter(.data$cohort_definition_id == 1L, .data$subject_id == 1L, .data$observation_period_id == 1L)
  expect_equal(nrow(result), 5L)
  expect_equal(first$cohort_start_date, as.Date("2020-01-01") + c(0, 5))
  expect_equal(first$cohort_end_date, as.Date("2020-01-01") + c(3, 6))
})

test_that("common ingredients respect proportions and retain empty concept sets", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  codes <- list(mixed = c(1125360L, 43135274L, 1503327L), pure = 1125360L, unknown = 8576L)
  all <- getCommonIngredient(codes, cdm, proportion = 0)
  expect_s3_class(all, "codelist")
  expect_setequal(all$mixed, c(1125315L, 1503297L))
  expect_identical(all$pure, 1125315L)
  expect_identical(all$unknown, integer())
  majority <- getCommonIngredient(codes, cdm, proportion = 2 / 3)
  expect_identical(majority$mixed, 1125315L)
  unanimous <- getCommonIngredient(codes, cdm, proportion = 1)
  expect_identical(unanimous$mixed, integer())
  expect_identical(unanimous$pure, 1125315L)
  expect_length(getCommonIngredient(list(), cdm, proportion = 1), 0L)
  for (bad in list(-0.1, 1.1, NA_real_, c(0, 1), "0.5")) {
    expect_error(getCommonIngredient(codes, cdm, proportion = bad))
  }
  expect_error(getCommonIngredient(codes, NULL, proportion = 1))
  expect_error(getCommonIngredient("invalid", cdm, proportion = 1))
})

test_that("dose cohorts do not join eras across observation periods", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  cdm <- omopgenerics::insertTable(cdm, "observation_period", dplyr::tibble(
    observation_period_id = c(1L, 3L, 2L), person_id = c(1L, 1L, 2L),
    observation_period_start_date = as.Date(c("2020-01-01", "2020-01-05", "2020-01-01")),
    observation_period_end_date = as.Date(c("2020-01-02", "2020-01-08", "2020-01-06")),
    period_type_concept_id = 44814724L
  ))
  cdm <- generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges())
  person <- collectCohort(cdm$dose) |> dplyr::filter(.data$subject_id == 1L)
  expect_equal(person$cohort_definition_id, c(1L, 1L))
  expect_equal(person$cohort_start_date, as.Date(c("2020-01-01", "2020-01-05")))
  expect_equal(person$cohort_end_date, as.Date(c("2020-01-02", "2020-01-08")))
})

test_that("unusable quantities do not contribute to daily doses", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  cdm <- generateDoseCohortSet(cdm, doseCodes(), "original_dose", doseRanges())
  exposure <- cdm$drug_exposure |> dplyr::collect()
  extra <- exposure |> dplyr::slice(rep(1, 3)) |>
    dplyr::mutate(drug_exposure_id = 6:8, quantity = c(0, -1, NA_real_))
  cdm <- omopgenerics::insertTable(cdm, "drug_exposure", dplyr::bind_rows(exposure, extra))
  cdm <- generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges())
  expect_equal(collectCohort(cdm$dose), collectCohort(cdm$original_dose))
})

test_that("dose cohort units follow the standardised daily dose calculation", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  strength <- cdm$drug_strength |> dplyr::collect() |>
    dplyr::mutate(
      amount_value = dplyr::if_else(.data$drug_concept_id == 1125360L, 500000, .data$amount_value),
      amount_unit_concept_id = dplyr::if_else(.data$drug_concept_id == 1125360L, 9655L, .data$amount_unit_concept_id)
    )
  cdm <- omopgenerics::insertTable(cdm, "drug_strength", strength)
  expect_equal(getDoseUnits(omopgenerics::newCodelist(doseCodes()), cdm)$acetaminophen, "milligram")
  cdm <- generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges())
  expect_equal(settings(cdm$dose)$dose_unit, rep("milligram", 2))
  expect_equal(collectCohort(cdm$dose, 2L)$cohort_start_date, as.Date("2020-01-03"))
})

test_that("multiple dose units require distinct cohort names", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  strength <- cdm$drug_strength |> dplyr::collect() |>
    dplyr::mutate(amount_unit_concept_id = dplyr::if_else(
      .data$drug_concept_id == 43135274L, 8718L, .data$amount_unit_concept_id
    ))
  cdm <- omopgenerics::insertTable(cdm, "drug_strength", strength)
  codes <- list(acetaminophen = c(1125360L, 43135274L))
  expect_error(generateDoseCohortSet(
    cdm, codes, "dose", doseRanges(), nameStyle = "{concept_set}_{dose_range}"
  ), "dose_unit")
  cdm <- generateDoseCohortSet(cdm, codes, "dose", doseRanges())
  expect_equal(nrow(settings(cdm$dose)), 4L)
  expect_setequal(settings(cdm$dose)$dose_unit, c("milligram", "international unit"))
  expect_equal(length(unique(settings(cdm$dose)$cohort_name)), 4L)
})

test_that("common ingredient lookup handles shared ancestors and standard concepts", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  ancestors <- cdm$concept_ancestor |> dplyr::collect() |>
    dplyr::bind_rows(dplyr::tibble(
      ancestor_concept_id = 1503297L, descendant_concept_id = 1125360L,
      min_levels_of_separation = 1L, max_levels_of_separation = 1L
    ))
  cdm <- omopgenerics::insertTable(cdm, "concept_ancestor", ancestors)
  expect_setequal(getCommonIngredient(doseCodes(), cdm, 1)$acetaminophen, c(1125315L, 1503297L))
  expect_error(validateIngredient(NULL, doseCodes(), cdm), "Unable to determine")
  concept <- cdm$concept |> dplyr::collect() |>
    dplyr::mutate(standard_concept = dplyr::if_else(.data$concept_id == 1503297L, NA_character_, .data$standard_concept))
  cdm <- omopgenerics::insertTable(cdm, "concept", concept)
  expect_identical(getCommonIngredient(doseCodes(), cdm, 1)$acetaminophen, 1125315L)
  expect_error(validateIngredient(1503297, doseCodes(), cdm), "Standard OMOP")
})

test_that("temporary dose tables are removed after cohort creation", {
  skip_on_cran()
  cdm <- mockDoseCdm()
  on.exit(dropCreatedTables(cdm))
  initial <- omopgenerics::listSourceTables(cdm)
  getCommonIngredient(doseCodes(), cdm, 1)
  expect_setequal(omopgenerics::listSourceTables(cdm), initial)
  getDoseUnits(omopgenerics::newCodelist(doseCodes()), cdm)
  expect_setequal(omopgenerics::listSourceTables(cdm), initial)
  cdm <- generateDoseCohortSet(cdm, doseCodes(), "dose", doseRanges())
  final <- omopgenerics::listSourceTables(cdm)
  # Local sources do not expose tables through listSourceTables().
  if (dbToTest != "local") {
    expect_setequal(setdiff(final, initial), c("dose", "dose_attrition", "dose_codelist", "dose_set"))
  }
})
