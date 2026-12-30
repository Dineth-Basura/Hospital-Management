@echo off
REM Builds the optimized web app and the server. Run this after changing any code.
REM   1. Flutter release build  -> frontend\build\web   (served by the server at http://localhost:8080)
REM   2. Copy of the web app embedded in the server (backend\src\main\resources\static), so the server also
REM      serves it when started from IntelliJ or without the frontend folder
REM   3. Spring Boot package    -> backend\target\hms-backend-1.0.0.jar
setlocal
cd /d "%~dp0"

echo [1/3] Building the web app (release, takes about a minute)...
pushd frontend
call flutter pub get || goto :failed
call flutter build web --release --no-web-resources-cdn --web-content-hash || goto :failed
popd

echo [2/3] Embedding the web app in the server...
robocopy frontend\build\web backend\src\main\resources\static /MIR /XF *.map /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 goto :failed

echo [3/3] Building the server...
pushd backend
call .\mvnw.cmd -q -DskipTests clean package || goto :failed
popd

echo.
echo Build complete. Start the system with RUN-HMS.bat
exit /b 0

:failed
popd
echo.
echo BUILD FAILED - see the messages above.
exit /b 1
