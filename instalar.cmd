@echo off
rem Instala o Zen no Windows (beta). O PowerShell do Windows bloqueia .ps1 por padrao: este atalho libera so este script.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0win\instalar.ps1" %*
exit /b %errorlevel%
