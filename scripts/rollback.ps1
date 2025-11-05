param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('blue', 'green')]
    [string]$FailedEnvironment
)

$ErrorActionPreference = "Stop"

Write-Host "========================================" -ForegroundColor Red
Write-Host "INITIATING ROLLBACK" -ForegroundColor Red
Write-Host "========================================" -ForegroundColor Red
Write-Host "Failed Environment: $FailedEnvironment" -ForegroundColor Yellow
Write-Host ""

$successfulEnvironment = if ($FailedEnvironment -eq "blue") { "green" } else { "blue" }
$successfulContainer = "app-$successfulEnvironment"

try {
    # Check if the successful environment is still running
    Write-Host "Checking status of $successfulEnvironment environment..." -ForegroundColor Blue
    $containerStatus = docker ps --filter "name=$successfulContainer" --format "{{.Status}}" 2>$null
    
    if ([string]::IsNullOrEmpty($containerStatus)) {
        throw "Previous environment container is not running. Cannot rollback!"
    }
    
    Write-Host "Previous environment is running: $containerStatus" -ForegroundColor Green
    
    # Verify the previous environment is healthy
    Write-Host ""
    Write-Host "Verifying health of $successfulEnvironment environment..." -ForegroundColor Blue
    
    $port = if ($successfulEnvironment -eq "blue") { "3001" } else { "3002" }
    $response = Invoke-RestMethod -Uri "http://localhost:$port/health" -TimeoutSec 5
    
    if ($response.status -ne "healthy") {
        throw "Previous environment is not healthy!"
    }
    
    Write-Host "Previous environment is healthy" -ForegroundColor Green
    
    # Switch traffic back
    Write-Host ""
    Write-Host "Switching traffic back to $successfulEnvironment environment..." -ForegroundColor Blue
    
    & "./scripts/switch-traffic.ps1" -TargetEnvironment $successfulEnvironment -TargetPort $port
    
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to switch traffic back"
    }
    
    # Stop and remove failed container
    Write-Host ""
    Write-Host "Cleaning up failed deployment..." -ForegroundColor Blue
    $failedContainer = "app-$FailedEnvironment"
    
    docker stop $failedContainer 2>$null | Out-Null
    docker rm $failedContainer 2>$null | Out-Null
    
    Write-Host "Failed container removed" -ForegroundColor Green
    
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Rollback Successful!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Active Environment: $successfulEnvironment" -ForegroundColor Cyan
    Write-Host "Traffic restored to working version" -ForegroundColor Cyan
    
    exit 0
    
} catch {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "ROLLBACK FAILED - CRITICAL!" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "Error: $_" -ForegroundColor Red
    Write-Host ""
    Write-Host "MANUAL INTERVENTION REQUIRED!" -ForegroundColor Red
    Write-Host "Please check both environments and Nginx configuration manually." -ForegroundColor Yellow
    
    exit 1
}