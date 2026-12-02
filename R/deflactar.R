# Value update / deflation between two dates with an INE index.
#
#   valor_destino = importe * I(destino) / I(origen)
#
# The calculation functions are pure (they take the series as a data.frame),
# so they can be tested without network access. `actualizar_valor()` is the
# convenience wrapper that downloads the series.

MESES <- c("enero", "febrero", "marzo", "abril", "mayo", "junio", "julio",
           "agosto", "septiembre", "octubre", "noviembre", "diciembre")
TRIMESTRES <- c("primer", "segundo", "tercer", "cuarto")


# Formatting helpers (Spanish conventions) ------------------------------------

fmt_num <- function(x, dec = 2) {
  formatC(x, format = "f", digits = dec, big.mark = ".", decimal.mark = ",")
}
fmt_eur <- function(x) paste0(fmt_num(x, 2), " €")
fmt_pct <- function(x) paste0(ifelse(x >= 0, "+", ""), fmt_num(x, 2), " %")

fmt_periodo <- function(periodo, periodicidad) {
  m <- as.integer(format(periodo, "%m"))
  y <- format(periodo, "%Y")
  if (periodicidad == "trimestral") {
    sprintf("%s trimestre de %s", TRIMESTRES[(m - 1) %/% 3 + 1], y)
  } else {
    sprintf("%s de %s", MESES[m], y)
  }
}


# "primer trimestre de 2008" needs an article in running text; months do not
art <- function(periodo_txt) {
  ifelse(grepl("trimestre", periodo_txt), paste("el", periodo_txt), periodo_txt)
}


# Period lookup ---------------------------------------------------------------

# First day of the month / quarter containing `fecha`
inicio_periodo <- function(fecha, periodicidad) {
  fecha <- as.Date(fecha)
  m <- as.integer(format(fecha, "%m"))
  if (periodicidad == "trimestral") m <- ((m - 1) %/% 3) * 3 + 1
  as.Date(sprintf("%s-%02d-01", format(fecha, "%Y"), m))
}

# Index observation for a date. If the date is later than the last published
# period, the last one is used and `aproximado = TRUE` is returned, so the
# caller can warn the user (the index for that month is not published yet).
indice_en_fecha <- function(datos, fecha, periodicidad) {
  p <- inicio_periodo(fecha, periodicidad)
  if (p < min(datos$periodo)) {
    stop(sprintf("La serie empieza en %s; no hay índice para %s.",
                 fmt_periodo(min(datos$periodo), periodicidad),
                 fmt_periodo(p, periodicidad)), call. = FALSE)
  }
  aproximado <- p > max(datos$periodo)
  if (aproximado) p <- max(datos$periodo)
  fila <- datos[datos$periodo == p, ]
  if (nrow(fila) != 1) stop("No hay dato publicado para ", fmt_periodo(p, periodicidad), call. = FALSE)
  list(periodo = p, valor = fila$valor, aproximado = aproximado)
}


# Calculation -----------------------------------------------------------------

calcular_actualizacion <- function(importe, fecha_origen, fecha_destino, datos,
                                   periodicidad = "mensual") {
  stopifnot(is.numeric(importe), length(importe) == 1, importe >= 0)
  o <- indice_en_fecha(datos, fecha_origen, periodicidad)
  d <- indice_en_fecha(datos, fecha_destino, periodicidad)
  coef <- d$valor / o$valor
  list(
    importe       = importe,
    origen        = o,
    destino       = d,
    coeficiente   = coef,
    variacion_pct = (coef - 1) * 100,
    valor         = importe * coef,
    periodicidad  = periodicidad
  )
}

# Download the series and calculate. `cat` is the output of catalogo().
actualizar_valor <- function(importe, fecha_origen, fecha_destino = Sys.Date(),
                             indice = "IPC", territorio = "Nacional",
                             tipo = "General", cat = catalogo()) {
  serie <- buscar_serie(cat, indice, territorio, tipo)
  datos <- ine_datos_serie(serie$cod)
  res <- calcular_actualizacion(importe, fecha_origen, fecha_destino, datos, serie$periodicidad)
  c(res, list(serie = serie, datos = datos))
}


# Report text -----------------------------------------------------------------

# Paragraph ready to paste into a valuation report, citing source and table.
# With html = TRUE the table reference becomes a link to the INE table instead
# of showing the URL.
texto_justificacion <- function(res, html = FALSE) {
  s    <- res$serie
  per  <- res$periodicidad
  ambito <- if (s$territorio == "Nacional") "nacional" else s$territorio
  tipo   <- if (s$indice == "IPV") tolower(s$tipo) else "índice general"
  sentido <- if (res$destino$periodo >= res$origen$periodo) "actualizar" else "retrotraer"

  txt <- sprintf(paste0(
    "Para %s el importe se ha empleado el %s, %s, ámbito %s, publicado por el ",
    "Instituto Nacional de Estadística (INE), %s, serie %s. ",
    "Entre %s (índice %s) y %s (índice %s) el índice registra una variación del %s, ",
    "lo que supone un coeficiente de %s. Aplicado sobre el importe de %s, ",
    "resulta un valor de %s."),
    sentido, INDICES[[s$indice]], tipo, ambito,
    "\u0001", s$cod,
    art(fmt_periodo(res$origen$periodo, per)), fmt_num(res$origen$valor, 3),
    art(fmt_periodo(res$destino$periodo, per)), fmt_num(res$destino$valor, 3),
    fmt_pct(res$variacion_pct), fmt_num(res$coeficiente, 4),
    fmt_eur(res$importe), fmt_eur(res$valor))

  if (res$destino$aproximado || res$origen$aproximado) {
    txt <- paste0(txt, sprintf(
      " Al no estar publicado aún el índice de la fecha solicitada, se ha tomado el último disponible (%s).",
      fmt_periodo(max(res$destino$periodo, res$origen$periodo), per)))
  }

  # "\u0001" marks where the table reference goes.
  tabla <- paste("tabla", s$tabla)
  if (html) {
    txt   <- as.character(htmltools::htmlEscape(txt))
    tabla <- sprintf('<a href="%s" target="_blank" rel="noopener">%s</a>',
                     sprintf(INE_TABLE_URL, s$tabla), tabla)
  }
  sub("\u0001", tabla, txt, fixed = TRUE)
}
