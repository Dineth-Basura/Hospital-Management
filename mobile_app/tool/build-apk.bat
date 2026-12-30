@echo off
REM Builds the Android app and updates MediCare-HMS.apk, the file the website's "Download Android app" button sends.
REM   tool\build-apk.bat https://your-address    the app connects to that address by itself (hosted website)
REM   tool\build-apk.bat                         the app starts with the emulator's address
setlocal
cd /d "%~dp0.."
set "DEFINE="
if not "%~1"=="" (
  echo %~1| findstr /b /i "https://" >nul || (
    echo The address must start with https:// because the app refuses plain http over the internet.
    exit /b 1
  )
  set "DEFINE=--dart-define=HMS_SERVER=%~1"
)
call flutter build apk --release %DEFINE% || exit /b 1
copy /y "build\app\outputs\flutter-apk\app-release.apk" "MediCare-HMS.apk" >nul || exit /b 1
echo.
echo Done: %CD%\MediCare-HMS.apk
if not "%~1"=="" echo The app connects to %~1
