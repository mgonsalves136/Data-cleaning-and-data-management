project_libraries <- c(file.path(getwd(),'.Rlibrary'), file.path(getwd(),'../../work/R-library'),Sys.getenv('GROUP16_R_LIBRARY'))
project_libraries <- project_libraries[nzchar(project_libraries) & dir.exists(project_libraries)]
if(length(project_libraries)) .libPaths(c(normalizePath(project_libraries),.libPaths()))
