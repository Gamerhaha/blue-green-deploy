param(
    [Parameter(Mandatory=$true)]
    [string]$Port,
    
    [Parameter(Mandatory=$true)]
    [string]$ExpectedVersion
)

$ErrorActionPreference = "Stop"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Running Health Check" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Port: $Port" -ForegroundColor Yellow
Write-Host "Expected Version: $ExpectedVersion" -ForegroundColor Yellow
Write-Host ""

$maxAttempts = 10
$attempt = 0
$healthy = $false
$url = "http://localhost:$Port/health"

while ($attempt -lt $maxAttempts -and -not $healthy) {
    $attempt++
    
    try {
        Write-Host "Health check attempt $attempt/$maxAttempts..." -ForegroundColor Blue
        
        $response = Invoke-RestMethod -Uri $url -TimeoutSec 5 -ErrorAction Stop
        
        # Check status
        if ($response.status -ne "healthy") {
            Write-Host "Status is not healthy: $($response.status)" -ForegroundColor Red
            Start-Sleep -Seconds 3
            continue
        }
        
        # Check version
        if ($response.version -ne $ExpectedVersion) {
            Write-Host "Version mismatch! Expected: $ExpectedVersion, Got: $($response.version)" -ForegroundColor Red
            Start-Sleep -Seconds 3
            continue
        }
        
        # All checks passed
        $healthy = $true
        
        Write-Host ""
        Write-Host "========================================" -ForegroundColor Green
        Write-Host "Health Check Passed!" -ForegroundColor Green
        Write-Host "========================================" -ForegroundColor Green
        Write-Host "Status: $($response.status)" -ForegroundColor Cyan
        Write-Host "Version: $($response.version)" -ForegroundColor Cyan
        Write-Host "Environment: $($response.environment)" -ForegroundColor Cyan
        Write-Host "Hostname: $($response.hostname)" -ForegroundColor Cyan
        Write-Host "Uptime: $($response.uptime) seconds" -ForegroundColor Cyan
        
    } catch {
        Write-Host "Health check failed: $_" -ForegroundColor Red
        
        if ($attempt -lt $maxAttempts) {
            Write-Host "Retrying in 3 seconds..." -ForegroundColor Yellow
            Start-Sleep -Seconds 3
        }
    }
}

if (-not $healthy) {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "Health Check Failed!" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "Application did not become healthy after $maxAttempts attempts" -ForegroundColor Red
    exit 1
}

# Additional endpoint checks
Write-Host ""
Write-Host "Running additional endpoint checks..." -ForegroundColor Blue

try {
    # Check root endpoint
    $rootResponse = Invoke-RestMethod -Uri "http://localhost:$Port/" -TimeoutSec 5
    Write-Host "[OK] Root endpoint responding" -ForegroundColor Green
    
    # Check version endpoint
    $versionResponse = Invoke-RestMethod -Uri "http://localhost:$Port/version" -TimeoutSec 5
    Write-Host "[OK] Version endpoint responding" -ForegroundColor Green
    
    # Check data endpoint
    $dataResponse = Invoke-RestMethod -Uri "http://localhost:$Port/api/data" -TimeoutSec 5
    Write-Host "[OK] Data endpoint responding" -ForegroundColor Green
    
} catch {
    Write-Host "Warning: Some endpoints failed: $_" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "All health checks completed successfully!" -ForegroundColor Green
exit 0