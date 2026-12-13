@echo off
rem Remove o Zen do Windows: tira o bloqueio, o servico, o app e o "abrir junto com o Windows". O historico fica.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0win\desinstalar.ps1" %*
exit /b %errorlevel%
