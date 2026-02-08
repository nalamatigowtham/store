#!/bin/bash
# Setup production environment on k3s

set -e

echo "🚀 Setting up production Store Provisioning Platform..."
echo ""
echo "⚠️  Prerequisites:"
echo "   - k3s installed and running"
echo "   - DNS records pointed to this server"
echo "   - values-prod.yaml configured with your domain"
echo ""

read -p "Continue? (y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    exit 1
fi

# Build and push images (or pull from registry)
echo "🏗️  Building Docker images..."
./scripts/build-images.sh

# Optional: Tag and push to registry
# docker tag store-dashboard:latest your-registry/store-dashboard:latest
# docker push your-registry/store-dashboard:latest
# etc...

# Install Helm chart
echo "📦 Installing Helm chart..."
helm install store-platform ./helm/store-platform \
  -f ./helm/store-platform/values-prod.yaml \
  --create-namespace \
  --namespace store-platform

# Install cert-manager (optional but recommended)
read -p "Install cert-manager for TLS? (y/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "📦 Installing cert-manager..."
    kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.0/cert-manager.yaml
    
    kubectl wait --namespace cert-manager \
      --for=condition=ready pod \
      --all \
      --timeout=90s
    
    echo "✓ cert-manager installed"
fi

# Wait for pods
echo "⏳ Waiting for pods to be ready..."
kubectl wait --namespace store-platform \
  --for=condition=ready pod \
  --all \
  --timeout=300s

echo ""
echo "✅ Production setup complete!"
echo ""
echo "📋 Access your platform:"
echo "   Dashboard: https://dashboard.yourdomain.com"
echo "   API: https://api.yourdomain.com"
echo ""
echo "🔒 Remember to update secrets in values-prod.yaml!"
