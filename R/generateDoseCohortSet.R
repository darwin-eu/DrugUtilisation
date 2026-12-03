
#' Generate a set of drug cohorts based on daily dose
#'
#' @description
#' Creates cohorts from drug exposure records with the specified concepts and
#' daily dose ranges. Daily doses are calculated using drug strength, quantity
#' and exposure duration, and doses from overlapping records are added together.
#' A cohort is defined for each combination of concept set, dose range and dose
#' unit. Cohort dates are restricted to observation periods.
#'
#' @inheritParams cdmDoc
#' @inheritParams conceptSetDoc
#' @inheritParams newNameDoc
#' @param doseRange Named list of numeric vectors of length two giving the lower
#' and upper daily dose limits. The lower limit is included and the upper limit
#' is excluded, for example, `list(low = c(0, 1000), high = c(1000, Inf))`.
#' Limits must use the units of the calculated daily dose.
#' @param ingredient Ingredient OMOP concept ID used to calculate daily dose.
#' Supply a single numeric ID for all concept sets, a numeric vector with one ID
#' per concept set, or a named list with one ID per concept set. If `NULL`, an
#' ingredient is inferred for each concept set using `getCommonIngredient()`
#' with `proportion = 0.85`.
#' @param nameStyle Character string specifying cohort names. The placeholders
#' `{concept_set}`, `{dose_range}` and `{dose_unit}` refer to the concept
#' set name, dose range name and dose unit, respectively.
#' @param subsetCohort Name of a cohort table in `cdm` used to restrict drug
#' exposure records to individuals in that table. If `NULL`, no restriction is
#' applied. Only membership is used; exposure dates are not restricted to the
#' subset cohort dates.
#' @param subsetCohortId Cohort definition IDs in `subsetCohort` to include. If
#' `NULL`, all cohort definition IDs are included.
#'
#' @return `generateDoseCohortSet()` returns the cdm reference with the new cohort
#' table added. `doseCohort()` returns the new `cohort_table` object.
#'
#' @export
#'
#' @examples
#' \donttest{
#' library(DrugUtilisation)
#' library(CodelistGenerator)
#'
#' cdm <- mockDrugUtilisation()
#'
#' druglist <- getDrugIngredientCodes(
#'   cdm = cdm,
#'   name = "acetaminophen",
#'   nameStyle = "{concept_name}"
#' )
#'
#' # Acetaminophen daily doses in this mock database are in milligrams.
#' doseRanges <- list(low = c(0, 1000), high = c(1000, Inf))
#'
#' cdm <- generateDoseCohortSet(
#'   cdm = cdm,
#'   conceptSet = druglist,
#'   name = "dose_cohorts",
#'   doseRange = doseRanges
#' )
#'
#' cdm$dose_cohorts
#'
#' # Return the cohort table directly.
#' cohort <- doseCohort(
#'   cdm = cdm,
#'   conceptSet = druglist,
#'   name = "acetaminophen_dose",
#'   doseRange = doseRanges,
#'   ingredient = 1125315
#' )
#'
#' cohort
#' }
#'
generateDoseCohortSet <- function(cdm,
                                  conceptSet,
                                  name,
                                  doseRange,
                                  ingredient = NULL,
                                  nameStyle = "{concept_set}_{dose_range}_{dose_unit}",
                                  subsetCohort = NULL,
                                  subsetCohortId = NULL) {
  .generateDoseCohortSet(
    cdm = cdm,
    conceptSet = conceptSet,
    name = name,
    doseRange = doseRange,
    ingredient = ingredient,
    nameStyle = nameStyle,
    subsetCohort = subsetCohort,
    subsetCohortId = {{subsetCohortId}}
  )
}

#' @rdname generateDoseCohortSet
#' @export
doseCohort <- function(cdm,
                       conceptSet,
                       name,
                       doseRange,
                       ingredient = NULL,
                       nameStyle = "{concept_set}_{dose_range}_{dose_unit}",
                       subsetCohort = NULL,
                       subsetCohortId = NULL) {
  cdm <- .generateDoseCohortSet(
    cdm = cdm,
    conceptSet = conceptSet,
    name = name,
    doseRange = doseRange,
    ingredient = ingredient,
    nameStyle = nameStyle,
    subsetCohort = subsetCohort,
    subsetCohortId = {{subsetCohortId}}
  )

  return(cdm[[name]])
}

.generateDoseCohortSet <- function(cdm,
                                   conceptSet,
                                   name,
                                   doseRange,
                                   ingredient,
                                   nameStyle,
                                   subsetCohort,
                                   subsetCohortId,
                                   call = parent.frame()) {
  # check input
  cdm <- omopgenerics::validateCdmArgument(cdm = cdm, call = call)
  conceptSet <- omopgenerics::validateConceptSetArgument(conceptSet = conceptSet, cdm = cdm, call = call)
  name <- omopgenerics::validateNameArgument(name = name, cdm = cdm, validation = "warning", call = call)
  doseRange <- validateDoseRange(doseRange = doseRange, call = call)
  omopgenerics::assertCharacter(subsetCohort, length = 1, null = TRUE, call = call)
  if (!is.null(subsetCohort)) {
    validateCohort(cdm[[subsetCohort]])
    subsetCohortId <- omopgenerics::validateCohortIdArgument({{subsetCohortId}}, cdm[[subsetCohort]], call = call)
  }

  # return empty cohort
  if (length(doseRange) == 0 | length(conceptSet) == 0) {
    if (length(doseRange) == 0) {
      if (length(conceptSet) == 0) {
        cli::cli_inform(c("!" = "`doseRange` and `conceptSet` are empty returning an empty cohort."))
      } else {
        cli::cli_inform(c("!" = "`doseRange` is empty returning an empty cohort."))
      }
    } else {
      cli::cli_inform(c("!" = "`conceptSet` is empty returning an empty cohort."))
    }
    cdm <- omopgenerics::emptyCohortTable(cdm = cdm, name = name)
    return(cdm)
  }

  doseUnit <- getDoseUnits(conceptSet, cdm)
  if (any(lengths(doseUnit) > 1)) {
    du <- unique(unlist(doseUnit))
  } else {
    du <- "unique"
  }
  nameStyle <- omopgenerics::validateNameStyle(
    nameStyle = nameStyle,
    conceptSet = names(conceptSet),
    doseRange = names(doseRange),
    doseUnit = du,
    call = call
  )

  # find ingredient
  ingredient <- validateIngredient(ingredient = ingredient, conceptSet = conceptSet, cdm = cdm)

  # prepare cohortSet
  cohortSet <- tidyr::expand_grid(
    concept_set = names(conceptSet), dose_range = names(doseRange)
  ) |>
    dplyr::inner_join(
      doseUnit |>
        purrr::imap(\(x, nm) dplyr::tibble(dose_unit = x)) |>
        dplyr::bind_rows(.id = "concept_set"),
      by = "concept_set",
      relationship = "many-to-many"
    ) |>
    dplyr::mutate(
      cohort_definition_id = as.integer(dplyr::row_number()),
      cohort_name = omopgenerics::toSnakeCase(glue::glue(
        nameStyle,
        concept_set = .data$concept_set,
        dose_range = .data$dose_range,
        dose_unit = .data$dose_unit
      ))
    )

  # cohort codelist
  cohortCodelistAttr <- cohortSet |>
    dplyr::select("cohort_definition_id", "codelist_name" = "concept_set") |>
    dplyr::inner_join(
      dplyr::as_tibble(conceptSet),
      by = "codelist_name",
      relationship = "many-to-many"
    ) |>
    dplyr::mutate("codelist_type" = "index event")

  # subset conceptSet
  records <- getRecords(cdm, conceptSet, name, subsetCohort, subsetCohortId)

  # add dose
  records <- names(conceptSet) |>
    purrr::map(\(nm) {
      records |>
        dplyr::filter(.data$codelist_name == .env$nm) |>
        dplyr::inner_join(
          drugStrengthPattern(cdm = cdm, ingredientConceptId = ingredient[[nm]]),
          by = "drug_concept_id"
        ) |>
        standardUnits() |>
        applyFormula() |>
        dplyr::select(
          "person_id", "drug_exposure_start_date", "drug_exposure_end_date",
          "concept_set" = "codelist_name", "observation_period_id",
          "daily_dose", "dose_unit" = "unit"
        ) |>
        dplyr::filter(!is.na(.data$daily_dose))
    }) |>
    purrr::reduce(dplyr::union_all) |>
    dplyr::compute(name = name)

  # split into eras
  records <- records |>
    groupDoseEras() |>
    dplyr::compute(name = name)

  # add dose range
  records <- addDoseRange(records, doseRange, name)

  # add cohort definition id
  nm <- omopgenerics::uniqueTableName()
  cdm <- omopgenerics::insertTable(cdm = cdm, name = nm, table = cohortSet)
  cdm[[name]] <- records |>
    dplyr::inner_join(
      cdm[[nm]] |>
        dplyr::select(
          "cohort_definition_id", "concept_set", "dose_range", "dose_unit"
        ),
      by = c("concept_set", "dose_range", "dose_unit")
    ) |>
    dplyr::select(
      "cohort_definition_id",
      subject_id = "person_id",
      cohort_start_date = "drug_exposure_start_date",
      cohort_end_date = "drug_exposure_end_date",
      "observation_period_id"
    )

  # merge into eras
  cdm[[name]] <- cdm[[name]] |>
    erafyNext() |>
    dplyr::compute(name = name)
  cdm <- omopgenerics::dropSourceTable(cdm = cdm, name = nm)

  # trim observation period
  cdm[[name]] <- cdm[[name]] |>
    dplyr::inner_join(
      cdm$observation_period |>
        dplyr::select(
          "observation_period_id",
          "observation_period_start_date",
          "observation_period_end_date"
        ),
      by = "observation_period_id"
    ) |>
    dplyr::mutate(
      cohort_start_date = dplyr::if_else(
        .data$cohort_start_date <= .data$observation_period_start_date,
        .data$observation_period_start_date,
        .data$cohort_start_date
      ),
      cohort_end_date = dplyr::if_else(
        .data$cohort_end_date <= .data$observation_period_end_date,
        .data$cohort_end_date,
        .data$observation_period_end_date
      )
    ) |>
    dplyr::filter(.data$cohort_start_date <= .data$cohort_end_date) |>
    dplyr::select(
      "cohort_definition_id", "subject_id", "cohort_start_date",
      "cohort_end_date"
    ) |>
    dplyr::compute(name = name)

  # add attributes
  cdm[[name]] <- cdm[[name]] |>
    omopgenerics::newCohortTable(
      cohortSetRef = cohortSet,
      cohortAttritionRef = NULL,
      cohortCodelistRef = cohortCodelistAttr
    )

  return(cdm)
}
validateDoseRange <- function(doseRange, call = parent.frame()) {
  if (length(doseRange) == 0) return(doseRange)
  omopgenerics::assertList(doseRange, named = TRUE, call = call)
  err <- "`doseRange` must be numeric intervals for dose: [min, max)."
  # check length
  if (any(lengths(doseRange) != 2)) {
    cli::cli_abort(c(x = err), call = call)
  }
  # check numeric
  if (any(!purrr::map_lgl(doseRange, is.numeric))) {
    cli::cli_abort(c(x = err), call = call)
  }
  # cast to make sure they are not integers
  doseRange <- purrr::map(doseRange, as.numeric)
  # min <= max
  if (any(!purrr::map_lgl(doseRange, \(x) !anyNA(x) && x[1] < x[2]))) {
    cli::cli_abort(c(x = err), call = call)
  }
  return(doseRange)
}
validateIngredient <- function(ingredient, conceptSet, cdm, call = parent.frame()) {
  if (is.null(ingredient)) {
    # try to find an ingredient
    ingredient <- getCommonIngredient(conceptSet, cdm, 0.85)
    not1 <- ingredient |>
      purrr::keep(\(x) length(x) != 1) |>
      names()
    if (length(not1) > 0) {
      cli::cli_abort(c(x = "Unable to determine `ingredient` from concepts {.pkg {not1}}. Please provide an `ingredient` to calculate dose."), call = call)
    } else {
      ingredientNames <- cdm$concept |>
        dplyr::filter(.data$concept_id %in% !!unlist(ingredient)) |>
        dplyr::select("concept_id", "concept_name") |>
        dplyr::collect()
      ingredientNames <- ingredient |>
        purrr::imap_chr(\(x, nm) {
          id <- ingredientNames |>
            dplyr::filter(.data$concept_id == .env$x)
          paste0("`", nm, "`: ", id$concept_name, " (", id$concept_id, ")")
        })
      names(ingredientNames) <- rep("*", length(ingredientNames))
      cli::cli_inform(c(i = "Ingredient determined from conceptSet:", ingredientNames))
    }
  } else {
    if (is.numeric(ingredient)) {
      if (length(ingredient) == 1) {
        ingredient <- rep(ingredient, length(conceptSet))
      }
      ingredient <- as.list(ingredient)
      if (is.null(names(ingredient))) {
        names(ingredient) <- names(conceptSet)
      }
    }
    omopgenerics::assertList(ingredient, length = length(conceptSet), named = TRUE, call = call)
    if (!setequal(names(ingredient), names(conceptSet))) {
      cli::cli_abort("`ingredient` must have the same names as `conceptSet`.", call = call)
    }
    ingredient <- ingredient[names(conceptSet)]
    purrr::walk(ingredient, \(x) omopgenerics::assertNumeric(x, integerish = TRUE, call = call))
    ingredient <- ingredient |>
      purrr::map(\(x) as.integer(x))
    not1 <- ingredient |>
      purrr::keep(\(x) length(x) != 1) |>
      names()
    if (length(not1) > 0) {
      cli::cli_abort(c(
        x = "Only 1 ingredient should be provided.",
        i = "Concepts {.pkg {not1}} have 0 or more than one ingredient"
      ), call = call)
    }
    ingredients <- cdm$concept |>
      dplyr::filter(
        .data$concept_class_id == "Ingredient",
        .data$standard_concept == "S",
        .data$concept_id %in% !!unlist(ingredient)
      ) |>
      dplyr::pull("concept_id") |>
      as.integer()
    notIngredient <- ingredient |>
      purrr::keep(\(x) length(x[x %in% ingredients]) != 1) |>
      names()
    if (length(notIngredient) > 0) {
      cli::cli_abort(c(
        x = "Standard OMOP CDM ingredients should be provided.",
        i = "Concepts {.pkg {notIngredient}} have concepts that not correspond to a standard ingredient"
      ), call = call)
    }
  }
  return(ingredient)
}
getRecords <- function(cdm, conceptSet, name, subsetCohort, subsetCohortId) {
  nm <- omopgenerics::uniqueTableName()
  table <- dplyr::as_tibble(conceptSet) |>
    dplyr::rename(drug_concept_id = "concept_id")
  cdm <- omopgenerics::insertTable(cdm = cdm, name = nm, table = table)

  # subset table
  cli::cli_inform(c("i" = "Subsetting {.pkg drug_exposure} table"))
  records <- cdm$drug_exposure |>
    dplyr::select(
      "drug_concept_id", "person_id", "drug_exposure_start_date",
      "drug_exposure_end_date", "quantity"
    )
  if (!is.null(subsetCohort)) {
    records <- records |>
      dplyr::inner_join(
        cdm[[subsetCohort]] |>
          dplyr::filter(.data$cohort_definition_id %in% .env$subsetCohortId) |>
          dplyr::select("person_id" = "subject_id") |>
          dplyr::distinct(),
        by = "person_id"
      )
  }
  records <- records |>
    dplyr::inner_join(cdm[[nm]], by = "drug_concept_id") |>
    dplyr::mutate(drug_exposure_end_date = dplyr::coalesce(
      .data$drug_exposure_end_date, .data$drug_exposure_start_date
    )) |>
    dplyr::filter(.data$drug_exposure_start_date <= .data$drug_exposure_end_date) |>
    dplyr::compute(name = name) |>
    dplyr::inner_join(
      cdm$observation_period |>
        dplyr::select(
          "person_id",
          "observation_period_id",
          "observation_period_start_date",
          "observation_period_end_date"
        ),
      by = "person_id"
    ) |>
    dplyr::filter(
      .data$drug_exposure_start_date <= .data$observation_period_end_date,
      .data$drug_exposure_end_date >= .data$observation_period_start_date
    ) |>
    dplyr::mutate(days_exposed = clock::date_count_between(
      start = .data$drug_exposure_start_date,
      end = .data$drug_exposure_end_date,
      precision = "day"
    ) + 1) |>
    dplyr::select(!c("observation_period_start_date", "observation_period_end_date")) |>
    dplyr::compute(name = name)

  omopgenerics::dropSourceTable(cdm = cdm, name = nm)

  return(records)
}
getDoseUnits <- function(conceptSet, cdm) {
  cs <- dplyr::as_tibble(conceptSet) |>
    dplyr::rename(drug_concept_id = "concept_id")
  nm <- omopgenerics::uniqueTableName()
  cdm <- omopgenerics::insertTable(cdm = cdm, name = nm, table = cs)
  units <- drugStrengthPattern(cdm = cdm) |>
    dplyr::inner_join(
      cdm[[nm]],
      by = "drug_concept_id",
      relationship = "many-to-many"
    ) |>
    dplyr::select("codelist_name", "dose_unit" = "unit") |>
    dplyr::filter(!is.na(.data$dose_unit)) |>
    dplyr::distinct() |>
    dplyr::collect()
  omopgenerics::dropSourceTable(cdm = cdm, name = nm)
  names(conceptSet) |>
    rlang::set_names() |>
    purrr::map(\(nm) unique(units$dose_unit[units$codelist_name == nm]))
}
groupDoseEras <- function(records) {
  group  <- c("person_id", "observation_period_id", "concept_set", "dose_unit")
  start  <- "drug_exposure_start_date"
  end    <- "drug_exposure_end_date"

  xstart <- records |>
    dplyr::select(dplyr::all_of(c(group, "date_event" = start, "dose_change" = "daily_dose")))

  xend <- records |>
    dplyr::select(dplyr::all_of(c(group, "date_event" = end, "dose_change" = "daily_dose"))) |>
    dplyr::mutate(
      date_event  = as.Date(clock::add_days(.data$date_event, 1L)),
      dose_change = -.data$dose_change
    )

  xstart |>
    dplyr::union_all(xend) |>
    # collapse multiple events on the same date into one net dose change
    dplyr::group_by(dplyr::across(dplyr::all_of(c(group, "date_event")))) |>
    dplyr::summarise(dose_change = sum(.data$dose_change, na.rm = TRUE), .groups = "drop") |>
    # running dose + interval endpoints via lead()
    dplyr::group_by(dplyr::across(dplyr::all_of(group))) |>
    dplyr::arrange(.data$date_event) |>
    dplyr::mutate(
      daily_dose = cumsum(.data$dose_change),
      !!end := as.Date(clock::add_days(dplyr::lead(.data$date_event), -1L)),
      !!start := .data$date_event
    ) |>
    # drop zero-dose gaps and the sentinel tail row (lead → NA)
    dplyr::filter(.data$daily_dose > 0, !is.na(.data[[end]])) |>
    dplyr::select(dplyr::all_of(c(group, start, end, "daily_dose"))) |>
    dplyr::ungroup()
}
addDoseRange <- function(records, doseRange, name) {
  doseRange <- doseRange |>
    purrr::map(\(x) dplyr::tibble(low = x[1], upper = x[2])) |>
    dplyr::bind_rows(.id = "dose_range") |>
    dplyr::mutate(
      low = dplyr::if_else(is.infinite(.data$low), -99999999, .data$low),
      upper = dplyr::if_else(is.infinite(.data$upper), 99999999, .data$upper)
    )
  cdm <- omopgenerics::cdmReference(records)
  nm <- omopgenerics::uniqueTableName()
  cdm <- omopgenerics::insertTable(cdm = cdm, name = nm, table = doseRange)
  records <- records |>
    dplyr::inner_join(
      cdm[[nm]],
      by = dplyr::join_by("daily_dose" >= "low", "daily_dose" < "upper")
    ) |>
    dplyr::select(!c("daily_dose", "low", "upper")) |>
    dplyr::compute(name = name)
  cdm <- omopgenerics::dropSourceTable(cdm = cdm, name = nm)
  return(records)
}
erafyNext <- function(cohort) {
  if (!omopgenerics::isTableEmpty(cohort)) {
    cohort <- cohort |>
      dplyr::group_by(.data$cohort_definition_id, .data$subject_id, .data$observation_period_id) |>
      dplyr::arrange(.data$cohort_start_date) |>
      dplyr::mutate(previous_end = dplyr::lag(.data$cohort_end_date)) |>
      dplyr::mutate(id = dplyr::case_when(
        is.na(.data$previous_end) ~ 0L,
        .data$cohort_start_date == as.Date(clock::add_days(.data$previous_end, 1L)) ~ 0L,
        .default = 1L
      )) |>
      dplyr::mutate(id = cumsum(.data$id)) |>
      dplyr::group_by(.data$cohort_definition_id, .data$subject_id, .data$observation_period_id, .data$id) |>
      dplyr::summarise(
        cohort_start_date = min(.data$cohort_start_date, na.rm = TRUE),
        cohort_end_date = max(.data$cohort_end_date, na.rm = TRUE),
        .groups = "drop"
      ) |>
      dplyr::select(!c("id"))
  }
  cohort
}

#' Get ingredients from a certain `conceptSet`
#'
#' @param conceptSet A codelist, codelist_with_details or concept_set_expression
#' object.
#' @param cdm A cdm_reference object.
#' @param proportion A number between 0 and 1 indicating the minimum fraction of
#' concept IDs that must have an ingredient as ancestor for it to be included.
#' Use 0 to include any ancestor ingredient, or 1 to include only ingredients
#' present in all concept IDs.
#'
#' @returns A codelist object with the ingredients included in each
#' `conceptSet`.
#'
#' @export
#'
#' @examples
#' library(DrugUtilisation)
#' library(CodelistGenerator)
#' library(omock)
#'
#' cdm <- mockCdmFromDataset(datasetName = "GiBleed")
#'
#' codes <- getDrugIngredientCodes(cdm = cdm, name = "acetaminophen", nameStyle = "{concept_name}")
#'
#' getCommonIngredient(conceptSet = codes, cdm = cdm, proportion = 0)
#'
#' getCommonIngredient(conceptSet = codes, cdm = cdm, proportion = 1)
#'
getCommonIngredient <- function(conceptSet,
                                cdm,
                                proportion) {
  # input validation
  cdm <- omopgenerics::validateCdmArgument(cdm)
  conceptSet <- omopgenerics::validateConceptSetArgument(conceptSet, cdm)
  omopgenerics::assertNumeric(proportion, length = 1, min = 0, max = 1)

  # check empty
  if (length(conceptSet) == 0) {
    cli::cli_inform(c("!" = "The `conceptSet` is empty."))
    return(omopgenerics::emptyCodelist())
  }

  # denominator
  x <- lengths(conceptSet)
  denominator <- dplyr::tibble(codelist_name = names(x), den = as.numeric(x))

  # insertConceptSet
  value <- dplyr::as_tibble(conceptSet) |>
    dplyr::select("codelist_name", descendant_concept_id = "concept_id")
  nm <- omopgenerics::uniqueTableName()
  cdm <- omopgenerics::insertTable(cdm = cdm, name = nm, table = value)

  # get candidates
  candidates <- cdm$concept |>
    dplyr::filter(
      .data$concept_class_id == "Ingredient",
      .data$standard_concept == "S"
    ) |>
    dplyr::select(ancestor_concept_id = "concept_id") |>
    dplyr::inner_join(
      cdm$concept_ancestor |>
        dplyr::select("ancestor_concept_id", "descendant_concept_id") |>
        dplyr::inner_join(cdm[[nm]], by = "descendant_concept_id"),
      by = "ancestor_concept_id"
    ) |>
    dplyr::group_by(.data$codelist_name, .data$ancestor_concept_id) |>
    dplyr::summarise(count = as.numeric(dplyr::n()), .groups = "drop") |>
    dplyr::collect() |>
    dplyr::inner_join(denominator, by = "codelist_name") |>
    dplyr::mutate(proportion = .data$count / .data$den)
  omopgenerics::dropSourceTable(cdm = cdm, name = nm)

  # filter to the ones of interest
  candidates <- candidates |>
    dplyr::filter(.data$proportion >= .env$proportion)

  # candidates per conceptSet
  ingredients <- names(conceptSet) |>
    rlang::set_names() |>
    purrr::map(\(x) {
      as.integer(candidates$ancestor_concept_id[candidates$codelist_name == x])
    }) |>
    omopgenerics::newCodelist()

  return(ingredients)
}
