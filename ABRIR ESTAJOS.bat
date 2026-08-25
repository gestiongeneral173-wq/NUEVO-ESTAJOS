@echo off
title Estajos
cd /d "%~dp0FRONTEND"

rem ponytail: se abre contra el Supabase de produccion, asi no hace falta
rem Docker ni levantar el BACKEND. Para tocar la base en local eso sigue
rem estando en BACKEND\README.md.

where node >nul 2>nul
if errorlevel 1 (
  echo.
  echo   Falta Node.js.
  echo   Se abre la pagina de descarga: instala la version LTS,
  echo   acepta todo, y vuelve a hacer doble clic aqui.
  echo.
  start "" https://nodejs.org/es/download
  pause
  exit /b 1
)

if not exist ".env.production" (
  echo.
  echo   Falta el fichero de claves:
  echo   %cd%\.env.production
  echo   Pidelo y dejalo en esa carpeta.
  echo.
  pause
  exit /b 1
)

if not exist "node_modules" (
  echo   Primera vez: instalando. Tarda unos minutos y solo pasa una vez.
  call npm install || (echo. & echo   Fallo la instalacion. & pause & exit /b 1)
)

echo   Preparando Estajos...
call npm run build || (echo. & echo   Fallo al preparar. & pause & exit /b 1)

echo.
echo   Abriendo el navegador.
echo   NO CIERRES ESTA VENTANA mientras uses Estajos.
echo.
call npm run preview -- --open
pause
