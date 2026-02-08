# Store Provisioning Platform

A Kubernetes-native platform for provisioning and managing ecommerce stores (WooCommerce & MedusaJS) with a React dashboard.

## Features

- 🚀 **Automated Store Provisioning** - Deploy WooCommerce or MedusaJS stores with one click
- 🎯 **Multi-Tenant Isolation** - Each store runs in its own namespace with resource quotas
- 📊 **Real-time Dashboard** - Monitor store status, URLs, and metadata
- 🔒 **Security Hardened** - RBAC, non-root containers, NetworkPolicies, secret management
- 📈 **Horizontally Scalable** - API, orchestrator, and dashboard scale independently
- 🛡️ **Abuse Prevention** - Rate limiting, quotas, timeouts, audit logging
- 🔄 **Idempotent Operations** - Safe retries and automatic recovery
- 🌐 **Production Ready** - Same Helm charts work locally (Kind/k3d) and on VPS (k3s)

## Architecture Overview

```
┌─────────────────┐
│  React Dashboard│
│   (Port 3000)   │
└────────┬────────┘
         │
┌────────▼────────┐      ┌──────────────────┐
│   Backend API   │◄─────┤  PostgreSQL DB   │
│   (Port 8000)   │      │  (Store Metadata)│
└────────┬────────┘      └──────────────────┘
         │
┌────────▼─────────┐
│  Orchestrator    │
│  (K8s Controller)│
└────────┬─────────┘
         │
    ┌────▼────┐
    │  K8s API│
    └────┬────┘
         │
    ┌────▼──────────────────────────┐
    │  Store Namespaces             │
    │  ┌──────────┐  ┌──────────┐  │
    │  │WooCommerce│  │MedusaJS │  │
    │  │+ MySQL   │  │+ Postgres│  │
    │  └──────────┘  └──────────┘  │
    └───────────────────────────────┘
```

## Components

1. **Dashboard** (React + TypeScript + Vite)
   - View all stores and their status
   - Create new stores (WooCommerce/MedusaJS)
   - Delete stores
   - Real-time status updates

2. **Backend API** (Node.js + Express + TypeScript)
   - REST API for store management
   - PostgreSQL for metadata storage
   - Rate limiting and abuse prevention
   - Audit logging

3. **Orchestrator** (Node.js + TypeScript)
   - Kubernetes controller for store provisioning
   - Watches StoreRequest CRDs
   - Creates namespaces, deployments, services, ingress
   - Handles cleanup and failure recovery

4. **Store Engines**
   - **WooCommerce**: WordPress + WooCommerce + MySQL
   - **MedusaJS**: Medusa backend + PostgreSQL + Redis + Storefront

## Prerequisites

- Docker
- kubectl
- Helm 3.8+
- One of:
  - **Local**: Kind, k3d, or Minikube
  - **Production**: k3s on VPS

## Quick Start (Local)

### 1. Install Kind Cluster

```bash
# Install Kind (if not already installed)
# On macOS: brew install kind
# On Linux: 
curl -Lo ./kind https://kind.sigs.k8s.io/dl/v0.20.0/kind-linux-amd64
chmod +x ./kind
sudo mv ./kind /usr/local/bin/kind

# Create cluster with ingress support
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
```

### 2. Install NGINX Ingress Controller

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

# Wait for ingress controller to be ready
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=90s
```

### 3. Deploy Platform

```bash
# Install platform using Helm
helm install store-platform ./helm/store-platform \
  -f ./helm/store-platform/values-local.yaml \
  --create-namespace \
  --namespace store-platform

# Wait for all pods to be ready
kubectl wait --namespace store-platform \
  --for=condition=ready pod \
  --all \
  --timeout=300s
```

### 4. Setup Local DNS (Add to /etc/hosts)

```bash
echo "127.0.0.1 dashboard.local api.local" | sudo tee -a /etc/hosts
```

### 5. Access Dashboard

Open http://dashboard.local in your browser

**Default credentials** (change in production):
- No authentication in local mode (add your own if needed)

## Creating and Testing a Store

### Via Dashboard

1. Open http://dashboard.local
2. Click **"Create New Store"**
3. Enter store name (e.g., "my-shop")
4. Select engine: **WooCommerce** or **MedusaJS**
5. Click **Create**
6. Wait for status to change to **"Ready"** (2-5 minutes)
7. Click on the store URL to open storefront

### Via API (curl)

```bash
# Create WooCommerce store
curl -X POST http://api.local/api/stores \
  -H "Content-Type: application/json" \
  -d '{
    "name": "my-woo-store",
    "engine": "woocommerce"
  }'

# Create MedusaJS store
curl -X POST http://api.local/api/stores \
  -H "Content-Type: application/json" \
  -d '{
    "name": "my-medusa-store",
    "engine": "medusa"
  }'

# List all stores
curl http://api.local/api/stores

# Get store details
curl http://api.local/api/stores/my-woo-store

# Delete store
curl -X DELETE http://api.local/api/stores/my-woo-store
```

## Testing End-to-End Order Flow

### WooCommerce

1. **Access Store**
   - Storefront: `http://my-woo-store.local`
   - Admin: `http://my-woo-store.local/wp-admin`
   - Default admin credentials: `admin` / `admin123`

2. **Place Order**
   - Browse storefront
   - Add product to cart (sample products are pre-loaded)
   - Go to checkout
   - Fill in billing details
   - Select "Cash on Delivery" payment
   - Click "Place Order"

3. **Verify Order**
   - Login to WP Admin
   - Go to WooCommerce → Orders
   - See your order listed

### MedusaJS

1. **Access Store**
   - Storefront: `http://my-medusa-store.local`
   - Admin: `http://my-medusa-store.local/app`
   - Default admin credentials: `admin@medusa-test.com` / `supersecret`

2. **Add Products (First Time)**
   - Login to admin
   - Go to Products → Click "New Product"
   - Add a sample product

3. **Place Order**
   - Go to storefront
   - Add product to cart
   - Go to checkout
   - Enter shipping information
   - Complete order

4. **Verify Order**
   - Login to admin panel
   - Go to Orders
   - See your order listed

## Production Deployment (VPS with k3s)

### 1. Install k3s

```bash
# On your VPS
curl -sfL https://get.k3s.io | sh -

# Get kubeconfig
sudo cat /var/lib/rancher/k3s/server/node-token
sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
```

### 2. Setup DNS

Point these domains to your VPS IP:
- `dashboard.yourdomain.com`
- `api.yourdomain.com`
- `*.stores.yourdomain.com` (wildcard for stores)

### 3. Deploy with Production Values

```bash
# Create production values file
cat > values-prod-custom.yaml <<EOF
global:
  domain: yourdomain.com
  environment: production
  
ingress:
  enabled: true
  className: traefik  # k3s default
  tls:
    enabled: true
    email: your-email@example.com

database:
  persistence:
    storageClass: local-path  # k3s default

dashboard:
  ingress:
    host: dashboard.yourdomain.com

api:
  ingress:
    host: api.yourdomain.com

orchestrator:
  storeIngress:
    domain: stores.yourdomain.com

secrets:
  databasePassword: "CHANGE_ME_STRONG_PASSWORD"
  jwtSecret: "CHANGE_ME_JWT_SECRET"
EOF

# Install with production values
helm install store-platform ./helm/store-platform \
  -f ./helm/store-platform/values-prod.yaml \
  -f values-prod-custom.yaml \
  --create-namespace \
  --namespace store-platform
```

### 4. Enable TLS (Optional but Recommended)

```bash
# Install cert-manager
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.0/cert-manager.yaml

# Wait for cert-manager
kubectl wait --namespace cert-manager \
  --for=condition=ready pod \
  --all \
  --timeout=90s

# Certificate will be auto-provisioned via ingress annotations
```

## Configuration

### Key Helm Values

```yaml
# values-local.yaml (development)
global:
  domain: local
  environment: local

ingress:
  className: nginx
  tls:
    enabled: false

database:
  persistence:
    storageClass: standard

# values-prod.yaml (production)
global:
  domain: yourdomain.com
  environment: production

ingress:
  className: traefik
  tls:
    enabled: true
    email: admin@yourdomain.com

database:
  persistence:
    storageClass: local-path
    size: 20Gi

api:
  replicas: 2
  resources:
    requests:
      cpu: 200m
      memory: 256Mi
    limits:
      cpu: 500m
      memory: 512Mi

orchestrator:
  replicas: 1
  resources:
    requests:
      cpu: 100m
      memory: 128Mi
```

### Store Resource Quotas

Each store namespace gets:
- **CPU Request**: 100m (WooCommerce), 200m (MedusaJS)
- **CPU Limit**: 500m (WooCommerce), 1000m (MedusaJS)
- **Memory Request**: 256Mi (WooCommerce), 512Mi (MedusaJS)
- **Memory Limit**: 512Mi (WooCommerce), 1Gi (MedusaJS)
- **Storage**: 2Gi (WooCommerce), 5Gi (MedusaJS)
- **Max Pods**: 10

## Security Features

### RBAC

- Platform components run with least-privilege ServiceAccounts
- Orchestrator has limited permissions (create/delete in store namespaces only)
- No cluster-admin access required

### Network Policies

- Each store namespace has deny-by-default NetworkPolicy
- Only required ingress/egress traffic allowed
- Store-to-store communication blocked

### Secret Management

- All secrets stored in Kubernetes Secrets
- No hardcoded credentials in code
- Database passwords auto-generated
- Secrets mounted as files (not env vars where possible)

### Container Hardening

- All containers run as non-root user
- Read-only root filesystem where possible
- Capabilities dropped
- Security contexts enforced

## Scaling

### Horizontal Scaling

```bash
# Scale API
kubectl scale deployment store-api -n store-platform --replicas=3

# Scale Dashboard
kubectl scale deployment store-dashboard -n store-platform --replicas=2

# Orchestrator should remain at 1 replica (leader election not implemented)
```

### Provisioning Throughput

- Orchestrator processes stores concurrently (default: 5 concurrent provisions)
- Adjustable via `CONCURRENCY_LIMIT` env var
- Database connection pool: 20 connections

### Stateful Constraints

- Each store has dedicated PVC for database
- PVCs are retained on store deletion (manual cleanup option available)
- Database backups recommended for production

## Abuse Prevention

### Rate Limiting

- API rate limit: 100 requests per 15 minutes per IP
- Store creation limit: 10 stores per hour per user
- Global limit: 100 concurrent store provisions

### Quotas

- Max stores per user: 5 (configurable)
- Max total stores: 100 (configurable)
- Provisioning timeout: 10 minutes
- Idle store cleanup: 7 days (optional)

### Audit Logging

All actions logged with:
- Timestamp
- User/IP
- Action (create/delete)
- Store name
- Result (success/failure)

View logs:
```bash
kubectl logs -n store-platform deployment/store-api -f
kubectl logs -n store-platform deployment/store-orchestrator -f
```

## Observability

### Metrics

Platform exposes Prometheus-compatible metrics at `/metrics`:
- `store_creation_total` - Total stores created
- `store_creation_duration_seconds` - Provisioning duration
- `store_deletion_total` - Total stores deleted
- `store_creation_failures_total` - Failed provisions
- `active_stores` - Currently active stores

### Health Checks

- **Liveness**: `/health/live` - Process is alive
- **Readiness**: `/health/ready` - Ready to serve traffic

### Logging

Structured JSON logs with levels:
- `INFO` - Normal operations
- `WARN` - Recoverable issues
- `ERROR` - Failures requiring attention

## Troubleshooting

### Store stuck in "Provisioning"

```bash
# Check orchestrator logs
kubectl logs -n store-platform deployment/store-orchestrator -f

# Check store namespace
kubectl get all -n store-<store-name>

# Check events
kubectl get events -n store-<store-name> --sort-by='.lastTimestamp'
```

### Store shows "Failed"

```bash
# Get failure reason
curl http://api.local/api/stores/<store-name>

# Check pod logs
kubectl logs -n store-<store-name> deployment/<store-name>-wordpress
kubectl logs -n store-<store-name> deployment/<store-name>-medusa-backend
```

### Can't access store URL

```bash
# Check ingress
kubectl get ingress -n store-<store-name>

# Check DNS/hosts file
cat /etc/hosts | grep <store-name>

# Check ingress controller
kubectl get pods -n ingress-nginx
```

### Database connection issues

```bash
# Check database pod
kubectl get pods -n store-<store-name> | grep db

# Check database logs
kubectl logs -n store-<store-name> statefulset/<store-name>-mysql
kubectl logs -n store-<store-name> statefulset/<store-name>-postgres
```

## Cleanup

### Delete Single Store

```bash
# Via API
curl -X DELETE http://api.local/api/stores/<store-name>

# Or via kubectl
kubectl delete namespace store-<store-name>
```

### Uninstall Platform

```bash
# Delete all stores first
kubectl get namespaces | grep '^store-' | awk '{print $1}' | xargs kubectl delete namespace

# Uninstall Helm release
helm uninstall store-platform -n store-platform

# Delete namespace
kubectl delete namespace store-platform
```

### Delete Kind Cluster

```bash
kind delete cluster
```

## Upgrade/Rollback

### Upgrade Platform

```bash
# Pull latest changes
git pull origin main

# Upgrade with Helm
helm upgrade store-platform ./helm/store-platform \
  -f ./helm/store-platform/values-local.yaml \
  -n store-platform

# Or with production values
helm upgrade store-platform ./helm/store-platform \
  -f ./helm/store-platform/values-prod.yaml \
  -n store-platform
```

### Rollback

```bash
# View history
helm history store-platform -n store-platform

# Rollback to previous version
helm rollback store-platform -n store-platform

# Rollback to specific revision
helm rollback store-platform 2 -n store-platform
```

### Upgrade Store Version

Currently stores use pinned image versions. To upgrade:

1. Update image tags in orchestrator code
2. Redeploy orchestrator
3. Recreate stores (or implement in-place upgrade logic)

## Project Structure

```
.
├── README.md                      # This file
├── SYSTEM_DESIGN.md              # Architecture and design decisions
├── helm/
│   └── store-platform/           # Helm chart
│       ├── Chart.yaml
│       ├── values.yaml           # Default values
│       ├── values-local.yaml     # Local development
│       ├── values-prod.yaml      # Production
│       └── templates/            # K8s manifests
├── src/
│   ├── dashboard/                # React frontend
│   │   ├── src/
│   │   ├── Dockerfile
│   │   └── package.json
│   ├── api/                      # Backend API
│   │   ├── src/
│   │   ├── Dockerfile
│   │   └── package.json
│   └── orchestrator/             # K8s controller
│       ├── src/
│       ├── Dockerfile
│       └── package.json
├── scripts/
│   ├── local-setup.sh            # Local dev setup
│   ├── prod-setup.sh             # Production setup
│   └── build-images.sh           # Build Docker images
└── docs/
    ├── API.md                    # API documentation
    └── DEMO_SCRIPT.md            # Demo video guide
```

## Development

### Local Development Setup

```bash
# Install dependencies for all components
cd src/dashboard && npm install
cd ../api && npm install
cd ../orchestrator && npm install

# Run locally (outside Kubernetes)
# Terminal 1: Start API
cd src/api && npm run dev

# Terminal 2: Start dashboard
cd src/dashboard && npm run dev

# Terminal 3: Start orchestrator
cd src/orchestrator && npm run dev
```

### Build Docker Images

```bash
# Build all images
./scripts/build-images.sh

# Or build individually
docker build -t store-dashboard:latest src/dashboard
docker build -t store-api:latest src/api
docker build -t store-orchestrator:latest src/orchestrator

# Load into Kind
kind load docker-image store-dashboard:latest
kind load docker-image store-api:latest
kind load docker-image store-orchestrator:latest
```

## Contributing

1. Fork the repository
2. Create feature branch (`git checkout -b feature/amazing-feature`)
3. Commit changes (`git commit -m 'Add amazing feature'`)
4. Push to branch (`git push origin feature/amazing-feature`)
5. Open Pull Request

## License

MIT License - see LICENSE file for details

## Support

For issues and questions:
- GitHub Issues: [your-repo/issues]
- Documentation: See `docs/` directory
- Demo Video: [your-video-link]

## Acknowledgments

- Kubernetes community
- Helm project
- WooCommerce & MedusaJS teams
