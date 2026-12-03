# Instalador do Sistema de Presença (nruOMR) para Windows.
#
# Chamado pelo INSTALAR.bat da raiz do projeto. Não precisa de administrador:
# só o Tesseract (OCR) pede permissão (janela "Deseja permitir...?").
#
# O que faz, em ordem (cada passo é pulado se já estiver feito, então rodar
# de novo serve como "reparar instalação"):
#   1. Git portátil (MinGit) em %LOCALAPPDATA%\SistemaPresenca\git
#   2. Baixa o sistema do GitHub em %USERPROFILE%\SistemaPresenca
#      (via git clone, para a atualização automática do atualizar.bat funcionar)
#   3. Python 3.12 (instalação do usuário, sem admin)
#   4. Ambiente virtual (venv) + dependências do requirements.txt
#   5. Tesseract OCR
#   6. Credencial do Google Sheets (decifra o .enc com a senha de instalação)
#   7. Atalhos na Área de Trabalho e no Menu Iniciar
#
# Log completo em %LOCALAPPDATA%\SistemaPresenca\instalacao.log
#
# IMPORTANTE: este arquivo precisa ficar salvo em UTF-8 COM BOM, senão o
# Windows PowerShell 5.1 lê os acentos errado.

param(
    # Pasta de onde o INSTALAR.bat foi executado (ZIP baixado do GitHub).
    # Usada como plano B se o git clone falhar.
    [string]$Origem = ""
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # barra de progresso deixa o download 10x mais lento no PS 5.1
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ---------------------------------------------------------------- configuração

$RepoUrl     = "https://github.com/matheustmendes/nruOMR.git"
$RepoBranch  = "master"
$NomeSistema = "Sistema de Presença"

$PastaApp     = Join-Path $env:USERPROFILE "SistemaPresenca"
$PastaBase    = Join-Path $env:LOCALAPPDATA "SistemaPresenca"
$PastaGit     = Join-Path $PastaBase "git"
$PastaDownload = Join-Path $PastaBase "downloads"
$ArquivoLog   = Join-Path $PastaBase "instalacao.log"

$PythonVersao = "3.12.10"   # última 3.12 com instalador oficial para Windows
$PythonUrl    = "https://www.python.org/ftp/python/$PythonVersao/python-$PythonVersao-amd64.exe"

# Plano B caso a API do GitHub não responda (limite de requisições, proxy...)
$MinGitUrlReserva    = "https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/MinGit-2.56.1.2-64-bit.zip"
$TesseractUrlReserva = "https://github.com/UB-Mannheim/tesseract/releases/download/v5.4.0.20240606/tesseract-ocr-w64-setup-5.4.0.20240606.exe"

# ---------------------------------------------------------------- utilidades

$TotalPassos = 7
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

function Baixar([string]$url, [string]$destino) {
    Escrever-Info "Baixando $(Split-Path $url -Leaf)..."
    $tentativas = 3
    for ($i = 1; $i -le $tentativas; $i++) {
        try {
            Invoke-WebRequest -Uri $url -OutFile $destino -UseBasicParsing
            return
        } catch {
            if ($i -eq $tentativas) { throw "Falha ao baixar $url : $($_.Exception.Message)" }
            Start-Sleep -Seconds 3
        }
    }
}

function Url-UltimaVersao([string]$repo, [string]$padrao, [string]$reserva) {
    # Procura nos releases do GitHub o arquivo mais recente cujo nome bate com $padrao.
    try {
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -UseBasicParsing `
               -Headers @{ "User-Agent" = "instalador-sistema-presenca" }
        $asset = $rel.assets | Where-Object { $_.name -match $padrao } | Select-Object -First 1
        if ($asset) { return $asset.browser_download_url }
    } catch { }
    return $reserva
}

function Executar([string]$exe, [string[]]$argumentos, [string]$descricao) {
    # Roda um programa externo e falha com mensagem clara se ele der erro.
    & $exe @argumentos
    if ($LASTEXITCODE -ne 0) { throw "$descricao falhou (código $LASTEXITCODE)." }
}

function Recarregar-Path {
    $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" +
                [Environment]::GetEnvironmentVariable("Path", "User")
}

# ---------------------------------------------------------------- passos

function Instalar-Git {
    Escrever-Passo "Git (usado para baixar e atualizar o sistema)"

    $gitLocal = Join-Path $PastaGit "cmd\git.exe"
    if (Test-Path $gitLocal) {
        Escrever-Ok "Git portátil já instalado."
        return $gitLocal
    }
    $gitSistema = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($gitSistema) {
        Escrever-Ok "Git já existe nesta máquina."
        return $gitSistema.Source
    }

    $url = Url-UltimaVersao "git-for-windows/git" '^MinGit-[\d.]+-64-bit\.zip$' $MinGitUrlReserva
    $zip = Join-Path $PastaDownload "mingit.zip"
    Baixar $url $zip
    if (Test-Path $PastaGit) { Remove-Item $PastaGit -Recurse -Force }
    Expand-Archive -Path $zip -DestinationPath $PastaGit -Force
    Remove-Item $zip -Force

    if (-not (Test-Path $gitLocal)) { throw "Git não encontrado após extrair o MinGit." }
    Escrever-Ok "Git portátil instalado."
    return $gitLocal
}

function Copiar-DaOrigem {
    # Plano B: sem clone, copia os arquivos do ZIP. Funciona, mas sem atualização automática.
    if (-not $Origem -or -not (Test-Path (Join-Path $Origem "web.py"))) {
        throw "Não foi possível baixar o sistema do GitHub e não há cópia local para usar."
    }
    Escrever-Aviso "Não deu para baixar pelo GitHub; copiando os arquivos do ZIP. A atualização automática ficará desativada."
    New-Item -ItemType Directory -Path $PastaApp -Force | Out-Null
    & robocopy.exe $Origem $PastaApp /E /XD venv .git __pycache__ .pytest_cache /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Falha ao copiar os arquivos (robocopy $LASTEXITCODE)." }
    $global:LASTEXITCODE = 0
}

function Baixar-Sistema([string]$git) {
    Escrever-Passo "Baixando o sistema para $PastaApp"

    $env:GIT_TERMINAL_PROMPT = "0"

    if (Test-Path (Join-Path $PastaApp ".git")) {
        Escrever-Info "Sistema já instalado; buscando a versão mais recente..."
        & $git -C $PastaApp pull --ff-only --quiet
        if ($LASTEXITCODE -ne 0) {
            Escrever-Aviso "Não foi possível atualizar (sem internet ou com mudanças locais). Mantendo a versão atual."
        } else {
            Escrever-Ok "Sistema atualizado."
        }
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

    & $git clone --quiet --branch $RepoBranch $RepoUrl $PastaApp
    if ($LASTEXITCODE -eq 0) {
        Escrever-Ok "Sistema baixado."
    } else {
        if (Test-Path $PastaApp) { Remove-Item $PastaApp -Recurse -Force }
        Copiar-DaOrigem
        Escrever-Ok "Sistema copiado."
    }
}

function Encontrar-Python312 {
    $candidatos = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Python\Python312\python.exe"),
        (Join-Path $env:ProgramFiles "Python312\python.exe")
    )
    foreach ($c in $candidatos) {
        if (Test-Path $c) { return $c }
    }
    # Launcher "py" (se existir). O "python.exe" da Microsoft Store é ignorado de propósito.
    $py = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($py) {
        try {
            $caminho = & $py.Source -3.12 -c "import sys; print(sys.executable)" 2>$null
            if ($LASTEXITCODE -eq 0 -and $caminho -and (Test-Path $caminho.Trim())) { return $caminho.Trim() }
        } catch { }
        $global:LASTEXITCODE = 0
    }
    return $null
}

function Instalar-Python {
    Escrever-Passo "Python $PythonVersao"

    $python = Encontrar-Python312
    if ($python) {
        Escrever-Ok "Python 3.12 já instalado ($python)."
        return $python
    }

    $instalador = Join-Path $PastaDownload "python-$PythonVersao-amd64.exe"
    Baixar $PythonUrl $instalador
    Escrever-Info "Instalando (pode levar 1 ou 2 minutos)..."
    $proc = Start-Process -FilePath $instalador -Wait -PassThru -ArgumentList @(
        "/quiet", "InstallAllUsers=0", "PrependPath=0", "Include_launcher=0",
        "Include_test=0", "Include_doc=0", "Shortcuts=0", "AssociateFiles=0"
    )
    Remove-Item $instalador -Force -ErrorAction SilentlyContinue

    # O ExitCode do Start-Process às vezes vem vazio no PS 5.1; o que vale é o python.exe existir.
    $python = Encontrar-Python312
    if (-not $python) { throw "O Python não foi instalado (código de saída do instalador: $($proc.ExitCode))." }
    Escrever-Ok "Python instalado."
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

function Encontrar-Tesseract {
    $candidatos = @(
        $env:TESSERACT_CMD,
        (Join-Path $env:LOCALAPPDATA "Programs\Tesseract-OCR\tesseract.exe"),
        "C:\Program Files\Tesseract-OCR\tesseract.exe",
        "C:\Program Files (x86)\Tesseract-OCR\tesseract.exe"
    )
    foreach ($c in $candidatos) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return $null
}

function Instalar-Tesseract {
    Escrever-Passo "Tesseract OCR (leitura de texto nos scans)"

    if (Encontrar-Tesseract) {
        Escrever-Ok "Tesseract já instalado."
        return
    }

    $url = Url-UltimaVersao "UB-Mannheim/tesseract" '^tesseract-ocr-w64-setup-.*\.exe$' $TesseractUrlReserva
    $instalador = Join-Path $PastaDownload "tesseract-setup.exe"
    Baixar $url $instalador

    Write-Host ""
    Write-Host "        >>> O Windows vai perguntar se deseja permitir alterações." -ForegroundColor Yellow
    Write-Host "        >>> Clique em  SIM  para instalar o Tesseract."            -ForegroundColor Yellow
    Write-Host ""
    try {
        # Lança exceção se a pessoa clicar em "Não" na janela do Windows.
        Start-Process -FilePath $instalador -ArgumentList "/S" -Verb RunAs -Wait | Out-Null
    } catch {
        Escrever-Aviso "Tesseract não foi instalado ($($_.Exception.Message)). O sistema funciona, mas a identificação automática dos scans fica pior. Rode o INSTALAR.bat de novo para tentar outra vez."
        return
    } finally {
        Remove-Item $instalador -Force -ErrorAction SilentlyContinue
    }

    if (Encontrar-Tesseract) {
        Escrever-Ok "Tesseract instalado."
    } else {
        Escrever-Aviso "O instalador do Tesseract terminou, mas o programa não foi encontrado."
    }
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

New-Item -ItemType Directory -Path $PastaBase, $PastaDownload -Force | Out-Null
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

    $git        = Instalar-Git
    Baixar-Sistema $git
    $python     = Instalar-Python
    $venvPython = Instalar-Dependencias $python
    Instalar-Tesseract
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
