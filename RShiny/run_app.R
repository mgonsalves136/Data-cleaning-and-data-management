# Choose a free port to avoid conflicts with an earlier Shiny session.
source('scripts/bootstrap_R.R',encoding='UTF-8')
shiny::runApp('.',host='127.0.0.1',port=NULL,launch.browser=identical(Sys.getenv('GROUP16_OPEN_BROWSER','true'),'true'))
