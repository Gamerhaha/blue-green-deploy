pipeline {
    agent any
    
    environment {
        DOCKER_HUB_REPO = 'nebalsugin/blue-green-demo'
        DOCKER_HUB_CREDENTIALS = credentials('dockerhub-credentials')
        APP_VERSION = "${env.BUILD_NUMBER}"
        BLUE_PORT = '3001'
        GREEN_PORT = '3002'
        NGINX_PORT = '8080'
    }
    
    stages {
        stage('Checkout') {
            steps {
                echo 'Checking out code...'
                checkout scm
            }
        }
        
        stage('Build Docker Image') {
            steps {
                script {
                    echo "Building Docker image version ${APP_VERSION}..."
                    bat """
                        docker build -t ${DOCKER_HUB_REPO}:${APP_VERSION} ^
                        -t ${DOCKER_HUB_REPO}:latest ^
                        --build-arg APP_VERSION=${APP_VERSION} .
                    """
                }
            }
        }
        
        stage('Push to Docker Hub') {
            steps {
                script {
                    echo 'Logging in to Docker Hub...'
                    bat """
                        echo %DOCKER_HUB_CREDENTIALS_PSW% | docker login -u %DOCKER_HUB_CREDENTIALS_USR% --password-stdin
                    """
                    
                    echo 'Pushing images...'
                    bat """
                        docker push ${DOCKER_HUB_REPO}:${APP_VERSION}
                        docker push ${DOCKER_HUB_REPO}:latest
                    """
                }
            }
        }
        
        stage('Determine Target Environment') {
            steps {
                script {
                    echo 'Determining active environment...'
                    def activeEnv = bat(
                        script: 'powershell -ExecutionPolicy Bypass -File scripts/get-active-env.ps1',
                        returnStdout: true
                    ).trim()
                    
                    env.ACTIVE_ENV = activeEnv
                    env.TARGET_ENV = (activeEnv == 'blue') ? 'green' : 'blue'
                    env.TARGET_PORT = (env.TARGET_ENV == 'blue') ? env.BLUE_PORT : env.GREEN_PORT
                    
                    echo "Active Environment: ${env.ACTIVE_ENV}"
                    echo "Target Environment: ${env.TARGET_ENV}"
                }
            }
        }
        
        stage('Deploy to Inactive Environment') {
            steps {
                script {
                    echo "Deploying version ${APP_VERSION} to ${env.TARGET_ENV} environment..."
                    bat """
                        powershell -ExecutionPolicy Bypass -File scripts/deploy.ps1 ^
                        -Environment ${env.TARGET_ENV} ^
                        -Version ${APP_VERSION} ^
                        -Port ${env.TARGET_PORT} ^
                        -DockerImage ${DOCKER_HUB_REPO}:${APP_VERSION}
                    """
                }
            }
        }
        
        stage('Health Check') {
            steps {
                script {
                    echo "Running health check on ${env.TARGET_ENV} environment..."
                    bat """
                        powershell -ExecutionPolicy Bypass -File scripts/health-check.ps1 ^
                        -Port ${env.TARGET_PORT} ^
                        -ExpectedVersion ${APP_VERSION}
                    """
                }
            }
        }
        
        stage('Switch Traffic') {
            steps {
                script {
                    echo "Switching traffic to ${env.TARGET_ENV} environment..."
                    bat """
                        powershell -ExecutionPolicy Bypass -File scripts/switch-traffic.ps1 ^
                        -TargetEnvironment ${env.TARGET_ENV} ^
                        -TargetPort ${env.TARGET_PORT}
                    """
                }
            }
        }
        
        stage('Verify Deployment') {
            steps {
                script {
                    echo 'Verifying deployment through Nginx...'
                    sleep(time: 5, unit: 'SECONDS')
                    bat """
                        powershell -ExecutionPolicy Bypass -File scripts/health-check.ps1 ^
                        -Port ${env.NGINX_PORT} ^
                        -ExpectedVersion ${APP_VERSION}
                    """
                }
            }
        }
    }
    
    post {
        success {
            echo 'Deployment successful!'
            echo "New version ${APP_VERSION} is now serving traffic on ${env.TARGET_ENV} environment."
        }
        failure {
            script {
                echo 'Deployment failed! Rolling back...'
                bat """
                    powershell -ExecutionPolicy Bypass -File scripts/rollback.ps1 ^
                    -FailedEnvironment ${env.TARGET_ENV}
                """
            }
        }
        always {
            echo 'Cleaning up...'
            bat 'docker logout'
        }
    }
}