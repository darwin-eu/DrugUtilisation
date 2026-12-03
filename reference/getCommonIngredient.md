# Get ingredients from a certain `conceptSet`

Get ingredients from a certain `conceptSet`

## Usage

``` r
getCommonIngredient(conceptSet, cdm, proportion)
```

## Arguments

- conceptSet:

  A codelist, codelist_with_details or concept_set_expression object.

- cdm:

  A cdm_reference object.

- proportion:

  A number between 0 and 1 indicating the minimum fraction of concept
  IDs that must have an ingredient as ancestor for it to be included.
  Use 0 to include any ancestor ingredient, or 1 to include only
  ingredients present in all concept IDs.

## Value

A codelist object with the ingredients included in each `conceptSet`.

## Examples

``` r
library(DrugUtilisation)
library(CodelistGenerator)
library(omock)

cdm <- mockCdmFromDataset(datasetName = "GiBleed")
#> ℹ Loading bundled GiBleed tables from package data.
#> ℹ Adding drug_strength table.
#> ℹ Creating local <cdm_reference> object.

codes <- getDrugIngredientCodes(cdm = cdm, name = "acetaminophen", nameStyle = "{concept_name}")

getCommonIngredient(conceptSet = codes, cdm = cdm, proportion = 0)
#> 
#> ── 1 codelist ──────────────────────────────────────────────────────────────────
#> 
#> - acetaminophen (5 codes)

getCommonIngredient(conceptSet = codes, cdm = cdm, proportion = 1)
#> 
#> ── 1 codelist ──────────────────────────────────────────────────────────────────
#> 
#> - acetaminophen (1 codes)
```
