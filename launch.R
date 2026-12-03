arg <- grep('^--file=',commandArgs(FALSE),value=TRUE)
if(length(arg)) setwd(dirname(dirname(normalizePath(sub('^--file=','',arg[1])))))
source('scripts/install_packages.R',encoding='UTF-8')
source('scripts/run_app.R',encoding='UTF-8')
