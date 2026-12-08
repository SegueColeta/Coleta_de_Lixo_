@echo off
setlocal
set "API_DIR=%~dp0..\Api"
if not exist "%API_DIR%\iniciar.bat" (
  echo API separada nao encontrada em: %API_DIR%
  echo Verifique se a pasta SegueColeta\Api existe.
  pause
  exit /b 1
)
call "%API_DIR%\iniciar.bat"
endlocal
