source('scripts/bootstrap_R.R',encoding='UTF-8')
needed <- setdiff(c('shiny','ggplot2','jsonlite'),rownames(installed.packages()))
if(length(needed)) {
  dir.create('.Rlibrary',showWarnings=FALSE)
  install.packages(needed,lib=normalizePath('.Rlibrary'),repos='https://cloud.r-project.org')
}
cat('Required packages are available.\n')
