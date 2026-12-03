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

rem Arquivo aberto direto de dentro do ZIP (sem extrair): baixa o instalador.
echo.
echo   Baixando o instalador...
set "NRUOMR_PS1=%TEMP%\instalar_sistema_presenca.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; $ProgressPreference='SilentlyContinue'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/matheustmendes/nruOMR/master/instalador/instalar.ps1' -OutFile $env:NRUOMR_PS1"
if errorlevel 1 goto falha_download

:executar
powershell -NoProfile -ExecutionPolicy Bypass -File "%NRUOMR_PS1%" -Origem "%~dp0."
exit /b %errorlevel%

:falha_download
echo.
echo   Nao foi possivel baixar o instalador. Verifique a internet.
echo   Dica: clique com o botao direito no ZIP, escolha "Extrair tudo"
echo   e rode o INSTALAR.bat de dentro da pasta extraida.
echo.
pause
exit /b 1
