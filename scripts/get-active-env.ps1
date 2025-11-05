$ErrorActionPreference = "Stop"

try {
    # Try to get the current active environment from Nginx
    $response = Invoke-RestMethod -Uri "http://localhost:8080/health" -TimeoutSec 5 -ErrorAction SilentlyContinue
    
    if ($response -and $response.environment) {
        $environment = $response.environment.ToLower()
        
        # Validate environment
        if ($environment -eq "blue" -or $environment -eq "green") {
            Write-Output $environment
            exit 0
        }
    }
} catch {
    # If we can't determine from Nginx, check running containers
}

# Fallback: Check which containers are running
$blueRunning = docker ps --filter "name=app-blue" --format "{{.Names}}" 2>$null
$greenRunning = docker ps --filter "name=app-green" --format "{{.Names}}" 2>$null

if ($blueRunning -eq "app-blue" -and $greenRunning -ne "app-green") {
    Write-Output "blue"
} elseif ($greenRunning -eq "app-green" -and $blueRunning -ne "app-blue") {
    Write-Output "green"
} elseif ($blueRunning -eq "app-blue" -and $greenRunning -eq "app-green") {
    # Both running, check nginx config
    $nginxConfig = Get-Content "nginx.conf" -Raw -ErrorAction SilentlyContinue
    
    if ($nginxConfig -match "server app-green:3000") {
        Write-Output "green"
    } else {
        Write-Output "blue"
    }
} else {
    # Default to blue if nothing is running
    Write-Output "blue"
}

exit 0