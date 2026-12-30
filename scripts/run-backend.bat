@echo off
REM Starts the Spring Boot API on http://localhost:8080 (MySQL must be running).
cd /d "%~dp0..\backend"
call .\mvnw.cmd spring-boot:run
