@echo off
REM Daily backup of the hms_db database. Schedule with Windows Task Scheduler.
REM Uses MYSQL_PWD from the environment so the password is not typed on the command line.
set BACKUP_DIR=%~dp0..\backups
if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmm"') do set STAMP=%%i
if "%MYSQL_PWD%"=="" set /p MYSQL_PWD=MySQL root password: 
mysqldump -u root --single-transaction --routines hms_db > "%BACKUP_DIR%\hms_db_%STAMP%.sql"
echo Backup written to %BACKUP_DIR%\hms_db_%STAMP%.sql
