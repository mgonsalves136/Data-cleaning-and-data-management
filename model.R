read_snapshot <- function(name) read.csv(file.path('data',name),stringsAsFactors=FALSE,na.strings=c('','NA'),check.names=FALSE,encoding='UTF-8')
raw <- read_snapshot('cleaned_data_complete.csv')
stopifnot(!anyDuplicated(raw$analysis_id))
raw$p_value <- as.numeric(raw$p_value)
stopifnot(all(is.na(raw$p_value) | (is.finite(raw$p_value) & raw$p_value>=0 & raw$p_value<=1)))
groups <- unique(read_snapshot('parameter_groups.csv'))
procedures <- unique(read_snapshot('procedure_mapping.csv'))
diseases <- unique(read_snapshot('disease_links.csv'))
go <- read_snapshot('go_annotations.csv')
audit <- jsonlite::fromJSON('results/input_audit.json')

# MGI accessions are the gene identity. Names below are display labels only.
# Original fields remain intact in raw and in every downloaded analysis table.
gene_ids <- sort(unique(raw$gene_accession_id))
most_common <- function(x) {
  x <- x[!is.na(x) & nzchar(x)]
  if(!length(x)) return(NA_character_)
  tt <- table(x);names(tt)[order(-as.integer(tt),names(tt))][1]
}
gene_names <- setNames(vapply(gene_ids,function(id) most_common(raw$gene_symbol[raw$gene_accession_id==id]),character(1)),gene_ids)
for(id in names(gene_names)[is.na(gene_names)]) gene_names[id] <- id
query_symbols <- c('Zfp616','Gna11','Enho','Folh1','Clec3b')
query_ids <- setNames(vapply(query_symbols,function(s) {
  matches <- unique(raw$gene_accession_id[!is.na(raw$gene_symbol) & tolower(raw$gene_symbol)==tolower(s)])
  if(length(matches)==1) matches else NA_character_
},character(1)),query_symbols)
for(s in names(query_ids)) if(!is.na(query_ids[s])) gene_names[query_ids[s]] <- s

a <- raw
a$gene_id <- a$gene_accession_id
a$gene_display <- unname(gene_names[a$gene_id])
# Case-only parameter variants are pooled for UI matching. Underscores,
# punctuation and distinct platform prefixes are retained; no fuzzy repair.
a$parameter_key <- ifelse(is.na(a$parameter_id),NA_character_,toupper(a$parameter_id))
allele_key <- ifelse(is.na(a$allele_symbol),'<unknown>',tolower(a$allele_symbol))
strain_key <- ifelse(is.na(a$strain_name),'<unknown>',a$strain_name)
contexts <- paste(a$gene_id,allele_key,strain_key,sep=' | ')
a$genotype_key <- paste0('GT',match(contexts,unique(contexts)))
context_labels <- vapply(split(seq_len(nrow(a)),a$genotype_key),function(ix) {
  allele <- most_common(a$allele_symbol[ix]);if(is.na(allele)) allele <- 'Allele not supplied'
  paste(allele,a$strain_name[ix[1]],sep=' | ')
},character(1))
a$genotype_display <- unname(context_labels[a$genotype_key])
a$uncertain_genotype <- is.na(a$allele_symbol) | is.na(a$strain_name)
a$q_gene_bh <- NA_real_;a$q_global_bh <- NA_real_
for(id in gene_ids) {
  ix <- which(a$gene_id==id & !is.na(a$p_value))
  a$q_gene_bh[ix] <- p.adjust(a$p_value[ix],method='BH')
}
ix <- which(!is.na(a$p_value));a$q_global_bh[ix] <- p.adjust(a$p_value[ix],method='BH')
a$parameter_display <- ifelse(is.na(a$parameter_key),paste0(a$parameter_name,' [ID missing]'),paste(a$parameter_name,a$parameter_key,sep=' | '))
gene_choices <- setNames(gene_ids,paste(unname(gene_names[gene_ids]),gene_ids,sep=' | '))
gene_choices <- gene_choices[order(names(gene_choices))]
pkeys <- sort(unique(na.omit(a$parameter_key)))
parameter_choices <- setNames(pkeys,vapply(pkeys,function(k) paste(most_common(a$parameter_name[a$parameter_key==k & !is.na(a$parameter_key)]),k,sep=' | '),character(1)))

filter_base <- function(stage='All',group='All') {
  d <- a
  if(stage!='All') d <- d[!is.na(d$mouse_life_stage) & d$mouse_life_stage==stage,,drop=FALSE]
  if(group!='All') d <- d[!is.na(d$parameter_key) & d$parameter_key %in% groups$parameter_id[groups$group_name==group],,drop=FALSE]
  d
}
score_rows <- function(d,measure='p_value',alpha=.05,only=FALSE) {
  d$score <- d[[measure]];d$significant <- !is.na(d$score) & d$score<alpha
  if(only) d <- d[d$significant,,drop=FALSE]
  d
}
plot_data <- function(d,kind='gene') {
  d <- d[!is.na(d$score),,drop=FALSE]
  d <- d[order(d$score,d$analysis_id),,drop=FALSE]
  d$display <- if(kind=='gene') d$parameter_display else paste(d$gene_display,d$genotype_display,sep=' | ')
  d$rank <- seq_len(nrow(d));d$logscore <- -log10(pmax(d$score,1e-16))
  d
}
association_plot <- function(d,kind='gene',measure='p_value',alpha=.05,title=NULL) {
  d <- plot_data(d,kind)
  if(!nrow(d)) return(ggplot2::ggplot()+ggplot2::annotate('text',x=0,y=0,label='No valid scores for this selection')+ggplot2::theme_void())
  yl <- if(measure=='p_value') '-log10(supplied p-value)' else paste0('-log10(',measure,')')
  base <- ggplot2::ggplot(d,ggplot2::aes(y=logscore,colour=significant))+
    ggplot2::geom_hline(yintercept=-log10(alpha),linetype=2,colour='#8693a1')+
    ggplot2::scale_colour_manual(values=c('FALSE'='#718ca4','TRUE'='#ba324e'),drop=FALSE)+
    ggplot2::labs(title=title,subtitle=paste(nrow(d),'analyses with valid scores'),y=yl,colour=if(measure=='p_value') 'Nominal significance' else 'Exploratory BH significance',caption='Missing scores omitted. Display capped at 16. Each point is one analysis; repeated parameters remain separate.')+
    ggplot2::theme_minimal(base_size=12)+ggplot2::theme(legend.position='bottom')
  if(nrow(d)<=30) {
    d$analysis_axis <- factor(d$analysis_id,levels=rev(d$analysis_id))
    labels <- vapply(d$display,function(s) paste(strwrap(s,width=48),collapse='\n'),character(1))
    base <- base+ggplot2::geom_point(data=d,ggplot2::aes(x=analysis_axis),size=2.6)+
      ggplot2::scale_x_discrete(labels=setNames(labels,d$analysis_id))+ggplot2::labs(x=NULL)+ggplot2::coord_flip()
  } else {
    base <- base+ggplot2::geom_point(data=d,ggplot2::aes(x=rank),size=2,alpha=.8)+ggplot2::labs(x='Analysis rank by selected score (hover for parameter and genotype)')
  }
  base
}
cluster_genes <- function(d,max_genes=60,max_parameters=30,parameter_coverage=.2,gene_coverage=.5,k=4) {
  d <- d[!is.na(d$p_value) & !is.na(d$parameter_key),,drop=FALSE]
  if(!nrow(d)) stop('No valid gene-parameter scores for the selection.')
  d$score <- -log10(pmax(d$p_value,1e-16))
  agg <- aggregate(score~gene_id+parameter_key,d,median)
  coverage <- table(agg$gene_id);ids <- names(coverage)[order(-as.integer(coverage),names(coverage))]
  ids <- head(ids,max_genes);agg <- agg[agg$gene_id %in% ids,,drop=FALSE]
  params <- sort(unique(agg$parameter_key));mat <- matrix(NA_real_,length(ids),length(params),dimnames=list(ids,params))
  mat[cbind(match(agg$gene_id,ids),match(agg$parameter_key,params))] <- agg$score
  mat <- mat[,colMeans(!is.na(mat))>=parameter_coverage,drop=FALSE]
  if(ncol(mat)<2) stop('Too few shared parameters. Lower the parameter coverage threshold.')
  vars <- apply(mat,2,var,na.rm=TRUE);eligible <- names(vars)[is.finite(vars) & vars>0]
  keep <- head(eligible[order(-vars[eligible],eligible)],max_parameters);mat <- mat[,keep,drop=FALSE]
  if(ncol(mat)<2) stop('Fewer than two variable parameters are available.')
  mat <- mat[rowSums(!is.na(mat))>=max(2,ceiling(gene_coverage*ncol(mat))),,drop=FALSE]
  mat <- mat[,colSums(!is.na(mat))>0,drop=FALSE]
  if(nrow(mat)<3 || ncol(mat)<2) stop('At least three genes and two measured parameters are required. Lower coverage thresholds.')
  observed <- mat;fraction <- mean(is.na(mat));filled <- mat
  for(j in seq_len(ncol(filled))) filled[is.na(filled[,j]),j] <- median(filled[,j],na.rm=TRUE)
  hc <- hclust(dist(filled),method='average');membership <- cutree(hc,k=min(as.integer(k),nrow(filled)-1L))
  mat <- filled[hc$order,,drop=FALSE]
  members <- data.frame(gene_id=names(membership),gene=unname(gene_names[names(membership)]),cluster=unname(membership),observed_fraction=rowMeans(!is.na(observed))[names(membership)],row.names=NULL)
  list(mat=mat,observed=observed,imputed=filled,hc=hc,members=members,imputed_fraction=fraction)
}
cluster_plot <- function(cl) {
  d <- as.data.frame(as.table(cl$mat));names(d) <- c('parameter_gene','parameter','score')
  d$parameter_gene <- factor(as.character(d$parameter_gene),levels=rownames(cl$mat))
  labels <- setNames(paste(unname(gene_names[rownames(cl$mat)]),rownames(cl$mat),sep=' | '),rownames(cl$mat))
  ggplot2::ggplot(d,ggplot2::aes(parameter,parameter_gene,fill=score))+ggplot2::geom_tile()+
    ggplot2::scale_fill_gradient(low='#f0f4f8',high='#ac2949')+ggplot2::scale_y_discrete(labels=labels)+
    ggplot2::labs(title='Exploratory gene clusters',subtitle=sprintf('%d genes x %d parameters; %.1f%% imputed',nrow(cl$mat),ncol(cl$mat),100*cl$imputed_fraction),x='Parameter',y='Gene (hierarchical order)',fill='Median\n-log10(p)')+
    ggplot2::theme_minimal(base_size=11)+ggplot2::theme(axis.text.x=ggplot2::element_text(angle=90,hjust=1,size=8))
}
