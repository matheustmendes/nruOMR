@echo off
chcp 65001 >nul
title Sistema de Presenca - Iniciando

cd /d "%~dp0"

echo.
echo   ===========================================
echo     SISTEMA DE PRESENCA - Iniciando tudo...
echo   ===========================================
echo.

rem Sem venv aqui = esta e a pasta baixada do GitHub (ZIP), nao a instalada.
rem Redireciona para a instalacao feita pelo INSTALAR.bat, se existir.
if exist "venv\Scripts\python.exe" goto venv_ok
if exist "%USERPROFILE%\SistemaPresenca\venv\Scripts\python.exe" goto usar_instalado
echo   O sistema ainda nao foi instalado neste computador.
echo   Rode o INSTALAR.bat primeiro.
echo.
pause
exit /b 1

:usar_instalado
echo   Esta e a pasta baixada do GitHub, nao a pasta instalada.
echo   Abrindo a versao instalada. Da proxima vez use o atalho
echo   "Sistema de Presenca" na Area de Trabalho.
echo.
call "%USERPROFILE%\SistemaPresenca\Iniciar Sistema Completo.bat"
exit /b

:venv_ok
rem Ja esta rodando (ex.: janelas pretas minimizadas de antes)? So abre o navegador.
rem Iniciar de novo derrubaria o novo processo com "porta em uso".
netstat -ano | findstr /r /c:"127.0.0.1:5000 .*LISTENING" /c:"0.0.0.0:5000 .*LISTENING" >nul
if errorlevel 1 goto iniciar
echo   O sistema ja esta aberto. Abrindo o navegador...
start "" "http://localhost:5000"
netstat -ano | findstr /r /c:"127.0.0.1:5001 .*LISTENING" /c:"0.0.0.0:5001 .*LISTENING" >nul
if not errorlevel 1 start "" "http://localhost:5001"
timeout /t 3 >nul
exit /b 0

:iniciar
echo   Aguarde um instante. Duas abas vao abrir
echo   automaticamente no seu navegador.
echo.

call "%~dp0atualizar.bat"
echo.

rem "|| pause": se o servidor cair, a janela fica aberta mostrando o erro
rem em vez de sumir sem explicacao.
start "Sistema Web" /min cmd /c "venv\Scripts\python.exe web.py || pause"
start "Dashboard" /min cmd /c "venv\Scripts\python.exe dashboard.py || pause"

echo.
echo   Sistema iniciado com sucesso!
echo.
echo     - Pagina principal: http://localhost:5000
echo     - Dashboard:        http://localhost:5001
echo.
echo   Duas janelas pretas foram abertas minimizadas
echo   (veja na barra de tarefas). Elas precisam
echo   continuar abertas enquanto voce usa o sistema.
echo.
echo   Se o navegador nao abrir, clique nessas janelas
echo   na barra de tarefas: o erro vai estar escrito la.
echo.
echo   Para ENCERRAR o sistema, feche essas duas
echo   janelas pretas.
echo.
echo   Esta janela aqui pode ser fechada a qualquer
echo   momento, ela ja fez seu trabalho.
echo.
pause
