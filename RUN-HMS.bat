@echo off
REM One-click launcher. Builds the system if it has not been built yet, starts the server on port 8080
REM (it serves both the app and the API), waits until it answers, then opens http://localhost:8080.
REM MySQL must be running. After changing code, run BUILD-HMS.bat first.
setlocal
cd /d "%~dp0"

powershell -NoProfile -Command "try { if ((Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 http://localhost:8080/api/public/departments).StatusCode -eq 200) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
if not errorlevel 1 (
  echo MediCare HMS is already running.
  goto :open
)

if not exist "backend\src\main\resources\static\index.html" goto :build
if not exist "backend\target\hms-backend-1.0.0.jar" goto :build
goto :start

:build
echo First run: building the system...
call "%~dp0BUILD-HMS.bat" || (pause & exit /b 1)

:start
start "HMS Server" cmd /k "cd /d "%~dp0backend" && java -jar target\hms-backend-1.0.0.jar"
echo Starting the server on http://localhost:8080 ...
:wait
timeout /t 3 /nobreak >nul
powershell -NoProfile -Command "try { if ((Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 http://localhost:8080/api/public/departments).StatusCode -eq 200) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
if errorlevel 1 goto :wait

:open
echo Opening http://localhost:8080
start "" http://localhost:8080
exit /b 0
