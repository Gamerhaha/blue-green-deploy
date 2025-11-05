param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('blue', 'green')]
    [string]$TargetEnvironment,
    
    [Parameter(Mandatory=$true)]
    [string]$TargetPort
)

$ErrorActionPreference = "Stop"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Switching Traffic" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Target Environment: $TargetEnvironment" -ForegroundColor Yellow
Write-Host "Target Port: $TargetPort" -ForegroundColor Yellow
Write-Host ""

$nginxConfigFile = "nginx.conf"
$nginxContainer = "nginx-lb"

try {
    # Verify target container is running
    Write-Host "Verifying target container..." -ForegroundColor Blue
    $targetContainer = "app-$TargetEnvironment"
    $containerStatus = docker ps --filter "name=$targetContainer" --format "{{.Status}}" 2>$null
    
    if ([string]::IsNullOrEmpty($containerStatus)) {
        throw "Target container $targetContainer is not running"
    }
    
    Write-Host "Target container is running: $containerStatus" -ForegroundColor Green
    
    # Verify target container is healthy
    Write-Host ""
    Write-Host "Verifying target container health..." -ForegroundColor Blue
    try {
        $healthResponse = Invoke-RestMethod -Uri "http://localhost:$TargetPort/health" -TimeoutSec 5
        if ($healthResponse.status -ne "healthy") {
            throw "Target container is not healthy"
        }
        Write-Host "Target container is healthy" -ForegroundColor Green
    } catch {
        throw "Target container failed health check: $_"
    }
    
    # Read current nginx configuration
    Write-Host ""
    Write-Host "Reading current Nginx configuration..." -ForegroundColor Blue
    
    if (-not (Test-Path $nginxConfigFile)) {
        throw "Nginx configuration file not found: $nginxConfigFile"
    }
    
    $nginxConfig = Get-Content $nginxConfigFile -Raw
    
    # Determine server configuration based on target
    if ($TargetEnvironment -eq "blue") {
        $serverConfig = "server app-blue:3000 max_fails=3 fail_timeout=30s;"
        Write-Host "Switching to Blue environment (app-blue:3000)" -ForegroundColor Yellow
    } else {
        $serverConfig = "server app-green:3000 max_fails=3 fail_timeout=30s;"
        Write-Host "Switching to Green environment (app-green:3000)" -ForegroundColor Yellow
    }
    
    # Update upstream configuration
    Write-Host ""
    Write-Host "Updating Nginx configuration..." -ForegroundColor Blue
    
    $updatedConfig = $nginxConfig -replace 'upstream backend \{[^}]+\}', @"
upstream backend {
        # Switched to $TargetEnvironment environment
        $serverConfig
    }
"@
    
    # Backup current configuration
    $backupFile = "nginx.conf.backup"
    Copy-Item -Path $nginxConfigFile -Destination $backupFile -Force
    Write-Host "Created backup: $backupFile" -ForegroundColor Gray
    
    # Save updated configuration
    Set-Content -Path $nginxConfigFile -Value $updatedConfig -NoNewline
    Write-Host "Configuration file updated" -ForegroundColor Green
    
    # Restart nginx container (this will pick up the new config from volume mount)
    Write-Host ""
    Write-Host "Restarting Nginx container (brief interruption, ~2 seconds)..." -ForegroundColor Blue
    
    docker restart $nginxContainer
    
    if ($LASTEXITCODE -ne 0) {
        # Restore backup
        Copy-Item -Path $backupFile -Destination $nginxConfigFile -Force
        throw "Failed to restart Nginx container"
    }
    
    Write-Host "Nginx container restarted" -ForegroundColor Green
    
    # Wait for nginx to be ready
    Write-Host ""
    Write-Host "Waiting for Nginx to be ready..." -ForegroundColor Blue
    $maxWait = 30
    $waited = 0
    $ready = $false
    
    while ($waited -lt $maxWait -and -not $ready) {
        Start-Sleep -Seconds 1
        $waited++
        
        try {
            $testResponse = Invoke-RestMethod -Uri "http://localhost:8080/health" -TimeoutSec 2 -ErrorAction SilentlyContinue
            if ($testResponse) {
                $ready = $true
                Write-Host "Nginx is ready! (Waited $waited seconds)" -ForegroundColor Green
            }
        } catch {
            Write-Host "Waiting... ($waited/$maxWait)" -ForegroundColor Gray
        }
    }
    
    if (-not $ready) {
        # Restore backup
        Copy-Item -Path $backupFile -Destination $nginxConfigFile -Force
        throw "Nginx did not become ready within timeout period"
    }
    
    # Verify the switch
    Write-Host ""
    Write-Host "Verifying traffic switch..." -ForegroundColor Blue
    Start-Sleep -Seconds 1
    
    $response = Invoke-RestMethod -Uri "http://localhost:8080/health" -TimeoutSec 5
    
    if ($response.environment -ne $TargetEnvironment) {
        Write-Host "Warning: Environment mismatch. Expected $TargetEnvironment, got $($response.environment)" -ForegroundColor Yellow
        Write-Host "This might indicate a configuration issue. Please verify manually." -ForegroundColor Yellow
    } else {
        Write-Host "Traffic successfully switched to $TargetEnvironment environment!" -ForegroundColor Green
    }
    
    # Clean up backup
    Remove-Item -Path $backupFile -Force -ErrorAction SilentlyContinue
    
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Traffic Switch Successful!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Active Environment: $($response.environment)" -ForegroundColor Cyan
    Write-Host "Version: $($response.version)" -ForegroundColor Cyan
    Write-Host "Hostname: $($response.hostname)" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Note: There was a brief interruption (~2 seconds) during Nginx restart." -ForegroundColor Yellow
    Write-Host "For true zero-downtime, consider using multiple Nginx instances with a load balancer." -ForegroundColor Yellow
    
    exit 0
    
} catch {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "Traffic Switch Failed!" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "Error: $_" -ForegroundColor Red
    
    # Try to restore backup if it exists
    if (Test-Path $backupFile) {
        Write-Host ""
        Write-Host "Attempting to restore backup configuration..." -ForegroundColor Yellow
        Copy-Item -Path $backupFile -Destination $nginxConfigFile -Force
        docker restart $nginxContainer 2>$null | Out-Null
        Write-Host "Backup restored" -ForegroundColor Green
        Remove-Item -Path $backupFile -Force -ErrorAction SilentlyContinue
    }
    
    exit 1
}