# Instalador do Sistema de Presença (nruOMR) para Windows.
#
# Chamado pelo INSTALAR.bat da raiz do projeto. Não precisa de administrador.
#
# Não baixa nem executa nenhum programa da internet: o Python e o Git vêm
# prontos no próprio repositório (pasta ferramentas/, como o poppler/). Baixar
# instaladores .exe pelo PowerShell e executá-los fazia o Kaspersky acusar o
# instalador como trojan. Da internet só vêm o código (git clone) e as
# bibliotecas Python (pip).
#
# O Tesseract (OCR) também NÃO é instalado: o instalador dele exige
# administrador. O sistema funciona sem ele (utils.obter_pytesseract devolve
# None e o OCR é pulado); se alguém instalar por conta própria, ele é achado.
#
# O que faz, em ordem (cada passo é pulado se já estiver feito, então rodar
# de novo serve como "reparar instalação"):
#   1. Baixa o sistema do GitHub em %USERPROFILE%\SistemaPresenca
#      (via git clone, para a atualização automática do atualizar.bat funcionar)
#   2. Confere o Python portátil (ferramentas\python)
#   3. Ambiente virtual (venv) + dependências do requirements.txt
#   4. Credencial do Google Sheets (decifra o .enc com a senha de instalação)
#   5. Atalhos na Área de Trabalho e no Menu Iniciar
#
# Log completo em %LOCALAPPDATA%\SistemaPresenca\instalacao.log
#
# IMPORTANTE: este arquivo precisa ficar salvo em UTF-8 COM BOM, senão o
# Windows PowerShell 5.1 lê os acentos errado.

param(
    # Pasta de onde o INSTALAR.bat foi executado (ZIP baixado do GitHub).
    # O Git dela é usado no clone; os arquivos dela são o plano B se o clone falhar.
    [string]$Origem = ""
)

$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------- configuração

$RepoUrl     = "https://github.com/matheustmendes/nruOMR.git"
$RepoBranch  = "master"
$NomeSistema = "Sistema de Presença"

$PastaApp   = Join-Path $env:USERPROFILE "SistemaPresenca"
$PastaBase  = Join-Path $env:LOCALAPPDATA "SistemaPresenca"
$ArquivoLog = Join-Path $PastaBase "instalacao.log"

# ---------------------------------------------------------------- utilidades

$TotalPassos = 5
$script:Passo = 0
$script:Avisos = New-Object System.Collections.Generic.List[string]

function Escrever-Passo([string]$texto) {
    $script:Passo++
    Write-Host ""
    Write-Host "  [$($script:Passo)/$TotalPassos] $texto" -ForegroundColor Cyan
}

function Escrever-Ok([string]$texto)    { Write-Host "        OK  $texto" -ForegroundColor Green }
function Escrever-Info([string]$texto)  { Write-Host "            $texto" }
function Escrever-Aviso([string]$texto) {
    Write-Host "        !!  $texto" -ForegroundColor Yellow
    $script:Avisos.Add($texto)
}

function Executar([string]$exe, [string[]]$argumentos, [string]$descricao) {
    # Roda um programa externo e falha com mensagem clara se ele der erro.
    & $exe @argumentos
    if ($LASTEXITCODE -ne 0) { throw "$descricao falhou (código $LASTEXITCODE)." }
}

# ---------------------------------------------------------------- passos

function Encontrar-Git {
    $candidatos = @(
        (Join-Path $PastaApp "ferramentas\git\cmd\git.exe")
    )
    if ($Origem) { $candidatos += (Join-Path $Origem "ferramentas\git\cmd\git.exe") }
    # Instalações feitas pela primeira versão do instalador (MinGit baixado).
    $candidatos += (Join-Path $PastaBase "git\cmd\git.exe")

    foreach ($c in $candidatos) {
        if (Test-Path $c) { return $c }
    }
    $gitSistema = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($gitSistema) { return $gitSistema.Source }
    return $null
}

function Copiar-DaOrigem {
    # Plano B: sem clone, copia os arquivos do ZIP. Funciona, mas sem atualização automática.
    if (-not $Origem -or -not (Test-Path (Join-Path $Origem "web.py"))) {
        throw "Não foi possível baixar o sistema do GitHub e não há cópia local para usar."
    }
    Escrever-Aviso "Não deu para baixar pelo GitHub; copiando os arquivos do ZIP. A atualização automática ficará desativada."
    New-Item -ItemType Directory -Path $PastaApp -Force | Out-Null
    # venv e .git com caminho completo: só o nome "venv" excluiria também
    # ferramentas\python\Lib\venv, sem o qual o Python não cria ambientes.
    & robocopy.exe $Origem $PastaApp /E /XD (Join-Path $Origem "venv") (Join-Path $Origem ".git") __pycache__ .pytest_cache /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Falha ao copiar os arquivos (robocopy $LASTEXITCODE)." }
    $global:LASTEXITCODE = 0
}

function Baixar-Sistema {
    Escrever-Passo "Baixando o sistema para $PastaApp (pode levar alguns minutos)"

    $env:GIT_TERMINAL_PROMPT = "0"
    $git = Encontrar-Git

    if (Test-Path (Join-Path $PastaApp ".git")) {
        if (-not $git) {
            Escrever-Aviso "Git não encontrado; mantendo a versão já instalada."
            return
        }
        Escrever-Info "Sistema já instalado; buscando a versão mais recente..."
        & $git -C $PastaApp pull --ff-only --quiet
        if ($LASTEXITCODE -ne 0) {
            Escrever-Aviso "Não foi possível atualizar (sem internet ou com mudanças locais). Mantendo a versão atual."
        } else {
            Escrever-Ok "Sistema atualizado."
        }
        $global:LASTEXITCODE = 0
        return
    }

    if (Test-Path $PastaApp) {
        if (Test-Path (Join-Path $PastaApp "web.py")) {
            # Instalação antiga feita por cópia (plano B): mantém e segue.
            Escrever-Ok "Sistema já presente (instalação sem atualização automática)."
            return
        }
        $antiga = "$PastaApp.antiga_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
        Escrever-Aviso "Já existia uma pasta $PastaApp; ela foi renomeada para $antiga."
        Rename-Item $PastaApp $antiga
    }

    $clonou = $false
    if ($git) {
        & $git clone --quiet --branch $RepoBranch $RepoUrl $PastaApp
        $clonou = ($LASTEXITCODE -eq 0)
        $global:LASTEXITCODE = 0
    }
    if ($clonou) {
        Escrever-Ok "Sistema baixado."
    } else {
        if (Test-Path $PastaApp) { Remove-Item $PastaApp -Recurse -Force }
        Copiar-DaOrigem
        Escrever-Ok "Sistema copiado."
    }
}

function Preparar-Python {
    Escrever-Passo "Python"

    $python = Join-Path $PastaApp "ferramentas\python\python.exe"
    if (-not (Test-Path $python)) {
        throw "Python portátil não encontrado em $python. Baixe o ZIP do GitHub de novo e rode o INSTALAR.bat."
    }
    Executar $python @("-c", "import sys, venv, ensurepip") "Verificação do Python"
    Escrever-Ok "Python pronto."
    return $python
}

function Instalar-Dependencias([string]$python) {
    Escrever-Passo "Bibliotecas do sistema (pode levar alguns minutos)"

    $venvPython = Join-Path $PastaApp "venv\Scripts\python.exe"

    $venvOk = $false
    if (Test-Path $venvPython) {
        # venv copiado de outra máquina ou com Python removido não roda: recria.
        try {
            & $venvPython -c "import sys" 2>$null
            $venvOk = ($LASTEXITCODE -eq 0)
        } catch { $venvOk = $false }
        $global:LASTEXITCODE = 0
    }
    if (-not $venvOk) {
        $venvDir = Join-Path $PastaApp "venv"
        if (Test-Path $venvDir) { Remove-Item $venvDir -Recurse -Force }
        Escrever-Info "Criando ambiente virtual..."
        Executar $python @("-m", "venv", $venvDir) "Criação do ambiente virtual"
    }

    Executar $venvPython @("-m", "pip", "install", "--quiet", "--disable-pip-version-check", "--upgrade", "pip") "Atualização do pip"
    Escrever-Info "Instalando bibliotecas..."
    Executar $venvPython @("-m", "pip", "install", "--quiet", "--disable-pip-version-check",
                           "-r", (Join-Path $PastaApp "requirements.txt"), "cryptography") "Instalação das bibliotecas"

    # Confere que o principal realmente importa (pega wheel quebrada, antivírus etc.).
    Executar $venvPython @("-c", "import flask, cv2, numpy, yaml, openpyxl, pdf2image, reportlab, skimage, gspread, pypdf, pytesseract") "Verificação das bibliotecas"
    Escrever-Ok "Bibliotecas instaladas."
    return $venvPython
}

function Configurar-Credencial([string]$venvPython) {
    Escrever-Passo "Credencial do Google Sheets"

    $destino = Join-Path $PastaApp "credentials_sheets.json"
    $cifrado = Join-Path $PastaApp "instalador\credentials_sheets.json.enc"
    $scriptCred = Join-Path $PastaApp "instalador\credenciais.py"

    if (Test-Path $destino) {
        Escrever-Ok "Credencial já configurada."
        return
    }
    if (-not (Test-Path $cifrado)) {
        Escrever-Aviso "Arquivo de credencial cifrada não encontrado no projeto. Peça o credentials_sheets.json ao responsável e coloque em $PastaApp"
        return
    }

    Write-Host ""
    Write-Host "        Digite a SENHA DE INSTALAÇÃO que você recebeu do responsável pelo sistema." -ForegroundColor Yellow
    Write-Host "        (Pode colar com o botão direito do mouse. Os caracteres não aparecem na tela.)" -ForegroundColor Yellow

    for ($tentativa = 1; $tentativa -le 3; $tentativa++) {
        # -AsSecureString: não ecoa na tela e não vai parar no instalacao.log.
        $seguro = Read-Host "        Senha" -AsSecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($seguro)
        try { $senha = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
        if (-not $senha.Trim()) { continue }
        $env:NRUOMR_SENHA = $senha
        $senha = $null
        try {
            & $venvPython $scriptCred decifrar --origem $cifrado --destino $destino
            $codigo = $LASTEXITCODE
        } finally {
            Remove-Item Env:\NRUOMR_SENHA -ErrorAction SilentlyContinue
        }
        $global:LASTEXITCODE = 0
        if ($codigo -eq 0) {
            Escrever-Ok "Credencial configurada."
            return
        }
        if ($codigo -ne 2) { break }
        Write-Host "        Senha incorreta, tente de novo ($tentativa de 3)." -ForegroundColor Red
    }
    Escrever-Aviso "Credencial NÃO configurada. Sem ela o sistema não acessa as planilhas. Rode o INSTALAR.bat de novo com a senha correta."
}

function Criar-Atalhos {
    Escrever-Passo "Atalhos na Área de Trabalho e no Menu Iniciar"

    $alvo = Join-Path $PastaApp "Iniciar Sistema Completo.bat"
    if (-not (Test-Path $alvo)) {
        Escrever-Aviso "Arquivo 'Iniciar Sistema Completo.bat' não encontrado; atalhos não criados."
        return
    }

    $shell = New-Object -ComObject WScript.Shell
    $locais = @(
        [Environment]::GetFolderPath("Desktop"),
        (Join-Path ([Environment]::GetFolderPath("Programs")) $NomeSistema)
    )
    foreach ($pasta in $locais) {
        New-Item -ItemType Directory -Path $pasta -Force | Out-Null

        $lnk = $shell.CreateShortcut((Join-Path $pasta "$NomeSistema.lnk"))
        $lnk.TargetPath = $alvo
        $lnk.WorkingDirectory = $PastaApp
        $lnk.IconLocation = "$env:SystemRoot\System32\imageres.dll,109"
        $lnk.Description = "Abre o $NomeSistema no navegador"
        $lnk.Save()

        $lnk = $shell.CreateShortcut((Join-Path $pasta "Pasta do $NomeSistema.lnk"))
        $lnk.TargetPath = $PastaApp
        $lnk.Save()
    }
    Escrever-Ok "Atalho '$NomeSistema' criado na Área de Trabalho."
}

# ---------------------------------------------------------------- principal

New-Item -ItemType Directory -Path $PastaBase -Force | Out-Null
try { Start-Transcript -Path $ArquivoLog -Append | Out-Null } catch { }

Clear-Host
Write-Host ""
Write-Host "  =====================================================" -ForegroundColor Cyan
Write-Host "     INSTALADOR - $($NomeSistema.ToUpper())"             -ForegroundColor Cyan
Write-Host "  =====================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Tudo será instalado automaticamente. Não feche esta janela."
Write-Host "  É preciso estar conectado à internet."

$sucesso = $false
try {
    if (-not [Environment]::Is64BitOperatingSystem) {
        throw "Este computador usa Windows 32 bits, que não é suportado."
    }

    Baixar-Sistema
    $python     = Preparar-Python
    $venvPython = Instalar-Dependencias $python
    Configurar-Credencial $venvPython
    Criar-Atalhos
    $sucesso = $true
} catch {
    Write-Host ""
    Write-Host "  =====================================================" -ForegroundColor Red
    Write-Host "     A INSTALAÇÃO NÃO TERMINOU"                          -ForegroundColor Red
    Write-Host "  =====================================================" -ForegroundColor Red
    Write-Host ""
    Write-Host "  Erro: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ""
    Write-Host "  O que tentar:"
    Write-Host "    - Confira a conexão com a internet e rode o INSTALAR.bat de novo"
    Write-Host "      (ele continua de onde parou)."
    Write-Host "    - Se continuar dando erro, envie este arquivo ao responsável:"
    Write-Host "      $ArquivoLog"
}

if ($sucesso) {
    Write-Host ""
    Write-Host "  =====================================================" -ForegroundColor Green
    Write-Host "     INSTALAÇÃO CONCLUÍDA"                               -ForegroundColor Green
    Write-Host "  =====================================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "  Para usar: clique duas vezes no ícone '$NomeSistema'"
    Write-Host "  na Área de Trabalho."
    Write-Host ""
    Write-Host "  Sistema instalado em: $PastaApp"
    Write-Host "  A pasta baixada do GitHub (ZIP) já pode ser apagada."

    if ($script:Avisos.Count -gt 0) {
        Write-Host ""
        Write-Host "  Atenção:" -ForegroundColor Yellow
        foreach ($a in $script:Avisos) { Write-Host "    - $a" -ForegroundColor Yellow }
    }

    Write-Host ""
    $resp = Read-Host "  Deseja abrir o sistema agora? (S/N)"
    if ($resp -match '^[sS]') {
        Start-Process -FilePath (Join-Path $PastaApp "Iniciar Sistema Completo.bat") -WorkingDirectory $PastaApp
    }
}

try { Stop-Transcript | Out-Null } catch { }
Write-Host ""
Read-Host "  Pressione ENTER para fechar"
