# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

R/Shiny app that updates or deflates a monetary amount between two dates with official INE indices (IPC monthly from 01/2002; IPV quarterly from Q1 2007), using `valor = importe × I(destino) / I(origen)`. It also writes a Spanish paragraph for valuation reports that cites the INE table and series. The data comes live from the public INE Tempus3 JSON API. The README is in English. User-facing strings, function names and error messages are in Spanish; code comments are in English.

## Commands

```sh
Rscript -e "renv::restore()"                                    # install pinned packages (renv.lock); .Rprofile activates renv
Rscript -e "shiny::runApp('.', launch.browser = TRUE)"          # run the app
Rscript -e "testthat::test_dir('tests/testthat')"               # all tests (offline)
Rscript -e "testthat::test_file('tests/testthat/test-deflactar.R')"  # one file
```

The tests `source()` the R files through relative paths (`../../R/...`), so run them through testthat, which sets the working directory to `tests/testthat`. Running the test file directly from the repo root fails. The tests use synthetic data frames and never call the network. There is no linter or build step.

## Architecture

The code is not an R package. `app.R` and the tests `source()` three files in order: `R/ine_api.R`, `R/catalogo.R`, `R/deflactar.R`. Each one uses globals from the files before it.

- **`R/ine_api.R`**: `ine_get()` wraps httr2 calls to `servicios.ine.es/wstempus/js/ES` and caches each response as an `.rds` file in `tools::R_user_dir("deflactor-ine", "cache")` for 12 h (`CACHE_TTL_H`). If INE data looks stale while debugging, clear this cache. Every request needs a query string: bare endpoints return a 301 with an empty body, so the default is `page=1`. `ine_datos_serie()` maps INE `FK_Periodo` codes to dates: 1–12 are months, 19–22 are quarters T1–T4. Every period is stored as the first day of its month or quarter.
- **`R/catalogo.R`**: `catalogo()` builds the series catalogue at runtime from the metadata of tables 24077, 24078, 24081 (IPC national/CCAA/province) and 80270 (IPV), listed in `TABLAS`. It parses series names such as `"Madrid, Comunidad de. Índice general. Índice. "` into territorio and tipo, and keeps only the series whose last name segment is `Índice`. The national series also appears in 24078 and 24081; only the copy from 24077 is kept. To add an index or table, add an entry to `TABLAS` and `INDICES`, and check that `parse_series()` handles its name format.
- **`R/deflactar.R`**: the calculation functions take the series as a data frame and never download anything (`indice_en_fecha`, `calcular_actualizacion`), so they can be tested offline. `actualizar_valor()` is the wrapper that downloads the data. If a date falls after the last published period, the last index is used and the result is flagged `aproximado = TRUE`. That flag drives the warning in the UI and an extra sentence in the report. `texto_justificacion()` puts a `\u0001` placeholder where the table reference goes, then fills it with plain text or, when `html = TRUE`, with an HTML link to the INE table added after escaping the rest of the text. Numbers are formatted the Spanish way (`fmt_num`/`fmt_eur`/`fmt_pct`: `.` for thousands, `,` for decimals).
- **`app.R`**: the bslib `page_sidebar` UI. `CAT <- catalogo()` runs once at startup. Chain of reactives: index → level → territory selectors (built from `CAT`) → `serie()` → `datos()` → `res()`.

## Data source conventions

The table and series IDs were found with the INE MCP server (`ine_*` tools). When you add or check series, look them up with those tools; do not use web search or memory. Cite each one as `https://www.ine.es/jaxiT3/Tabla.htm?t={id}` (`INE_TABLE_URL`). In 2026 INE rebased the CPI to base 2025; the linked tables used here stay up to date across base changes.

## Git

Do not stage, commit or push. Only write commit messages, using the `commit-message-writer` skill. It is a personal skill in the user's own Claude Code setup, not part of this repository, so other contributors may not have it.
