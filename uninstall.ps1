# uninstall.ps1
# Remove o hook do Claude Code e limpa arquivos de estado

param()

$scriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$settingsPath = "$env:USERPROFILE\.claude\settings.json"
$pauseFlag    = Join-Path $scriptDir ".paused"

# Remove o hook do settings.json
if (Test-Path $settingsPath) {
    $settings = Get-Content $settingsPath -Raw | ConvertFrom-Json

    if ($settings.hooks -and $settings.hooks.PSObject.Properties['Stop']) {
        $settings.hooks.Stop = @($settings.hooks.Stop | Where-Object {
            -not ($_.hooks | Where-Object { $_.command -like "*notify-tokens*" })
        })
        $settings | ConvertTo-Json -Depth 10 | Set-Content $settingsPath -Encoding utf8
        Write-Host "Hook removido de: $settingsPath" -ForegroundColor Yellow
    }
}

# Remove flag de pausa se existir
if (Test-Path $pauseFlag) { Remove-Item $pauseFlag -Force }

# Encerra o processo do tray se estiver rodando
Get-Process | Where-Object { $_.Name -like "Claude Notifier*" -or ($_.Name -like "python*" -and $_.MainWindowTitle -eq "") } |
    Stop-Process -ErrorAction SilentlyContinue

Write-Host "Desinstalado com sucesso." -ForegroundColor Green
