@echo off
REM Starts the hospital server for Android Studio's "HMS Server" run button. Stop it with the red Stop button.
setlocal
set "HMS_HOME=D:\Hospital Management System"
set "JAR=target\hms-backend-1.0.0.jar"

curl.exe -s -f -m 3 -o NUL http://localhost:8080/api/public/departments
if not errorlevel 1 (
  echo The hospital server is already running at http://localhost:8080
  exit /b 0
)
cd /d "%HMS_HOME%\backend" || (echo The folder "%HMS_HOME%\backend" was not found.& exit /b 1)
if not exist "%JAR%" (
  echo The server is not built yet. Run BUILD-HMS.bat in "%HMS_HOME%" once, then try again.
  exit /b 1
)
echo Starting the hospital server. It is ready when you see "MediCare HMS is running".
java -jar "%JAR%"
