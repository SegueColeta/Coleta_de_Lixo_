@echo off
setlocal
cd /d "%~dp0"

where py >nul 2>nul
if errorlevel 1 (
  echo Python nao foi encontrado. Instale o Python 3 e marque "Add Python to PATH".
  pause
  exit /b 1
)

if not exist ".venv\Scripts\python.exe" (
  echo Criando ambiente virtual...
  py -m venv .venv
  if errorlevel 1 goto :erro
)

echo Instalando/atualizando dependencias da API...
".venv\Scripts\python.exe" -m pip install -r api\requirements.txt
if errorlevel 1 goto :erro

if "%SEGUE_INITIAL_ADMIN_EMAIL%"=="" set "SEGUE_INITIAL_ADMIN_EMAIL=admin@seguecoleta.local"
if "%SEGUE_INITIAL_ADMIN_PASSWORD%"=="" set "SEGUE_INITIAL_ADMIN_PASSWORD=Admin123!"
if "%SEGUE_TOKEN_SECRET%"=="" set "SEGUE_TOKEN_SECRET=segue-coleta-local-dev-secret-change-before-deploy"

echo.
echo API: http://127.0.0.1:8000
echo Documentacao: http://127.0.0.1:8000/docs
echo Admin inicial (somente na primeira criacao do banco): %SEGUE_INITIAL_ADMIN_EMAIL%
echo Senha inicial de desenvolvimento: %SEGUE_INITIAL_ADMIN_PASSWORD%
echo.
".venv\Scripts\python.exe" -m uvicorn api.main:app --host 0.0.0.0 --port 8000
goto :fim

:erro
echo.
echo Falha ao preparar a API. Confira a instalacao do Python e tente novamente.
pause
exit /b 1

:fim
endlocal
