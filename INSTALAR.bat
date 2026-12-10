@echo off
rem Instalador do Sistema de Presenca. Basta dar dois cliques.
rem Todo o trabalho fica no instalador\instalar.ps1; este arquivo so o chama
rem com a politica de execucao liberada (o Windows bloqueia .ps1 por padrao).
rem Sem blocos entre parenteses de proposito: pastas como "nruOMR-master (1)"
rem quebrariam o cmd.

chcp 65001 >nul
title Instalador - Sistema de Presenca
cd /d "%~dp0"

set "NRUOMR_PS1=%~dp0instalador\instalar.ps1"
if exist "%NRUOMR_PS1%" goto executar

rem Aberto direto de dentro do ZIP, sem extrair. Antes ele baixava o .ps1
rem para o %TEMP% e executava, mas esse e o padrao classico de
rem "Trojan-Downloader" e fazia antivirus (Kaspersky) bloquear o instalador.
echo.
echo   Parece que o INSTALAR.bat foi aberto de dentro do ZIP.
echo.
echo   Feche esta janela, clique com o botao direito no arquivo ZIP,
echo   escolha "Extrair tudo..." e rode o INSTALAR.bat de dentro
echo   da pasta extraida.
echo.
pause
exit /b 1

:executar
powershell -NoProfile -ExecutionPolicy Bypass -File "%NRUOMR_PS1%" -Origem "%~dp0."
exit /b %errorlevel%
