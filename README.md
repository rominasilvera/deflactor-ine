# deflactor-ine

Shiny app and R functions to update (or deflate) monetary values between two dates with official INE indices. It pulls live data from the public INE API and writes a paragraph for valuation reports that cites the source table and series.

- **IPC**, general index: national, autonomous community or province. Monthly, from January 2002.
- **IPV** (Índice de Precios de Vivienda): general, new or second-hand housing; national or autonomous community. Quarterly, from Q1 2007.

`valor = importe × I(destino) / I(origen)`

## Run

```sh
Rscript -e "renv::restore()"
Rscript -e "shiny::runApp('.', launch.browser = TRUE)"
```

Requires R ≥ 4.1 and the packages `shiny`, `bslib`, `bsicons`, `ggplot2`, `httr2`, `jsonlite`. `renv::restore()` installs the exact versions pinned in `renv.lock`; the project `.Rprofile` activates renv automatically.

From R, without the app:

```r
source("R/ine_api.R"); source("R/catalogo.R"); source("R/deflactar.R")
r <- actualizar_valor(150000, "2015-03-15", "2026-12-02",
                      indice = "IPC", territorio = "Madrid, Comunidad de")
r$valor
cat(texto_justificacion(r))
```

## Structure

| File | Purpose |
|---|---|
| `R/ine_api.R` | HTTP client for `servicios.ine.es/wstempus`, with a 12 h disk cache (`tools::R_user_dir("deflactor-ine", "cache")`) |
| `R/catalogo.R` | Builds the series catalogue from INE table metadata (tables 24077, 24078, 24081, 80270) |
| `R/deflactar.R` | Calculation (pure functions), Spanish number formatting, and the report text |
| `app.R` | Shiny UI |
| `tests/testthat/` | Offline unit tests: `Rscript -e "testthat::test_dir('tests/testthat')"` |

## Notes and limitations

- If a date falls after the last published period (for example, the current month), the app uses the last available index and says so in the warning and the report text.
- INE's linked national CPI series is titled "desde 1961", but the API only returns data from 2002. For earlier dates, use INE's own [IPC calculator](https://www.ine.es/calcula/).
- Table and series IDs were found with the [INE MCP server](https://github.com/es-ine/mcp). In 2026 INE rebased the CPI to base 2025 (ECOICOP v2). The linked tables used here are kept up to date across base changes.
- The coefficient is the ratio of the two index values, as in the INE calculator. Check how your client or regulation specifies the update (for example, annual-average indices, or a fixed reference month) before using the result in a report.
