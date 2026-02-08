#!/bin/bash
# Build Docker images for all components

set -e

echo "🏗️  Building Docker images..."

# Build dashboard
echo "📦 Building dashboard..."
docker build -t store-dashboard:latest src/dashboard

# Build API
echo "📦 Building API..."
docker build -t store-api:latest src/api

# Build orchestrator
echo "📦 Building orchestrator..."
docker build -t store-orchestrator:latest src/orchestrator

echo ""
echo "✅ All images built successfully!"
echo ""
echo "Images:"
echo "  - store-dashboard:latest"
echo "  - store-api:latest"
echo "  - store-orchestrator:latest"
