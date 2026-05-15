# install.ps1
# Configura o hook do Claude Code apontando para este diretorio

param()

$scriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$notifyScript = Join-Path $scriptDir "notify-tokens.ps1"
$settingsPath = "$env:USERPROFILE\.claude\settings.json"

if (-not (Test-Path $notifyScript)) {
    Write-Error "notify-tokens.ps1 nao encontrado em: $scriptDir"
    exit 1
}

if (-not (Test-Path $settingsPath)) {
    Write-Error "Claude Code nao encontrado. Instale o Claude Code antes de prosseguir."
    exit 1
}

# Le configuracoes existentes
$raw      = Get-Content $settingsPath -Raw -ErrorAction Stop
$settings = $raw | ConvertFrom-Json

# Garante que settings.hooks existe
if (-not $settings.PSObject.Properties['hooks']) {
    $settings | Add-Member -NotePropertyName 'hooks' -NotePropertyValue ([PSCustomObject]@{})
}

# Garante que settings.hooks.Stop existe como array
if (-not $settings.hooks.PSObject.Properties['Stop']) {
    $settings.hooks | Add-Member -NotePropertyName 'Stop' -NotePropertyValue @()
}

# Remove entrada anterior do notyclaude (evita duplicatas ao reinstalar)
$filteredStop = @($settings.hooks.Stop | Where-Object {
    -not ($_.hooks | Where-Object { $_.command -like "*notify-tokens*" })
})

# Adiciona o novo hook apontando para este diretorio
$filteredStop += [PSCustomObject]@{
    matcher = ""
    hooks   = @(
        [PSCustomObject]@{
            type    = "command"
            command = "powershell -NonInteractive -File `"$notifyScript`""
        }
    )
}

$settings.hooks.Stop = $filteredStop

# Salva
$settings | ConvertTo-Json -Depth 10 | Set-Content $settingsPath -Encoding utf8

Write-Host ""
Write-Host "Instalado com sucesso!" -ForegroundColor Green
Write-Host "Hook configurado em: $settingsPath"
Write-Host "Script de notificacao: $notifyScript"
Write-Host ""
Write-Host "Para ativar o app de bandeja, compile com build.bat ou execute:"
Write-Host "  py tray.py"
