@echo off
cd /d "%~dp0"
set "GROUP16_RSCRIPT="
for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\R-core\R" /v InstallPath 2^>nul') do set "GROUP16_RSCRIPT=%%B\bin\Rscript.exe"
if not exist "%GROUP16_RSCRIPT%" for /f "tokens=2,*" %%A in ('reg query "HKCU\SOFTWARE\R-core\R" /v InstallPath 2^>nul') do set "GROUP16_RSCRIPT=%%B\bin\Rscript.exe"
if not exist "%GROUP16_RSCRIPT%" set "GROUP16_RSCRIPT=C:\Program Files\R\R-4.6.2\bin\Rscript.exe"
if not exist "%GROUP16_RSCRIPT%" (
  echo R was not found. Open Group16_Shiny.Rproj in RStudio and follow README.md.
  pause
  exit /b 1
)
"%GROUP16_RSCRIPT%" --vanilla "scripts\launch.R"
if errorlevel 1 pause
