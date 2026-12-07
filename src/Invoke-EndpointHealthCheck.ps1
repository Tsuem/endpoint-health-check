[CmdletBinding()]
param (
    [string]$ConfigPath = (Join-Path $PSScriptRoot "..\config\thresholds.json"),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot "..\reports")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not (Test-Path -Path $ConfigPath)) {
    throw "No se encontro el archivo de configuracion en: $ConfigPath"
}

$config = Get-Content -Path $ConfigPath -Raw | ConvertFrom-Json
if (-not (Test-Path -Path $OutputDirectory)) {
    New-Item -Path $OutputDirectory -ItemType Directory -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$logPath = Join-Path $OutputDirectory "health-check_$timestamp.log"
$jsonPath = Join-Path $OutputDirectory "health-check_$timestamp.json"
[bool]$hasWarnings = $false

function Write-Log {
    param ([string]$Level, [string]$Message)
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    Add-Content -Path $logPath -Value $line -Encoding UTF8
    Write-Output $line
}

Write-Log -Level "INFO" -Message "Iniciando diagnostico en host: $env:COMPUTERNAME"

# 1. Disco C:
$disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'"
$freePercent = [math]::Round(($disk.FreeSpace / $disk.Size) * 100, 2)
if ($freePercent -lt $config.minFreeDiskPercent) {
    $diskStatus = "WARN"
    $hasWarnings = $true
} else {
    $diskStatus = "OK"
}
Write-Log -Level $diskStatus -Message "Disco C: libre $freePercent% (umbral minimo: $($config.minFreeDiskPercent)%)"

# 2. Memoria RAM
$os = Get-CimInstance -ClassName Win32_OperatingSystem
$totalMemMB = [math]::Round($os.TotalVisibleMemorySize / 1KB, 0)
$freeMemMB = [math]::Round($os.FreePhysicalMemory / 1KB, 0)
$usedMemPercent = [math]::Round((($totalMemMB - $freeMemMB) / $totalMemMB) * 100, 2)
if ($usedMemPercent -gt $config.maxMemoryUsedPercent) {
    $memStatus = "WARN"
    $hasWarnings = $true
} else {
    $memStatus = "OK"
}
Write-Log -Level $memStatus -Message "Memoria en uso: $usedMemPercent% ($freeMemMB MB libres de $totalMemMB MB)"

# 3. Servicios clave
$serviceResults = foreach ($svcName in $config.criticalServices) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($null -eq $svc) {
        $hasWarnings = $true
        Write-Log -Level "WARN" -Message "Servicio no encontrado: $svcName"
        [PSCustomObject]@{ Name = $svcName; Status = "NOT_FOUND"; StartType = "N/A" }
    } else {
        if ($svc.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Running) {
            $hasWarnings = $true
            Write-Log -Level "WARN" -Message "Servicio '$svcName' en estado: $($svc.Status)"
        }
        [PSCustomObject]@{ Name = $svc.Name; Status = $svc.Status.ToString(); StartType = $svc.StartType.ToString() }
    }
}

# 4. Conectividad basica (ICMP)
$pingResults = foreach ($target in $config.pingTargets) {
    $reachable = Test-Connection -ComputerName $target -Count 2 -Quiet
    if (-not $reachable) {
        $hasWarnings = $true
        Write-Log -Level "WARN" -Message "Sin respuesta ICMP hacia: $target"
    }
    [PSCustomObject]@{ Target = $target; Reachable = $reachable }
}

# 5. Resolucion DNS
$dnsDomains = if ($config.PSObject.Properties.Name -contains "dnsTestDomains") {
    $config.dnsTestDomains
} else {
    @("www.google.com")
}

$dnsResults = foreach ($domain in $dnsDomains) {
    try {
        $records = Resolve-DnsName -Name $domain -Type A -ErrorAction Stop
        $ips = @($records | Where-Object { $_.Type -eq "A" } | Select-Object -ExpandProperty IPAddress)
        if ($ips.Count -eq 0) {
            $hasWarnings = $true
            Write-Log -Level "WARN" -Message "Resolucion DNS sin registros A para: $domain"
        }
        [PSCustomObject]@{
            Domain    = $domain
            Resolved  = ($ips.Count -gt 0)
            Addresses = $ips
            Error     = $null
        }
    } catch {
        $hasWarnings = $true
        Write-Log -Level "WARN" -Message "Fallo resolucion DNS para '$domain': $($_.Exception.Message)"
        [PSCustomObject]@{
            Domain    = $domain
            Resolved  = $false
            Addresses = @()
            Error     = $_.Exception.Message
        }
    }
}

$overallStatus = if ($hasWarnings) { "WARN" } else { "OK" }
$exitCode = if ($hasWarnings) { 1 } else { 0 }

$report = [PSCustomObject]@{
    GeneratedAt   = (Get-Date).ToString("o")
    ComputerName  = $env:COMPUTERNAME
    OverallStatus = $overallStatus
    ExitCode      = $exitCode
    DiskC         = [PSCustomObject]@{
        FreePercent = $freePercent
        FreeGB      = [math]::Round($disk.FreeSpace / 1GB, 2)
        TotalGB     = [math]::Round($disk.Size / 1GB, 2)
        Status      = $diskStatus
    }
    Memory        = [PSCustomObject]@{
        UsedPercent = $usedMemPercent
        FreeMB      = $freeMemMB
        TotalMB     = $totalMemMB
        Status      = $memStatus
    }
    Services      = $serviceResults
    NetworkPing   = $pingResults
    DnsResolution = $dnsResults
}

$report | ConvertTo-Json -Depth 4 | Set-Content -Path $jsonPath -Encoding UTF8
Write-Log -Level "INFO" -Message "Reporte JSON guardado en: $jsonPath"
Write-Log -Level "INFO" -Message "Finalizado con estado global: $overallStatus (ExitCode: $exitCode)"

exit $exitCode