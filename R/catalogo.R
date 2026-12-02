# Catalogue of index series usable for deflation, built from INE table
# metadata at runtime (so new codes are picked up without editing this file).
#
# Tables (found with the INE MCP / Tempus API, Dec 2026):
#   IPC 24077  Índice general nacional (linked series; API data from 01/2002)
#   IPC 24078  Índice general por comunidades autónomas
#   IPC 24081  Índice general por provincias
#   IPV 80270  Índice de Precios de Vivienda por CCAA: general, nueva y
#              segunda mano. Trimestral (API data from T1 2007)

TABLAS <- list(
  list(indice = "IPC", tabla = 24077, nivel = "Nacional"),
  list(indice = "IPC", tabla = 24078, nivel = "Comunidad autónoma"),
  list(indice = "IPC", tabla = 24081, nivel = "Provincia"),
  list(indice = "IPV", tabla = 80270, nivel = NA) # level taken from the name
)

INDICES <- c(
  IPC = "Índice de Precios de Consumo (IPC)",
  IPV = "Índice de Precios de Vivienda (IPV)"
)

# Series names look like "Madrid, Comunidad de. Índice general. Índice. "
# or "Nacional. Vivienda nueva. Índice. ". Keeps only index-level series.
parse_series <- function(series, indice, tabla, nivel) {
  partes <- strsplit(trimws(series$Nombre), "\\.\\s*")
  es_indice <- vapply(partes, \(x) tail(x, 1) == "Índice", logical(1))
  series <- series[es_indice, ]
  partes <- partes[es_indice]

  territorio <- vapply(partes, `[`, character(1), 1)
  tipo       <- vapply(partes, `[`, character(1), 2)
  nivel      <- if (is.na(nivel)) ifelse(territorio == "Nacional", "Nacional", "Comunidad autónoma") else nivel

  data.frame(
    indice, tabla,
    tipo         = sub("^Índice general$", "General", tipo),
    nivel,
    territorio,
    cod          = series$COD,
    periodicidad = ifelse(series$FK_Periodicidad == 3, "trimestral", "mensual")
  )
}

catalogo <- function() {
  filas <- lapply(TABLAS, \(t) {
    df <- parse_series(ine_series_tabla(t$tabla), t$indice, t$tabla, t$nivel)
    # 24078 and 24081 also contain the national series; keep it only from 24077
    if (!is.na(t$nivel) && t$nivel != "Nacional") df <- df[df$territorio != "Nacional", ]
    df
  })
  out <- do.call(rbind, filas)
  rownames(out) <- NULL
  out
}

# Single catalogue row for a choice, or an informative error
buscar_serie <- function(cat, indice, territorio, tipo = "General") {
  fila <- cat[cat$indice == indice & cat$territorio == territorio & cat$tipo == tipo, ]
  if (nrow(fila) != 1) {
    stop(sprintf("No hay serie %s / %s / %s en el catálogo.", indice, territorio, tipo), call. = FALSE)
  }
  fila
}
