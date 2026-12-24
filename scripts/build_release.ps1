<#
.SYNOPSIS
    Empacota uma release limpa do JoystickPxg dentro de installer\v<Versao>\ (ZIP portátil + instalador Inno Setup).

.DESCRIPTION
    Lê a versão em version.json (ou aceita -Version), cria uma pasta dedicada
    installer\v<Versao>\ para cada versão e gera:
      - installer\v<Versao>\JoystickPxg-v<Versao>-portable.zip
      - installer\v<Versao>\JoystickPxg-Setup-v<Versao>.exe (quando Inno Setup 6 está instalado)
    Garante que perfis locais (profiles/*.json), settings.json e instaladores antigos não sejam
    incluídos no pacote de distribuição.
#>
param(
    [string]$Version = "",
    [switch]$SyncDocsDownloads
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

$outVersionDir = Join-Path $repoRoot ("installer\v" + $Version)
$stageRoot = Join-Path $env:TEMP ("JoystickPxg_stage_v" + $Version + "_" + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
$stageDir = Join-Path $stageRoot ("JoystickPxg-v" + $Version)
$zipPath = Join-Path $outVersionDir ("JoystickPxg-v" + $Version + "-portable.zip")

New-Item -ItemType Directory -Path $outVersionDir -Force | Out-Null
New-Item -ItemType Directory -Path $stageDir -Force | Out-Null

if (Test-Path $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}

try {
    # 1. Copia arquivos raiz do motor
    $rootFiles = @("JoystickPxg.ahk", "version.json", "LICENSE", "README.md", "README.pt-BR.md")
    foreach ($file in $rootFiles) {
        $src = Join-Path $repoRoot $file
        if (Test-Path $src) {
            Copy-Item -LiteralPath $src -Destination (Join-Path $stageDir $file) -Force
        }
    }

    # 2. Copia pastas do motor (src e scripts) + apenas o .iss de installer/ (nunca empacota installer/v*)
    foreach ($dir in @("src", "scripts")) {
        $srcDir = Join-Path $repoRoot $dir
        if (Test-Path $srcDir) {
            Copy-Item -LiteralPath $srcDir -Destination (Join-Path $stageDir $dir) -Recurse -Force
        }
    }
    $stageInst = Join-Path $stageDir "installer"
    New-Item -ItemType Directory -Path $stageInst -Force | Out-Null
    foreach ($instAsset in @("JoystickPxg.iss", "wizard_banner.bmp", "wizard_small.bmp")) {
        $srcInst = Join-Path $repoRoot ("installer\" + $instAsset)
        if (Test-Path $srcInst) {
            Copy-Item -LiteralPath $srcInst -Destination (Join-Path $stageInst $instAsset) -Force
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

    # 4. Gera ZIP portátil dentro de installer\v<Versao>\
    Compress-Archive -Path $stageDir -DestinationPath $zipPath -Force
    Write-Host "[OK] Pacote portátil criado: $zipPath" -ForegroundColor Green
} finally {
    if (Test-Path $stageRoot) {
        Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 5. Compila instalador Inno Setup (ISCC.exe) dentro de installer\v<Versao>\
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
    $exeOut = Join-Path $outVersionDir ("JoystickPxg-Setup-v" + $Version + ".exe")
    Write-Host "[OK] Instalador gerado em: $exeOut" -ForegroundColor Green
} else {
    Write-Host "[INFO] Inno Setup (ISCC.exe) não detectado nesta máquina; apenas o ZIP portátil foi gerado." -ForegroundColor Yellow
    Write-Host "       Para gerar o .exe do instalador, instale o Inno Setup 6 e execute este script novamente." -ForegroundColor Yellow
}

if ($SyncDocsDownloads) {
    $docsDl = Join-Path $repoRoot "docs\public\downloads"
    New-Item -ItemType Directory -Path $docsDl -Force | Out-Null
    Copy-Item -LiteralPath $zipPath -Destination (Join-Path $docsDl (Split-Path $zipPath -Leaf)) -Force
    $exeCandidate = Join-Path $outVersionDir ("JoystickPxg-Setup-v" + $Version + ".exe")
    if (Test-Path $exeCandidate) {
        Copy-Item -LiteralPath $exeCandidate -Destination (Join-Path $docsDl (Split-Path $exeCandidate -Leaf)) -Force
    }
    Write-Host "[OK] Arquivos de download sincronizados em: $docsDl" -ForegroundColor Green
}
