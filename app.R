source('scripts/bootstrap_R.R',encoding='UTF-8')
library(shiny)
library(ggplot2)
source('scripts/model.R',encoding='UTF-8')

ui <- fluidPage(
  tags$head(tags$style(HTML('body {background:#f5f7fa;color:#19334b} .container-fluid{max-width:1600px} .well{background:white;border-color:#dce3eb} h2{font-weight:600} .tab-content{background:white;padding:20px;border:1px solid #e0e6ee} .shiny-output-error-validation{color:#7d4f23}'))),
  titlePanel('Group16 Mouse Phenotype Explorer'),
  p('Complete team CSV supplies all analysis scores. Database snapshots supply supplementary annotations.'),
  sidebarLayout(sidebarPanel(width=3,
    selectInput('measure','Score',c('Supplied p-value'='p_value','Exploratory BH within gene'='q_gene_bh','Exploratory BH across dataset'='q_global_bh')),
    numericInput('alpha','Significance threshold',.05,min=1e-12,max=1,step=.01),
    selectInput('stage','Life stage',c('All',sort(unique(na.omit(a$mouse_life_stage))))),
    selectInput('group','Parameter group',c('All',sort(unique(groups$group_name)))),
    checkboxInput('onlysig','Significant analyses only',FALSE),
    helpText('The adjustment history of supplied p-values is unknown. The default threshold indicates nominal significance. Optional BH values are additional exploratory calculations, fixed before filtering.'),
    helpText('NA scores remain missing. Supplied zeros remain zero in downloads; all plotted scores below 1e-16 are capped for display.'),
    helpText('Parameter-group filters exclude analyses without a matched group. The clustering tab uses supplied p-values and its own coverage controls.')
  ),mainPanel(width=9,tabsetPanel(id='tabs',
    tabPanel('Genotype and phenotypes',selectizeInput('gene','Gene',choices=NULL),selectizeInput('genotype','Knockout genotype',choices=NULL),
      textOutput('gene_status'),plotOutput('gene_plot',height='600px',hover=hoverOpts('gene_hover',delay=100)),verbatimTextOutput('gene_hover_text'),
      fluidRow(column(6,downloadButton('gene_csv','Download analyses')),column(6,downloadButton('gene_png','Download plot'))),
      h4('Analysis details'),numericInput('gene_page','Table page (25 rows)',1,min=1,step=1),tableOutput('gene_table'),
      h4('Human disease associations'),p('These are associations through a human ortholog, not proof that the selected mouse genotype is a disease model.'),textOutput('disease_status'),tableOutput('disease_table'),
      h4('Gene Ontology annotations'),textOutput('go_status'),tableOutput('go_table'),downloadButton('go_csv','Download GO annotations'),
      h4('Phenotyping procedures'),textOutput('procedure_status'),tableOutput('procedure_table')),
    tabPanel('Phenotype and genotypes',selectizeInput('parameter','Phenotype parameter',choices=NULL),textOutput('parameter_status'),
      plotOutput('parameter_plot',height='600px',hover=hoverOpts('parameter_hover',delay=100)),verbatimTextOutput('parameter_hover_text'),
      downloadButton('parameter_csv','Download analyses'),downloadButton('parameter_png','Download plot'),numericInput('parameter_page','Table page (25 rows)',1,min=1,step=1),tableOutput('parameter_table')),
    tabPanel('Gene clusters',p('Genes are identified by MGI accession. Scores are pooled across alleles, strains and life stages using the median capped -log10(p) per gene-parameter pair. Unobserved pairs are kept missing, then remaining gaps are imputed with parameter medians after coverage filtering. Distance is Euclidean on unscaled scores; linkage is average.'),
      sliderInput('max_genes','Candidate genes ranked by observed parameter count',10,120,60,step=10),sliderInput('max_parameters','Maximum variable parameters',5,80,30,step=5),
      sliderInput('parameter_coverage','Minimum observed fraction per parameter',.05,.8,.2,step=.05),sliderInput('gene_coverage','Minimum observed fraction per gene',.1,1,.5,step=.1),
      numericInput('k','Clusters',4,min=2,max=12,step=1),textOutput('cluster_status'),plotOutput('cluster_plot',height='650px'),
      downloadButton('cluster_csv','Download membership'),downloadButton('cluster_observed','Download observed matrix'),downloadButton('cluster_imputed','Download imputed matrix'),downloadButton('cluster_png','Download heatmap'),tableOutput('cluster_table')),
    tabPanel('Sources and limitations',h4('Data sources'),verbatimTextOutput('audit_text'),
      p('The complete CSV is authoritative for analysis rows and scores. The supplied significant-only CSV and SQL analysis scores are not used for plotting because some missing CSV scores appear as zero in those sources.'),
      p('Gene identity uses MGI accession; a modal observed symbol is only a label. Gene-specific allele labels are pooled only when they differ in case. Other punctuation differences remain separate and require review. Missing alleles appear as an explicitly unclassified context.'),
      p('Parameter IDs are matched case-insensitively; other punctuation is preserved. No unsupported parameter repair or procedure inference is applied. There are no matching procedure IDs for the current analyses in the supplied mapping.'),
      p('Clusters are descriptive and sensitive to coverage, imputation and mixed experimental contexts. P-values cannot show effect direction or magnitude. No GO rows in this extract does not imply that a gene has no biological function. NOT qualifiers are retained.'),
      p('Five query genes were supplied originally, although the general brief mentions four. Results for all five are available.'),
      downloadButton('audit_csv','Download source discrepancies'))
  )))
)

server <- function(input,output,session) {
  updateSelectizeInput(session,'gene',choices=gene_choices,selected=unname(query_ids['Gna11']),server=TRUE)
  updateSelectizeInput(session,'parameter',choices=parameter_choices,selected='IMPC_HEM_002_001',server=TRUE)
  observeEvent(input$gene,{
    req(input$gene);d <- a[a$gene_id==input$gene,,drop=FALSE];u <- !duplicated(d$genotype_key)
    choices <- c('All contexts for this gene'='All',setNames(d$genotype_key[u],d$genotype_display[u]))
    # Prefer the most observed fully specified context; All remains available.
    tt <- sort(table(d$genotype_key[!d$uncertain_genotype]),decreasing=TRUE)
    selected <- if(length(tt)) names(tt)[1] else 'All'
    updateSelectizeInput(session,'genotype',choices=choices,selected=selected,server=TRUE)
    updateNumericInput(session,'gene_page',value=1)
  })
  base <- reactive({req(input$stage,input$group);filter_base(input$stage,input$group)})
  scored <- function(d) {req(input$measure,input$alpha);validate(need(is.finite(input$alpha) && input$alpha>0 && input$alpha<=1,'Choose a threshold between 0 and 1.'));score_rows(d,input$measure,input$alpha,isTRUE(input$onlysig))}
  gene_rows <- reactive({
    req(input$gene,input$genotype);d <- base();d <- d[d$gene_id==input$gene,,drop=FALSE]
    if(input$genotype!='All') d <- d[d$genotype_key==input$genotype,,drop=FALSE]
    scored(d)
  })
  parameter_rows <- reactive({req(input$parameter);d <- base();scored(d[!is.na(d$parameter_key) & d$parameter_key==input$parameter,,drop=FALSE])})
  status <- function(d) sprintf('%d analyses | %d valid scores | %d significant | %d missing scores | %d uncertain genotype contexts',nrow(d),sum(!is.na(d$score)),sum(d$significant),sum(is.na(d$score)),sum(d$uncertain_genotype))
  output$gene_status <- renderText(status(gene_rows()));output$parameter_status <- renderText(status(parameter_rows()))
  geneplot <- reactive(association_plot(gene_rows(),'gene',input$measure,input$alpha,paste(gene_names[input$gene],input$gene,sep=' | ')))
  parameterplot <- reactive(association_plot(parameter_rows(),'parameter',input$measure,input$alpha,input$parameter))
  output$gene_plot <- renderPlot(geneplot());output$parameter_plot <- renderPlot(parameterplot())
  hover_details <- function(d,event,kind) {
    pd <- plot_data(d,kind)
    if(nrow(pd)<=30 || is.null(event)) return('For large selections, hover over a point for its analysis details. All records are available below and in downloads.')
    found <- nearPoints(pd,event,xvar='rank',yvar='logscore',threshold=15,maxpoints=1)
    if(!nrow(found)) return('Hover over a point to inspect it.')
    paste('Analysis:',found$analysis_id,'\nGene:',found$gene_display,'\nParameter:',found$parameter_display,'\nGenotype:',found$genotype_display,'\nSupplied p:',found$p_value,'\nSelected score:',found$score)
  }
  output$gene_hover_text <- renderText(hover_details(gene_rows(),input$gene_hover,'gene'))
  output$parameter_hover_text <- renderText(hover_details(parameter_rows(),input$parameter_hover,'parameter'))
  page_table <- function(d,page) {
    if(!nrow(d)) return(data.frame(Message='No analyses match these filters.'))
    if(is.null(page) || !is.finite(page)) page <- 1
    page <- max(1,min(ceiling(nrow(d)/25),as.integer(page)));idx <- seq.int((page-1)*25+1,min(page*25,nrow(d)))
    cols <- c('analysis_id','gene_display','allele_symbol','strain_name','parameter_id','parameter_name','mouse_life_stage','p_value','score','significant')
    d <- d[order(d$score,d$analysis_id,na.last=TRUE),,drop=FALSE];d[idx,cols,drop=FALSE]
  }
  output$gene_table <- renderTable(page_table(gene_rows(),input$gene_page),digits=8)
  output$parameter_table <- renderTable(page_table(parameter_rows(),input$parameter_page),digits=8)
  disease_rows <- reactive({req(input$gene);unique(diseases[diseases$mouse_gene_accession_id==input$gene,,drop=FALSE])})
  go_rows <- reactive({req(input$gene);go[go$mouse_gene_accession_id==input$gene,,drop=FALSE]})
  output$disease_status <- renderText(paste(nrow(disease_rows()),'disease links in the supplied database.'))
  output$disease_table <- renderTable(disease_rows())
  output$go_status <- renderText(paste(nrow(go_rows()),'annotations in the supplied extract. First 50 shown; download provides all rows.'))
  output$go_table <- renderTable(head(go_rows(),50))
  selected_procedures <- reactive({d <- gene_rows();unique(procedures[procedures$parameter_id %in% na.omit(d$parameter_key),,drop=FALSE])})
  output$procedure_status <- renderText(if(nrow(selected_procedures())) 'Matched supplied procedures:' else 'No procedure mapping was supplied for these analysed parameter IDs.')
  output$procedure_table <- renderTable(selected_procedures())
  clusters <- reactive({tryCatch(cluster_genes(base(),input$max_genes,input$max_parameters,input$parameter_coverage,input$gene_coverage,input$k),error=function(e){validate(need(FALSE,conditionMessage(e)))})})
  output$cluster_status <- renderText({cl <- clusters();sprintf('%d genes x %d parameters | %.1f%% imputed cells | %d clusters',nrow(cl$mat),ncol(cl$mat),100*cl$imputed_fraction,length(unique(cl$members$cluster)))})
  output$cluster_plot <- renderPlot(cluster_plot(clusters()))
  output$cluster_table <- renderTable(clusters()$members,digits=3)
  output$audit_text <- renderPrint({cat('Primary CSV:',nrow(a),'rows\nValid p-values:',sum(!is.na(a$p_value)),'\nMissing p-values:',sum(is.na(a$p_value)),'\nMissing parameter IDs:',sum(is.na(a$parameter_id)),'\nMGI gene identities:',length(gene_ids),'\nSQL records excluded from primary CSV:',audit$source_difference_counts$CSV_only,'CSV-only analyses\nCSV-missing scores numeric in SQL:',audit$source_difference_counts$CSV_missing_but_database_numeric,'\nGroup definitions:',length(unique(groups$group_name)),'\nSee results/input_audit.json and source_discrepancies.csv for details.\n')})
  output$gene_csv <- downloadHandler(filename=function() 'selected_gene_analyses.csv',content=function(file) write.csv(gene_rows(),file,row.names=FALSE,na='NA'))
  output$parameter_csv <- downloadHandler(filename=function() 'selected_parameter_analyses.csv',content=function(file) write.csv(parameter_rows(),file,row.names=FALSE,na='NA'))
  output$go_csv <- downloadHandler(filename=function() 'selected_gene_GO.csv',content=function(file) write.csv(go_rows(),file,row.names=FALSE,na='NA'))
  output$gene_png <- downloadHandler(filename=function() 'gene_phenotypes.png',content=function(file) ggsave(file,geneplot(),width=14,height=9,dpi=180))
  output$parameter_png <- downloadHandler(filename=function() 'phenotype_genotypes.png',content=function(file) ggsave(file,parameterplot(),width=14,height=9,dpi=180))
  output$cluster_csv <- downloadHandler(filename=function() 'gene_clusters.csv',content=function(file) write.csv(clusters()$members,file,row.names=FALSE))
  output$cluster_observed <- downloadHandler(filename=function() 'observed_gene_parameter_matrix.csv',content=function(file) write.csv(clusters()$observed,file,na='NA'))
  output$cluster_imputed <- downloadHandler(filename=function() 'imputed_gene_parameter_matrix.csv',content=function(file) write.csv(clusters()$imputed,file,na='NA'))
  output$cluster_png <- downloadHandler(filename=function() 'gene_clusters.png',content=function(file) ggsave(file,cluster_plot(clusters()),width=15,height=9,dpi=180))
  output$audit_csv <- downloadHandler(filename=function() 'source_discrepancies.csv',content=function(file) file.copy('results/source_discrepancies.csv',file))
}
shinyApp(ui,server)
