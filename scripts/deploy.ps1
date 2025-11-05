param(
    [Parameter(Mandatory=$true)]
    [string]$Environment,
    
    [Parameter(Mandatory=$true)]
    [string]$Version,
    
    [Parameter(Mandatory=$true)]
    [string]$Port,
    
    [Parameter(Mandatory=$true)]
    [string]$DockerImage
)

$ErrorActionPreference = "Stop"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Starting Deployment" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Environment: $Environment" -ForegroundColor Yellow
Write-Host "Version: $Version" -ForegroundColor Yellow
Write-Host "Port: $Port" -ForegroundColor Yellow
Write-Host "Docker Image: $DockerImage" -ForegroundColor Yellow
Write-Host ""

# Container name
$containerName = "app-$Environment"

try {
    # Check if container exists
    Write-Host "Checking for existing container..." -ForegroundColor Blue
    $existingContainer = docker ps -a --filter "name=$containerName" --format "{{.Names}}" 2>$null
    
    if ($existingContainer -eq $containerName) {
        Write-Host "Stopping and removing existing container: $containerName" -ForegroundColor Yellow
        docker stop $containerName 2>$null | Out-Null
        docker rm $containerName 2>$null | Out-Null
        Write-Host "Container removed successfully" -ForegroundColor Green
    } else {
        Write-Host "No existing container found" -ForegroundColor Gray
    }
    
    # Pull the latest image
    Write-Host ""
    Write-Host "Pulling Docker image: $DockerImage" -ForegroundColor Blue
    docker pull $DockerImage
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to pull Docker image"
    }
    Write-Host "Image pulled successfully" -ForegroundColor Green
    
    # Start new container
    Write-Host ""
    Write-Host "Starting new container..." -ForegroundColor Blue
    docker run -d `
        --name $containerName `
        --network blue-green-deployment_app-network `
        -p "${Port}:3000" `
        -e "PORT=3000" `
        -e "APP_VERSION=$Version" `
        -e "ENVIRONMENT=$Environment" `
        --restart unless-stopped `
        $DockerImage
    
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to start container"
    }
    
    Write-Host "Container started successfully" -ForegroundColor Green
    
    # Wait for container to be ready
    Write-Host ""
    Write-Host "Waiting for container to be ready..." -ForegroundColor Blue
    $maxAttempts = 30
    $attempt = 0
    $ready = $false
    
    while ($attempt -lt $maxAttempts -and -not $ready) {
        Start-Sleep -Seconds 2
        $attempt++
        
        try {
            $response = Invoke-RestMethod -Uri "http://localhost:$Port/health" -TimeoutSec 2 -ErrorAction SilentlyContinue
            if ($response.status -eq "healthy") {
                $ready = $true
                Write-Host "Container is ready! (Attempt $attempt/$maxAttempts)" -ForegroundColor Green
            }
        } catch {
            Write-Host "Waiting for container... (Attempt $attempt/$maxAttempts)" -ForegroundColor Gray
        }
    }
    
    if (-not $ready) {
        throw "Container failed to become ready within timeout period"
    }
    
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Deployment Successful!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Green
    Write-Host "Container: $containerName" -ForegroundColor Cyan
    Write-Host "Version: $Version" -ForegroundColor Cyan
    Write-Host "Port: $Port" -ForegroundColor Cyan
    
    exit 0
    
} catch {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "Deployment Failed!" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "Error: $_" -ForegroundColor Red
    
    # Cleanup on failure
    Write-Host ""
    Write-Host "Cleaning up failed deployment..." -ForegroundColor Yellow
    docker stop $containerName 2>$null | Out-Null
    docker rm $containerName 2>$null | Out-Null
    
    exit 1
}