#!/bin/bash

# Store Provisioning Platform - Complete Project Generator
# This script creates all necessary files for the platform

set -e

echo "🚀 Generating Store Provisioning Platform..."

BASE_DIR="/home/claude/store-provisioning-platform"
cd "$BASE_DIR"

# Create directory structure
echo "📁 Creating directory structure..."
mkdir -p src/dashboard/{src,public}
mkdir -p src/api/src
mkdir -p src/orchestrator/src
mkdir -p helm/store-platform/{templates,charts}
mkdir -p scripts
mkdir -p docs

echo "✅ Directory structure created"
echo "📝 Project structure ready at: $BASE_DIR"
echo ""
echo "Next steps:"
echo "1. Review the generated files"
echo "2. Build Docker images: ./scripts/build-images.sh"
echo "3. Deploy locally: ./scripts/local-setup.sh"
echo "4. Access dashboard: http://dashboard.local"

