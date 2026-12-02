library(shiny)
library(bslib)
library(bsicons)
library(ggplot2)

source("R/ine_api.R")
source("R/catalogo.R")
source("R/deflactar.R")

CAT <- catalogo() # loaded once per R session (cached on disk for 12 h)

ui <- page_sidebar(
  title = "Deflactor INE · actualización de valores con IPC e IPV",
  theme = bs_theme(version = 5, preset = "flatly"),
  sidebar = sidebar(
    width = 320,
    numericInput("importe", "Importe (€)", value = 150000, min = 0, step = 1000),
    dateInput("origen", "Fecha de origen", value = "2015-03-15",
              min = "2002-01-01", language = "es", format = "dd/mm/yyyy"),
    dateInput("destino", "Fecha de destino", value = Sys.Date(),
              min = "2002-01-01", language = "es", format = "dd/mm/yyyy"),
    radioButtons("indice", "Índice", choices = c("IPC (mensual, desde 2002)" = "IPC",
                                                 "IPV (trimestral, desde 2007)" = "IPV")),
    conditionalPanel(
      "input.indice == 'IPV'",
      selectInput("tipo", "Tipo de vivienda",
                  c("General", "Vivienda nueva", "Vivienda segunda mano"))
    ),
    selectInput("nivel", "Ámbito", choices = unique(CAT$nivel[CAT$indice == "IPC"])),
    selectInput("territorio", "Territorio", choices = "Nacional"),
    hr(),
    helpText("Datos en vivo de la API pública del INE.",
             "El coeficiente es I(destino) / I(origen).")
  ),

  layout_columns(
    fill = FALSE,
    value_box("Valor resultante", textOutput("valor"), showcase = bs_icon("cash-coin")),
    value_box("Coeficiente", textOutput("coef"), showcase = bs_icon("calculator")),
    value_box("Variación del índice", textOutput("var"), showcase = bs_icon("graph-up-arrow"))
  ),
  uiOutput("aviso"),
  card(
    card_header("Texto para el informe",
                class = "d-flex justify-content-between align-items-center",
                actionButton("copiar", "Copiar", icon = icon("copy"), class = "btn-sm btn-outline-primary")),
    tags$p(uiOutput("texto", inline = TRUE))
  ),
  layout_columns(
    col_widths = c(8, 4),
    card(card_header("Evolución del índice"), plotOutput("grafico", height = 320)),
    card(card_header("Índices utilizados"), tableOutput("tabla"))
  ),
  tags$script(HTML(
    "$(document).on('click', '#copiar', function() {
       // Copy as HTML so the table link survives pasting into Word;
       // plain text (without the URL) as fallback.
       const el = document.getElementById('texto');
       if (window.ClipboardItem) {
         navigator.clipboard.write([new ClipboardItem({
           'text/html':  new Blob([el.innerHTML], {type: 'text/html'}),
           'text/plain': new Blob([el.innerText], {type: 'text/plain'})
         })]);
       } else {
         navigator.clipboard.writeText(el.innerText);
       }
       $(this).html('<i class=\"fa fa-check\"></i> Copiado');
       setTimeout(() => $('#copiar').html('<i class=\"fa fa-copy\"></i> Copiar'), 1500);
     });"))
)

server <- function(input, output, session) {

  tipo_sel <- reactive(if (input$indice == "IPV") input$tipo else "General")

  # Levels and territories depend on the chosen index
  observeEvent(input$indice, {
    niveles <- unique(CAT$nivel[CAT$indice == input$indice])
    updateSelectInput(session, "nivel", choices = niveles,
                      selected = if (isTRUE(input$nivel %in% niveles)) input$nivel else niveles[1])
  })
  observeEvent(list(input$indice, input$nivel, tipo_sel()), {
    req(input$nivel)
    terr <- sort(CAT$territorio[CAT$indice == input$indice & CAT$nivel == input$nivel &
                                CAT$tipo == tipo_sel()])
    updateSelectInput(session, "territorio", choices = terr,
                      selected = if (isTRUE(input$territorio %in% terr)) input$territorio else terr[1])
  })

  serie <- reactive({
    req(input$territorio)
    buscar_serie(CAT, input$indice, input$territorio, tipo_sel())
  })
  datos <- reactive(ine_datos_serie(serie()$cod))

  res <- reactive({
    req(input$importe, input$origen, input$destino)
    r <- calcular_actualizacion(input$importe, input$origen, input$destino,
                                datos(), serie()$periodicidad)
    c(r, list(serie = serie(), datos = datos()))
  })

  output$valor <- renderText(fmt_eur(res()$valor))
  output$coef  <- renderText(fmt_num(res()$coeficiente, 4))
  output$var   <- renderText(fmt_pct(res()$variacion_pct))
  output$texto <- renderUI(HTML(texto_justificacion(res(), html = TRUE)))

  output$aviso <- renderUI({
    r <- res()
    if (r$destino$aproximado || r$origen$aproximado) {
      div(class = "alert alert-warning",
          bs_icon("exclamation-triangle"),
          sprintf(" El índice de la fecha pedida aún no está publicado; se usa el último disponible (%s).",
                  fmt_periodo(max(r$destino$periodo, r$origen$periodo), r$periodicidad)))
    }
  })

  output$tabla <- renderTable({
    r <- res()
    data.frame(
      ` ` = c("Origen", "Destino"),
      Periodo = c(fmt_periodo(r$origen$periodo, r$periodicidad),
                  fmt_periodo(r$destino$periodo, r$periodicidad)),
      Índice = fmt_num(c(r$origen$valor, r$destino$valor), 3),
      check.names = FALSE
    )
  }, striped = TRUE, width = "100%")

  output$grafico <- renderPlot({
    r <- res()
    puntos <- data.frame(periodo = c(r$origen$periodo, r$destino$periodo),
                         valor = c(r$origen$valor, r$destino$valor))
    ggplot(r$datos, aes(periodo, valor)) +
      geom_line(colour = "#2c3e50", linewidth = 0.7) +
      geom_point(data = puntos, colour = "#e74c3c", size = 3) +
      labs(x = NULL, y = "Índice",
           caption = sprintf("Fuente: INE, tabla %s, serie %s", r$serie$tabla, r$serie$cod)) +
      theme_minimal(base_size = 13)
  })
}

shinyApp(ui, server)
