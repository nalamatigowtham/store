#!/bin/bash
set -e

BASE="/home/claude/store-provisioning-platform"
cd "$BASE"

echo "🎯 Final

izing Store Provisioning Platform..."
echo ""

# Create Helm values files
cat > helm/store-platform/values.yaml << 'VALUES'
# Default values for store-platform
# This is a YAML-formatted file

global:
  domain: example.com
  environment: production

dashboard:
  image:
    repository: store-dashboard
    tag: latest
    pullPolicy: IfNotPresent
  replicas: 1
  service:
    type: ClusterIP
    port: 80
  ingress:
    enabled: true
    className: nginx
    host: dashboard.example.com
  resources:
    requests:
      cpu: 100m
      memory: 128Mi
    limits:
      cpu: 200m
      memory: 256Mi

api:
  image:
    repository: store-api
    tag: latest
    pullPolicy: IfNotPresent
  replicas: 1
  service:
    type: ClusterIP
    port: 8000
  ingress:
    enabled: true
    className: nginx
    host: api.example.com
  resources:
    requests:
      cpu: 200m
      memory: 256Mi
    limits:
      cpu: 500m
      memory: 512Mi

orchestrator:
  image:
    repository: store-orchestrator
    tag: latest
    pullPolicy: IfNotPresent
  replicas: 1
  concurrencyLimit: 5
  storeDomain: stores.example.com
  resources:
    requests:
      cpu: 100m
      memory: 128Mi
    limits:
      cpu: 200m
      memory: 256Mi

database:
  image:
    repository: postgres
    tag: 15-alpine
  persistence:
    enabled: true
    size: 10Gi
    storageClass: standard
  resources:
    requests:
      cpu: 200m
      memory: 512Mi
    limits:
      cpu: 500m
      memory: 1Gi

secrets:
  databasePassword: "changeme-generate-strong-password"
  jwtSecret: "changeme-jwt-secret"

ingress:
  enabled: true
  className: nginx
  tls:
    enabled: false
    email: admin@example.com
VALUES

echo "✓ Created values.yaml"

# values-local.yaml
cat > helm/store-platform/values-local.yaml << 'LOCALVALUES'
global:
  domain: local
  environment: local

dashboard:
  image:
    tag: latest
    pullPolicy: Never
  ingress:
    host: dashboard.local

api:
  image:
    tag: latest
    pullPolicy: Never
  ingress:
    host: api.local

orchestrator:
  image:
    tag: latest
    pullPolicy: Never
  storeDomain: local

database:
  persistence:
    storageClass: standard
    size: 5Gi

ingress:
  className: nginx
  tls:
    enabled: false
LOCALVALUES

echo "✓ Created values-local.yaml"

# values-prod.yaml
cat > helm/store-platform/values-prod.yaml << 'PRODVALUES'
global:
  domain: yourdomain.com
  environment: production

dashboard:
  replicas: 2
  image:
    pullPolicy: Always
  ingress:
    host: dashboard.yourdomain.com
  resources:
    requests:
      cpu: 100m
      memory: 128Mi
    limits:
      cpu: 500m
      memory: 512Mi

api:
  replicas: 2
  image:
    pullPolicy: Always
  ingress:
    host: api.yourdomain.com
  resources:
    requests:
      cpu: 200m
      memory: 256Mi
    limits:
      cpu: 1000m
      memory: 1Gi

orchestrator:
  image:
    pullPolicy: Always
  storeDomain: stores.yourdomain.com
  concurrencyLimit: 10

database:
  persistence:
    size: 20Gi
    storageClass: local-path
  resources:
    requests:
      cpu: 500m
      memory: 1Gi
    limits:
      cpu: 2000m
      memory: 2Gi

ingress:
  className: traefik  # k3s default
  tls:
    enabled: true
    email: admin@yourdomain.com
PRODVALUES

echo "✓ Created values-prod.yaml"

echo ""
echo "✅ All Helm values created"
echo "📦 Now creating template files..."

# This continues in part 2...
