# Offline tests: synthetic series, no network.
source(file.path("..", "..", "R", "ine_api.R"))
source(file.path("..", "..", "R", "catalogo.R"))
source(file.path("..", "..", "R", "deflactar.R"))

mensual <- data.frame(
  periodo = seq(as.Date("2020-01-01"), as.Date("2020-12-01"), by = "month"),
  valor   = seq(100, 111, by = 1)
)
trimestral <- data.frame(
  periodo = as.Date(c("2020-01-01", "2020-04-01", "2020-07-01", "2020-10-01")),
  valor   = c(100, 102, 104, 110)
)

test_that("coefficient is I(destino) / I(origen) for monthly series", {
  r <- calcular_actualizacion(1000, "2020-01-20", "2020-11-05", mensual)
  expect_equal(r$coeficiente, 110 / 100)
  expect_equal(r$valor, 1100)
  expect_equal(r$variacion_pct, 10)
  expect_false(r$destino$aproximado)
})

test_that("deflating to an earlier date gives a coefficient below 1", {
  r <- calcular_actualizacion(1100, "2020-11-01", "2020-01-01", mensual)
  expect_equal(r$valor, 1000)
})

test_that("quarterly series map dates to their quarter", {
  expect_equal(inicio_periodo(as.Date("2020-05-31"), "trimestral"), as.Date("2020-04-01"))
  expect_equal(inicio_periodo(as.Date("2020-12-31"), "trimestral"), as.Date("2020-10-01"))
  r <- calcular_actualizacion(500, "2020-02-10", "2020-11-30", trimestral, "trimestral")
  expect_equal(r$coeficiente, 1.1)
})

test_that("dates after the last published period use it and are flagged", {
  r <- calcular_actualizacion(1000, "2020-01-01", "2021-06-01", mensual)
  expect_true(r$destino$aproximado)
  expect_equal(r$destino$periodo, as.Date("2020-12-01"))
})

test_that("dates before the series start raise an error", {
  expect_error(calcular_actualizacion(1000, "2019-06-01", "2020-06-01", mensual), "empieza")
})

test_that("Spanish formatting", {
  expect_equal(fmt_eur(177825), "177.825,00 €")
  expect_equal(fmt_pct(-3.456), "-3,46 %")
  expect_equal(fmt_periodo(as.Date("2015-03-01"), "mensual"), "marzo de 2015")
  expect_equal(fmt_periodo(as.Date("2015-07-01"), "trimestral"), "tercer trimestre de 2015")
})

test_that("report text cites table, series and approximation note", {
  r <- calcular_actualizacion(1000, "2020-01-01", "2021-06-01", mensual)
  r$serie <- data.frame(indice = "IPC", tabla = 24077, tipo = "General",
                        nivel = "Nacional", territorio = "Nacional", cod = "IPC290751",
                        periodicidad = "mensual")
  txt <- texto_justificacion(r)
  expect_match(txt, "tabla 24077", fixed = TRUE)
  expect_match(txt, "IPC290751", fixed = TRUE)
  expect_match(txt, "1.110,00 €", fixed = TRUE)
  expect_match(txt, "último disponible", fixed = TRUE)
  expect_no_match(txt, "https://", fixed = TRUE)

  html <- texto_justificacion(r, html = TRUE)
  expect_match(html, '<a href="https://www.ine.es/jaxiT3/Tabla.htm?t=24077" target="_blank" rel="noopener">tabla 24077</a>', fixed = TRUE)
  expect_match(html, "1.110,00 €", fixed = TRUE)
})
