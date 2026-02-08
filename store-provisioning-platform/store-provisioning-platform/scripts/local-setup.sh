#!/bin/bash
# Setup local development environment with Kind

set -e

echo "🚀 Setting up local Store Provisioning Platform..."
echo ""

# Check if kind cluster exists
if ! kind get clusters | grep -q "kind"; then
    echo "📦 Creating Kind cluster..."
    cat <<EOF | kind create cluster --config=-
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
  kubeadmConfigPatches:
  - |
    kind: InitConfiguration
    nodeRegistration:
      kubeletExtraArgs:
        node-labels: "ingress-ready=true"
  extraPortMappings:
  - containerPort: 80
    hostPort: 80
    protocol: TCP
  - containerPort: 443
    hostPort: 443
    protocol: TCP
EOF
else
    echo "✓ Kind cluster already exists"
fi

# Install NGINX ingress
echo "📦 Installing NGINX Ingress Controller..."
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

# Wait for ingress controller
echo "⏳ Waiting for ingress controller..."
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=90s

# Build images
echo "🏗️  Building Docker images..."
./scripts/build-images.sh

# Load images into Kind
echo "📦 Loading images into Kind..."
kind load docker-image store-dashboard:latest
kind load docker-image store-api:latest
kind load docker-image store-orchestrator:latest

# Install Helm chart
echo "📦 Installing Helm chart..."
helm install store-platform ./helm/store-platform \
  -f ./helm/store-platform/values-local.yaml \
  --create-namespace \
  --namespace store-platform

# Wait for pods
echo "⏳ Waiting for pods to be ready..."
kubectl wait --namespace store-platform \
  --for=condition=ready pod \
  --all \
  --timeout=300s

echo ""
echo "✅ Local setup complete!"
echo ""
echo "📋 Next steps:"
echo "1. Add to /etc/hosts:"
echo "   echo \"127.0.0.1 dashboard.local api.local\" | sudo tee -a /etc/hosts"
echo ""
echo "2. Access dashboard:"
echo "   http://dashboard.local"
echo ""
echo "3. Try creating a store!"
