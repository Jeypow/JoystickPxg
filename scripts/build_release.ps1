<#
.SYNOPSIS
    Empacota uma release limpa do JoystickPxg (ZIP portátil + instalador Inno Setup se disponível).

.DESCRIPTION
    Lê a versão em version.json (ou aceita -Version), gera um ZIP portátil em dist/
    contendo apenas o motor do aplicativo + estrutura vazia de assets/, garantindo
    que perfis locais (profiles/*.json), settings.json e imagens pessoais não sejam
    incluídos no pacote de distribuição. Se o Inno Setup (ISCC.exe) estiver instalado,
    também compila installer/JoystickPxg.iss.
#>
param(
    [string]$Version = ""
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$versionFile = Join-Path $repoRoot "version.json"

if ([string]::IsNullOrWhiteSpace($Version)) {
    if (-not (Test-Path $versionFile)) {
        throw "Arquivo version.json não encontrado em: $versionFile"
    }
    $manifest = Get-Content -LiteralPath $versionFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $Version = ($manifest.version -replace '^[vV]', '').Trim()
}

if ([string]::IsNullOrWhiteSpace($Version)) {
    throw "Não foi possível determinar a versão da release."
}

$distDir = Join-Path $repoRoot "dist"
$stageDir = Join-Path $distDir "stage\JoystickPxg-v$Version"
$zipPath = Join-Path $distDir "JoystickPxg-v$Version-portable.zip"

if (Test-Path $stageDir) {
    Remove-Item -LiteralPath $stageDir -Recurse -Force
}
if (Test-Path $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}

New-Item -ItemType Directory -Path $stageDir -Force | Out-Null

# 1. Copia arquivos raiz do motor
$rootFiles = @("JoystickPxg.ahk", "version.json", "LICENSE", "README.md", "README.pt-BR.md")
foreach ($file in $rootFiles) {
    $src = Join-Path $repoRoot $file
    if (Test-Path $src) {
        Copy-Item -LiteralPath $src -Destination (Join-Path $stageDir $file) -Force
    }
}

# 2. Copia pastas do motor (excluindo dados pessoais do usuário)
foreach ($dir in @("src", "installer", "scripts")) {
    $srcDir = Join-Path $repoRoot $dir
    if (Test-Path $srcDir) {
        Copy-Item -LiteralPath $srcDir -Destination (Join-Path $stageDir $dir) -Recurse -Force
    }
}

# 3. Cria estrutura vazia de dados do usuário (sem copiar profiles/*.json ou settings.json locais)
$scaffoldDirs = @(
    "profiles",
    "assets\buttons\skills",
    "assets\buttons\items",
    "assets\buttons\teleports",
    "assets\buttons\custom",
    "assets\icons\groups",
    "assets\icons\widgets"
)
foreach ($sd in $scaffoldDirs) {
    New-Item -ItemType Directory -Path (Join-Path $stageDir $sd) -Force | Out-Null
}
$assetsReadme = Join-Path $repoRoot "assets\README.md"
if (Test-Path $assetsReadme) {
    Copy-Item -LiteralPath $assetsReadme -Destination (Join-Path $stageDir "assets\README.md") -Force
}

# 4. Gera ZIP portátil
Compress-Archive -Path $stageDir -DestinationPath $zipPath -Force
Remove-Item -LiteralPath (Join-Path $distDir "stage") -Recurse -Force
Write-Host "[OK] Pacote portátil criado: $zipPath" -ForegroundColor Green

# 5. Tenta compilar instalador Inno Setup (ISCC.exe) se estiver instalado
$isccCandidates = @(@(
    (Get-Command "ISCC.exe" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue),
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles}\Inno Setup 6\ISCC.exe"
) | Where-Object { $_ -and (Test-Path $_) })

$issFile = Join-Path $repoRoot "installer\JoystickPxg.iss"
if ($isccCandidates.Count -gt 0 -and (Test-Path $issFile)) {
    $iscc = $isccCandidates[0]
    Write-Host "[INFO] Compilando instalador com Inno Setup: $iscc" -ForegroundColor Cyan
    & $iscc "/DAppVersion=$Version" $issFile
    if ($LASTEXITCODE -ne 0) {
        throw "Falha ao compilar o instalador Inno Setup (código $LASTEXITCODE)."
    }
    Write-Host "[OK] Instalador gerado em: $(Join-Path $distDir "JoystickPxg-Setup-v$Version.exe")" -ForegroundColor Green
} else {
    Write-Host "[INFO] Inno Setup (ISCC.exe) não detectado nesta máquina; apenas o ZIP portátil foi gerado." -ForegroundColor Yellow
    Write-Host "       Para gerar o .exe do instalador, instale o Inno Setup 6 e execute este script novamente." -ForegroundColor Yellow
}
