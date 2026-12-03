# ZeroStackLabs - instalador de 1 comando
# Uso (PowerShell):  irm https://raw.githubusercontent.com/EduMoridev/zsl-install/main/install.ps1 | iex
# Pede o token do tecnico, baixa o instalador da release (repositorio privado), instala em silencio e abre o app.
# Este arquivo e publicado no repositorio publico zsl-install; ele nao contem nenhum segredo.

$ErrorActionPreference = 'Stop'
$Repo = 'EduMoridev/ZeroStackLabs'   # repositorio privado com as releases
$Bootstrap = 'https://raw.githubusercontent.com/EduMoridev/zsl-install/main/install.ps1'
$AppName = 'ZeroStackLabs'
$OldAppName = 'ESM Tweaks'   # nome antigo do app, removido na atualizacao

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

function Say($msg, $color = 'Cyan') { Write-Host "  $msg" -ForegroundColor $color }

if ([Environment]::OSVersion.Version.Major -lt 10) { Say 'Requer Windows 10 ou 11.' 'Red'; return }
if (-not [Environment]::Is64BitOperatingSystem) { Say 'Requer Windows 64 bits.' 'Red'; return }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Say 'Pedindo permissao de administrador...'
    $cmd = "irm $Bootstrap | iex"
    if ($PSCommandPath) { $cmd = "& '$PSCommandPath'" }
    $cmd += "; Read-Host '  Enter para fechar'"   # a janela elevada fecharia antes de o tecnico ler um erro de token
    Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $cmd)
    return
}

Write-Host ''
Say 'ZeroStackLabs - instalacao' 'White'
# Token do tecnico: digitado oculto, so fica em memoria nesta janela e nunca e gravado nem impresso.
# No console classico, Ctrl+V num campo oculto entra como 1 caractere: confere o formato antes de ir ao GitHub.
Say 'Cole o token com o botao DIREITO do mouse e aperte Enter.' 'Yellow'
$token = $null
for ($try = 1; $try -le 3 -and -not $token; $try++) {
    $sec = Read-Host '  Token de acesso do tecnico' -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { $t = "$([Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr))".Trim() } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    if ($t -match '^(github_pat_|ghp_)[A-Za-z0-9_]{20,}$') { $token = $t }
    else { Say "Isso nao parece um token ($($t.Length) caracteres; um token comeca com github_pat_). Cole com o botao direito." 'Red' }
    $t = $null
}
if (-not $token) { Say 'Token nao informado.' 'Red'; return }
$auth = @{ 'User-Agent' = 'zerostacklabs-installer'; 'Authorization' = "Bearer $token"; 'X-GitHub-Api-Version' = '2022-11-28' }
$token = $null

function Explain($err) {
    $code = 0
    try { $code = [int]$err.Exception.Response.StatusCode } catch {}
    $gh = ''
    try { $gh = " (GitHub: $(($err.ErrorDetails.Message | ConvertFrom-Json).message))" } catch {}
    $msg = switch ($code) {
        401 { 'Token invalido ou expirado. Peca um token novo ao responsavel.' }
        404 { 'O token nao tem acesso as releases (confira: repositorio ZeroStackLabs, Contents: Read-only) ou ainda nao ha release.' }
        403 { 'Token sem permissao para as releases: no token, Repository permissions > Contents deve ser Read-only.' }
        default { "Nao foi possivel falar com o GitHub: $($err.Exception.Message)" }
    }
    "$msg$gh"
}

Say 'Procurando a versao mais recente...'
try {
    $rel = Invoke-RestMethod -UseBasicParsing -Headers ($auth + @{ Accept = 'application/vnd.github+json' }) -Uri "https://api.github.com/repos/$Repo/releases/latest"
} catch { Say (Explain $_) 'Red'; return }
$asset = $rel.assets | Where-Object { $_.name -like '*x64-setup.exe' } | Select-Object -First 1
if (-not $asset) { Say "A versao $($rel.tag_name) nao tem instalador x64." 'Red'; return }

$tmp = Join-Path $env:TEMP $asset.name
Say "Baixando $($rel.tag_name) ($([math]::Round($asset.size / 1MB, 1)) MB)..."
# Repositorio privado: browser_download_url nao serve; baixa pela URL da API do anexo.
try {
    Invoke-WebRequest -UseBasicParsing -Headers ($auth + @{ Accept = 'application/octet-stream' }) -Uri $asset.url -OutFile $tmp
} catch { Say (Explain $_) 'Red'; return } finally { $auth = $null }
Unblock-File $tmp -ErrorAction SilentlyContinue

Get-Process -Name 'esm-tweaks', $OldAppName, 'zerostacklabs', $AppName -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

# O app se chamava "ESM Tweaks": remove a instalacao antiga para nao ficarem dois apps.
# O backup dos ajustes fica em %ProgramData% e e migrado pelo app novo, entao a reversao continua funcionando.
$oldUninst = Join-Path (Join-Path $env:ProgramFiles $OldAppName) 'uninstall.exe'
if (Test-Path $oldUninst) {
    Say "Removendo a versao antiga ($OldAppName)..."
    Start-Process -FilePath $oldUninst -ArgumentList '/S' -Wait -ErrorAction SilentlyContinue
}

Say 'Instalando...'
$p = Start-Process -FilePath $tmp -ArgumentList '/S' -Wait -PassThru
Remove-Item $tmp -Force -ErrorAction SilentlyContinue
if ($p.ExitCode -ne 0) { Say "O instalador terminou com codigo $($p.ExitCode)." 'Red'; return }

$dir = Join-Path $env:ProgramFiles $AppName
$exe = Get-ChildItem -Path $dir -Filter *.exe -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^uninstall' } | Select-Object -First 1
if ($exe) {
    Say 'Pronto. Abrindo o ZeroStackLabs.' 'Green'
    Start-Process -FilePath $exe.FullName
} else {
    Say "Instalado. Abra o ZeroStackLabs pelo menu Iniciar." 'Green'
}
Write-Host ''
