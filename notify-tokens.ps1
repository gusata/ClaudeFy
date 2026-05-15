# notify-tokens.ps1
# Hook script para Claude Code - exibe notificacao toast com tokens e limites de uso

param()

# Respeita flag de pausa criada pelo app de bandeja
if (Test-Path (Join-Path $PSScriptRoot ".paused")) { exit 0 }

function Get-IntProp($obj, $prop) {
    $v = $obj.$prop
    if ($null -ne $v) { [int]$v } else { 0 }
}

function Format-Num($n) { "{0:N0}" -f $n }

function Get-ResetLabel($unixSeconds) {
    try {
        $reset = [System.DateTimeOffset]::FromUnixTimeSeconds([long]$unixSeconds).LocalDateTime
        $diff  = $reset - (Get-Date)
        if ($diff.TotalMinutes -lt 60) { "reset em $([int]$diff.TotalMinutes) min" }
        elseif ($diff.TotalHours -lt 24) { "reset $($reset.ToString('HH:mm'))" }
        else { "reset $($reset.ToString('ddd HH:mm'))" }
    } catch { "" }
}

# ── 1. Le transcript para uso de tokens do ultimo turno ──────────────────────
$rawInput = [Console]::In.ReadToEnd()
$hookData = $rawInput | ConvertFrom-Json -ErrorAction SilentlyContinue

$inputTokens  = 0
$outputTokens = 0
$cacheRead    = 0
$hasTokenData = $false

if ($hookData -and $hookData.transcript_path -and (Test-Path $hookData.transcript_path)) {
    try {
        $lastUsage = $null
        foreach ($line in (Get-Content $hookData.transcript_path -ErrorAction Stop)) {
            $obj = $line | ConvertFrom-Json -ErrorAction SilentlyContinue
            if ($obj -and $obj.type -eq "assistant" -and $obj.message -and $obj.message.usage) {
                $lastUsage = $obj.message.usage
            }
        }
        if ($lastUsage) {
            $inputTokens  = Get-IntProp $lastUsage "input_tokens"
            $outputTokens = Get-IntProp $lastUsage "output_tokens"
            $cacheRead    = Get-IntProp $lastUsage "cache_read_input_tokens"
            $hasTokenData = $true
        }
    } catch {}
}

# ── 2. Consulta headers de rate-limit da API Anthropic ───────────────────────
$util5h   = 0.0
$util7d   = 0.0
$reset5h  = ""
$reset7d  = ""
$hasLimits = $false

try {
    $creds = Get-Content "$env:USERPROFILE\.claude\.credentials.json" -ErrorAction Stop | ConvertFrom-Json
    $token = $creds.claudeAiOauth.accessToken

    $headers = @{
        "Authorization"             = "Bearer $token"
        "anthropic-version"         = "2023-06-01"
        "anthropic-client-platform" = "claude_cli"
        "x-app"                     = "claude_cli"
    }
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes(
        '{"model":"claude-haiku-4-5-20251001","max_tokens":1,"messages":[{"role":"user","content":"hi"}]}'
    )

    $wr = [System.Net.HttpWebRequest]::Create("https://api.anthropic.com/v1/messages")
    $wr.Method        = "POST"
    $wr.ContentType   = "application/json"
    $wr.ContentLength = $bodyBytes.Length
    $wr.Timeout       = 8000
    foreach ($h in $headers.GetEnumerator()) { $wr.Headers.Add($h.Key, $h.Value) }
    $s = $wr.GetRequestStream(); $s.Write($bodyBytes, 0, $bodyBytes.Length); $s.Close()

    try   { $resp = $wr.GetResponse() }
    catch { $resp = $_.Exception.Response }

    if ($resp) {
        $u5h = $resp.Headers["anthropic-ratelimit-unified-5h-utilization"]
        $u7d = $resp.Headers["anthropic-ratelimit-unified-7d-utilization"]
        $r5h = $resp.Headers["anthropic-ratelimit-unified-5h-reset"]
        $r7d = $resp.Headers["anthropic-ratelimit-unified-7d-reset"]

        if ($u5h) { $util5h = [double]$u5h; $hasLimits = $true }
        if ($u7d) { $util7d = [double]$u7d }
        if ($r5h) { $reset5h = Get-ResetLabel $r5h }
        if ($r7d) { $reset7d = Get-ResetLabel $r7d }
    }
} catch {}

# ── 3. Grava log ─────────────────────────────────────────────────────────────
$turnTotal = $inputTokens + $outputTokens
$pct5h = [int]($util5h * 100)
$pct7d = [int]($util7d * 100)

$logLine = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | turno_in=$inputTokens | turno_out=$outputTokens | sessao=${pct5h}% | semana=${pct7d}%"
$logLine | Add-Content -Path (Join-Path $PSScriptRoot "token-usage.log") -ErrorAction SilentlyContinue

# ── 4. Monta e envia toast com barras de progresso ───────────────────────────
$titleText = "Claude Code - Limites Pro"

if ($hasTokenData) {
    $turnText = "Turno: $(Format-Num $inputTokens) in + $(Format-Num $outputTokens) out = $(Format-Num $turnTotal)"
    if ($cacheRead -gt 0) { $turnText += "  |  cache: $(Format-Num $cacheRead)" }
} else {
    $turnText = "Resposta concluida"
}

# Valores de progresso clampados entre 0 e 1
$val5h = [math]::Min([math]::Max($util5h, 0.001), 1.0)
$val7d = [math]::Min([math]::Max($util7d, 0.001), 1.0)

$label5h = if ($reset5h) { "Sessao (5h) - $reset5h" } else { "Sessao atual (5h)" }
$label7d  = if ($reset7d) { "Semana (7d) - $reset7d"  } else { "Semana (7d)" }

if ($hasLimits) {
    $toastXml = @"
<toast duration="short">
    <visual>
        <binding template="ToastGeneric">
            <text>$titleText</text>
            <text>$turnText</text>
            <progress title="$label5h" value="$val5h" status="${pct5h}% usado" valueStringOverride="${pct5h}%" />
            <progress title="$label7d"  value="$val7d"  status="${pct7d}% usado" valueStringOverride="${pct7d}%" />
        </binding>
    </visual>
</toast>
"@
} else {
    $toastXml = @"
<toast duration="short">
    <visual>
        <binding template="ToastGeneric">
            <text>$titleText</text>
            <text>$turnText</text>
        </binding>
    </visual>
</toast>
"@
}

try {
    $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]

    $xmlDoc = New-Object Windows.Data.Xml.Dom.XmlDocument
    $xmlDoc.LoadXml($toastXml)

    $toast = New-Object Windows.UI.Notifications.ToastNotification $xmlDoc
    $AppId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($AppId).Show($toast)
} catch {}
