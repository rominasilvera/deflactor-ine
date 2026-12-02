library(httr2)
library(jsonlite)

# Thin client for the INE public JSON API (Tempus3), the same API the INE MCP
# server (https://github.com/es-ine/mcp) queries.
# Docs: https://www.ine.es/dyngs/DAB/index.htm?cid=1099

INE_API_BASE  <- "https://servicios.ine.es/wstempus/js/ES"
INE_TABLE_URL <- "https://www.ine.es/jaxiT3/Tabla.htm?t=%s"
CACHE_TTL_H   <- 12 # hours a cached response stays fresh

cache_dir <- function() {
  dir <- tools::R_user_dir("deflactor-ine", which = "cache")
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  dir
}


# HTTP helper -----------------------------------------------------------------

# GET an endpoint and return parsed JSON. Responses are cached on disk for
# CACHE_TTL_H hours, so the app does not hit INE on every recalculation.
# Note: INE answers some bare endpoints with a 301 and an empty body; adding
# page=1 (or any query) returns the data, hence the default query below.
ine_get <- function(endpoint, query = list(page = 1), use_cache = TRUE) {
  key  <- paste0(gsub("[^A-Za-z0-9]", "_", endpoint), "_",
                 gsub("[^A-Za-z0-9]", "_", paste(names(query), query, collapse = "_")))
  path <- file.path(cache_dir(), paste0(key, ".rds"))

  if (use_cache && file.exists(path) &&
      difftime(Sys.time(), file.mtime(path), units = "hours") < CACHE_TTL_H) {
    return(readRDS(path))
  }

  out <- request(INE_API_BASE) |>
    req_url_path_append(endpoint) |>
    req_url_query(!!!query) |>
    req_user_agent("deflactor-ine (R)") |>
    req_retry(max_tries = 3) |>
    req_timeout(60) |>
    req_perform() |>
    resp_body_string() |>
    fromJSON(simplifyVector = TRUE)

  if (is.null(out) || length(out) == 0) {
    stop("INE devolvió una respuesta vacía para ", endpoint, call. = FALSE)
  }
  saveRDS(out, path)
  out
}


# Series metadata and data ----------------------------------------------------

# All series of a table: data.frame with COD, Nombre, FK_Periodicidad...
ine_series_tabla <- function(tabla) {
  ine_get(paste0("SERIES_TABLA/", tabla))
}

# Observations of a series as a tidy data.frame:
#   periodo (Date, first day of the month or quarter), anyo, mes, valor.
# INE period codes: months are FK_Periodo 1-12; quarters are 19-22 (T1-T4).
ine_datos_serie <- function(cod, nult = 2000) {
  raw  <- ine_get(paste0("DATOS_SERIE/", cod), query = list(nult = nult))
  d    <- raw$Data
  if (is.null(d) || nrow(d) == 0) stop("La serie ", cod, " no tiene datos.", call. = FALSE)

  p   <- d$FK_Periodo
  mes <- ifelse(p >= 19 & p <= 22, (p - 19) * 3 + 1, p)
  if (any(mes < 1 | mes > 12)) stop("Periodicidad no soportada en ", cod, call. = FALSE)

  out <- data.frame(
    periodo = as.Date(sprintf("%d-%02d-01", d$Anyo, mes)),
    anyo    = d$Anyo,
    mes     = mes,
    valor   = d$Valor
  )
  out <- out[!is.na(out$valor), ]
  out[order(out$periodo), ]
}
