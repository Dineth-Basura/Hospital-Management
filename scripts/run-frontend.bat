@echo off
REM DEVELOPMENT ONLY: hot-reload Flutter app on http://localhost:5000 (talks to the API on 8080).
REM For normal use run RUN-HMS.bat in the project folder: everything is served on http://localhost:8080
cd /d "%~dp0..\frontend"
call flutter pub get
call flutter run -d chrome --web-port 5000
