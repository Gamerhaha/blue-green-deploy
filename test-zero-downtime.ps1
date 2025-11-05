param(
    [int]$DurationSeconds = 60,
    [int]$RequestsPerSecond = 5
)

$ErrorActionPreference = "Continue"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Zero-Downtime Deployment Test" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Duration: $DurationSeconds seconds" -ForegroundColor Yellow
Write-Host "Requests per second: $RequestsPerSecond" -ForegroundColor Yellow
Write-Host "Total requests: $($DurationSeconds * $RequestsPerSecond)" -ForegroundColor Yellow
Write-Host ""
Write-Host "This script will continuously hit the application" -ForegroundColor White
Write-Host "while you perform a deployment to verify zero-downtime." -ForegroundColor White
Write-Host ""

$url = "http://localhost:8080/"
$startTime = Get-Date
$endTime = $startTime.AddSeconds($DurationSeconds)

$stats = @{
    TotalRequests = 0
    SuccessfulRequests = 0
    FailedRequests = 0
    Versions = @{}
    Environments = @{}
    ResponseTimes = @()
}

Write-Host "Starting continuous requests..." -ForegroundColor Green
Write-Host "Press Ctrl+C to stop early" -ForegroundColor Gray
Write-Host ""

$sleepMs = [math]::Round(1000 / $RequestsPerSecond)

while ((Get-Date) -lt $endTime) {
    $stats.TotalRequests++
    
    try {
        $requestStart = Get-Date
        $response = Invoke-RestMethod -Uri $url -TimeoutSec 3 -ErrorAction Stop
        $requestEnd = Get-Date
        $responseTime = ($requestEnd - $requestStart).TotalMilliseconds
        
        $stats.SuccessfulRequests++
        $stats.ResponseTimes += $responseTime
        
        # Track versions
        $version = $response.version
        if (-not $stats.Versions.ContainsKey($version)) {
            $stats.Versions[$version] = 0
            Write-Host "New version detected: $version" -ForegroundColor Cyan
        }
        $stats.Versions[$version]++
        
        # Track environments
        $environment = $response.environment
        if (-not $stats.Environments.ContainsKey($environment)) {
            $stats.Environments[$environment] = 0
            Write-Host "New environment detected: $environment" -ForegroundColor Cyan
        }
        $stats.Environments[$environment]++
        
        # Display progress every 10 requests
        if ($stats.TotalRequests % 10 -eq 0) {
            $elapsed = ((Get-Date) - $startTime).TotalSeconds
            $successRate = [math]::Round(($stats.SuccessfulRequests / $stats.TotalRequests) * 100, 2)
            Write-Host ("[{0:000}s] Requests: {1} | Success: {2} ({3}%) | Failed: {4} | Env: {5} | Ver: {6} | RT: {7}ms" -f `
                $elapsed, `
                $stats.TotalRequests, `
                $stats.SuccessfulRequests, `
                $successRate, `
                $stats.FailedRequests, `
                $environment, `
                $version, `
                [math]::Round($responseTime, 0)) -ForegroundColor White
        }
        
    } catch {
        $stats.FailedRequests++
        Write-Host "Request failed: $_" -ForegroundColor Red
    }
    
    Start-Sleep -Milliseconds $sleepMs
}

# Calculate statistics
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Test Results" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$successRate = [math]::Round(($stats.SuccessfulRequests / $stats.TotalRequests) * 100, 2)
$failureRate = [math]::Round(($stats.FailedRequests / $stats.TotalRequests) * 100, 2)

Write-Host "Total Requests: $($stats.TotalRequests)" -ForegroundColor White
Write-Host "Successful: $($stats.SuccessfulRequests) ($successRate%)" -ForegroundColor Green
Write-Host "Failed: $($stats.FailedRequests) ($failureRate%)" -ForegroundColor $(if ($stats.FailedRequests -eq 0) { "Green" } else { "Red" })
Write-Host ""

if ($stats.ResponseTimes.Count -gt 0) {
    $avgResponseTime = [math]::Round(($stats.ResponseTimes | Measure-Object -Average).Average, 2)
    $minResponseTime = [math]::Round(($stats.ResponseTimes | Measure-Object -Minimum).Minimum, 2)
    $maxResponseTime = [math]::Round(($stats.ResponseTimes | Measure-Object -Maximum).Maximum, 2)
    
    Write-Host "Response Times:" -ForegroundColor White
    Write-Host "  Average: ${avgResponseTime}ms" -ForegroundColor Cyan
    Write-Host "  Minimum: ${minResponseTime}ms" -ForegroundColor Cyan
    Write-Host "  Maximum: ${maxResponseTime}ms" -ForegroundColor Cyan
    Write-Host ""
}

Write-Host "Versions Seen:" -ForegroundColor White
foreach ($version in $stats.Versions.Keys | Sort-Object) {
    $count = $stats.Versions[$version]
    $percentage = [math]::Round(($count / $stats.SuccessfulRequests) * 100, 2)
    Write-Host "  $version : $count requests ($percentage%)" -ForegroundColor Cyan
}
Write-Host ""

Write-Host "Environments Seen:" -ForegroundColor White
foreach ($env in $stats.Environments.Keys | Sort-Object) {
    $count = $stats.Environments[$env]
    $percentage = [math]::Round(($count / $stats.SuccessfulRequests) * 100, 2)
    Write-Host "  $env : $count requests ($percentage%)" -ForegroundColor Cyan
}
Write-Host ""

# Final verdict
Write-Host "========================================" -ForegroundColor Cyan
if ($stats.FailedRequests -eq 0) {
    Write-Host "ZERO-DOWNTIME ACHIEVED! [SUCCESS]" -ForegroundColor Green
    Write-Host "All requests were successful during the test period." -ForegroundColor Green
} else {
    Write-Host "DOWNTIME DETECTED! [FAILURE]" -ForegroundColor Red
    Write-Host "$($stats.FailedRequests) requests failed during the test period." -ForegroundColor Red
}
Write-Host "========================================" -ForegroundColor Cyan