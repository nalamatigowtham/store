# System Design & Architecture

## Overview

The Store Provisioning Platform is a Kubernetes-native multi-tenant SaaS platform that automates the deployment and management of ecommerce stores. The system is designed with production requirements in mind: security, scalability, reliability, and operational excellence.

## Architecture Principles

### 1. Cloud-Native Design
- **Kubernetes-first**: All components designed to run on Kubernetes
- **Container-based**: Everything runs in containers with proper resource limits
- **Declarative**: Desired state managed through Kubernetes resources
- **Resilient**: Self-healing with health checks and automatic restarts

### 2. Multi-Tenancy & Isolation
- **Namespace-per-store**: Complete isolation between stores
- **Resource quotas**: Prevent noisy neighbor problems
- **Network policies**: Network-level isolation
- **Secret isolation**: Each store has its own secrets

### 3. Security by Default
- **Least privilege**: RBAC with minimal required permissions
- **Non-root containers**: All containers run as unprivileged users
- **Secret management**: No hardcoded credentials
- **Network isolation**: Deny-by-default with explicit allows

### 4. Horizontal Scalability
- **Stateless components**: API and dashboard scale horizontally
- **Concurrent provisioning**: Orchestrator handles multiple stores in parallel
- **Database connection pooling**: Efficient resource usage
- **Load balancing**: Traffic distributed across replicas

## Component Architecture

### High-Level Data Flow

```
User → Dashboard → API → PostgreSQL (metadata)
                    ↓
              Orchestrator
                    ↓
            Kubernetes API
                    ↓
        Store Namespace Created
                    ↓
    [Deployment + StatefulSet + Service + Ingress + NetworkPolicy]
                    ↓
        Store becomes accessible
```

### Component Details

#### 1. Dashboard (React + TypeScript + Vite)

**Responsibilities:**
- User interface for store management
- Real-time status updates (polling)
- Form validation and user feedback
- Responsive design

**Technology Stack:**
- React 18 with TypeScript
- Vite for fast dev/build
- Tailwind CSS for styling
- Axios for API calls

**Scaling:**
- Stateless - can scale horizontally
- Served via NGINX
- CDN-friendly (static assets)

**Security:**
- Content Security Policy headers
- XSS protection
- HTTPS-only in production

#### 2. Backend API (Node.js + Express + TypeScript)

**Responsibilities:**
- REST API for CRUD operations on stores
- Input validation and sanitization
- Rate limiting and abuse prevention
- Audit logging
- Database operations (PostgreSQL)
- Orchestrator communication

**Endpoints:**
- `POST /api/stores` - Create store
- `GET /api/stores` - List stores
- `GET /api/stores/:name` - Get store details
- `DELETE /api/stores/:name` - Delete store
- `GET /health/live` - Liveness probe
- `GET /health/ready` - Readiness probe
- `GET /metrics` - Prometheus metrics

**Technology Stack:**
- Node.js 20 LTS
- Express.js
- TypeScript
- PostgreSQL with pg library
- Express-rate-limit for rate limiting
- Prom-client for metrics

**Scaling:**
- Stateless - scales horizontally
- Connection pooling (20 connections per instance)
- Sticky sessions not required

**Database Schema:**
```sql
CREATE TABLE stores (
  id SERIAL PRIMARY KEY,
  name VARCHAR(255) UNIQUE NOT NULL,
  engine VARCHAR(50) NOT NULL,  -- 'woocommerce' or 'medusa'
  status VARCHAR(50) NOT NULL,   -- 'provisioning', 'ready', 'failed'
  store_url VARCHAR(255),
  admin_url VARCHAR(255),
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW(),
  error_message TEXT,
  namespace VARCHAR(255),
  user_id VARCHAR(255),          -- For future multi-user support
  metadata JSONB                 -- Additional store-specific data
);

CREATE TABLE audit_logs (
  id SERIAL PRIMARY KEY,
  timestamp TIMESTAMP DEFAULT NOW(),
  user_id VARCHAR(255),
  ip_address VARCHAR(45),
  action VARCHAR(50),            -- 'create', 'delete'
  resource_type VARCHAR(50),     -- 'store'
  resource_name VARCHAR(255),
  status VARCHAR(50),            -- 'success', 'failure'
  error_message TEXT,
  metadata JSONB
);

CREATE INDEX idx_stores_name ON stores(name);
CREATE INDEX idx_stores_status ON stores(status);
CREATE INDEX idx_audit_logs_timestamp ON audit_logs(timestamp);
CREATE INDEX idx_audit_logs_user_id ON audit_logs(user_id);
```

**Rate Limiting:**
- Global: 100 requests per 15 minutes per IP
- Store creation: 10 stores per hour
- Configurable via environment variables

**Error Handling:**
- Validation errors: 400 Bad Request
- Not found: 404 Not Found
- Rate limit exceeded: 429 Too Many Requests
- Server errors: 500 Internal Server Error
- All errors logged with context

#### 3. Orchestrator (Node.js + TypeScript + @kubernetes/client-node)

**Responsibilities:**
- Watch database for new store requests
- Create Kubernetes resources for stores
- Monitor provisioning progress
- Update store status in database
- Handle cleanup on deletion
- Idempotent operations
- Failure recovery

**Provisioning Flow:**

```
1. Poll database for stores with status='provisioning'
2. For each store:
   a. Check if namespace exists (idempotency)
   b. Create namespace (if not exists)
   c. Create ResourceQuota
   d. Create LimitRange
   e. Create NetworkPolicy
   f. Create secrets (DB passwords, etc.)
   g. Create PVCs
   h. Create StatefulSets (databases)
   i. Wait for databases to be ready
   j. Create Deployments (app servers)
   k. Create Services
   l. Create Ingress
   m. Run initialization jobs (if needed)
   n. Wait for all pods ready
   o. Update status='ready' in database
3. Handle failures:
   - Retry transient errors
   - Mark as 'failed' after max retries
   - Log detailed error messages
```

**Technology Stack:**
- Node.js 20 LTS
- TypeScript
- @kubernetes/client-node (official K8s client)
- PostgreSQL client

**Idempotency:**
- All operations check for existing resources
- Uses `kubectl apply` semantics
- Safe to retry on failure
- Safe to restart mid-provision

**Concurrency:**
- Processes up to 5 stores concurrently (configurable)
- Each store provisioned in isolated context
- Database connection pooling
- Graceful shutdown on SIGTERM

**Resource Templates:**

WooCommerce Store:
```yaml
# Namespace: store-<name>
# Resources:
- MySQL StatefulSet (1 replica, 2Gi PVC)
- WordPress Deployment (1 replica)
- MySQL Service (ClusterIP)
- WordPress Service (ClusterIP)
- Ingress (HTTP)
- NetworkPolicy (deny-by-default)
- Secrets (DB credentials, WP keys)
- ResourceQuota (CPU, memory, storage limits)
- LimitRange (default requests/limits)
```

MedusaJS Store:
```yaml
# Namespace: store-<name>
# Resources:
- PostgreSQL StatefulSet (1 replica, 5Gi PVC)
- Redis Deployment (1 replica)
- Medusa Backend Deployment (1 replica)
- Medusa Storefront Deployment (1 replica)
- PostgreSQL Service (ClusterIP)
- Redis Service (ClusterIP)
- Medusa Backend Service (ClusterIP)
- Medusa Storefront Service (ClusterIP)
- Ingress (HTTP, routes to storefront and /app to admin)
- NetworkPolicy (deny-by-default)
- Secrets (DB credentials, JWT secret, etc.)
- ResourceQuota
- LimitRange
- Job (database migration)
- Job (seed data)
```

**Cleanup Guarantees:**
- Delete namespace (cascades to all resources)
- Wait for namespace deletion to complete
- Update database status
- Option to retain PVCs (for data recovery)
- Audit log entry created

**Failure Handling:**
- Transient errors: Retry up to 3 times with exponential backoff
- Permanent errors: Mark as failed, log error message
- Timeout: 10 minutes per store provisioning
- Partial failure: Clean up created resources
- Recovery: On restart, resume in-progress provisions

#### 4. PostgreSQL Database

**Responsibilities:**
- Store metadata for all stores
- Audit logs
- User data (future)

**Configuration:**
- StatefulSet with 1 replica
- 10Gi PVC (production)
- Connection pooling in API
- Regular backups (production)

**High Availability (Production):**
- Primary-replica setup
- Automated failover
- Point-in-time recovery
- Off-site backups

### Store Components

#### WooCommerce Store

**Components:**
1. **MySQL Database** (StatefulSet)
   - Image: mysql:8.0
   - Storage: 2Gi PVC
   - Resources: 100m CPU, 256Mi RAM
   - Non-root user (mysql:mysql)

2. **WordPress + WooCommerce** (Deployment)
   - Image: wordpress:6.4-php8.2-apache
   - WooCommerce installed via init script
   - Resources: 200m CPU, 512Mi RAM
   - Non-root user (www-data)
   - Volume: wp-content persistent

3. **Ingress**
   - Routes traffic to WordPress service
   - Path: / → WordPress
   - TLS optional (cert-manager)

**Initialization:**
- WordPress setup via wp-cli
- WooCommerce plugin installation
- Sample products imported
- Admin user created

**URLs:**
- Storefront: `http://<store-name>.<domain>`
- Admin: `http://<store-name>.<domain>/wp-admin`

#### MedusaJS Store

**Components:**
1. **PostgreSQL Database** (StatefulSet)
   - Image: postgres:15-alpine
   - Storage: 5Gi PVC
   - Resources: 100m CPU, 256Mi RAM
   - Non-root user (postgres)

2. **Redis Cache** (Deployment)
   - Image: redis:7-alpine
   - Resources: 50m CPU, 128Mi RAM
   - Non-root user (redis)

3. **Medusa Backend** (Deployment)
   - Image: Custom (Medusa.js)
   - Resources: 200m CPU, 512Mi RAM
   - Non-root user
   - Database migrations on startup

4. **Medusa Storefront** (Deployment)
   - Image: Custom (Next.js starter)
   - Resources: 100m CPU, 256Mi RAM
   - Non-root user

5. **Ingress**
   - Routes traffic to storefront and backend
   - Path: / → Storefront
   - Path: /app → Admin UI
   - Path: /admin → API

**Initialization:**
- Database migration job
- Seed data job (sample products)
- Admin user creation

**URLs:**
- Storefront: `http://<store-name>.<domain>`
- Admin: `http://<store-name>.<domain>/app`
- API: `http://<store-name>.<domain>/admin`

## Security Architecture

### Defense in Depth

```
Layer 1: Network (Ingress + NetworkPolicy)
         ↓
Layer 2: RBAC (ServiceAccounts + Roles)
         ↓
Layer 3: Pod Security (SecurityContext)
         ↓
Layer 4: Container (Non-root + Read-only FS)
         ↓
Layer 5: Application (Input validation)
         ↓
Layer 6: Secret Management (K8s Secrets)
```

### RBAC Configuration

**Platform ServiceAccount (store-orchestrator)**
```yaml
permissions:
  - namespaces: [create, list, get, delete, watch]
  - resourcequotas: [create, list, get]
  - limitranges: [create, list, get]
  - networkpolicies: [create, list, get]
  - secrets: [create, list, get]
  - persistentvolumeclaims: [create, list, get, delete]
  - statefulsets: [create, list, get, delete]
  - deployments: [create, list, get, delete]
  - services: [create, list, get, delete]
  - ingresses: [create, list, get, delete]
  - jobs: [create, list, get, delete]
  - pods: [list, get, watch]  # For status checking

# Scoped to:
- Cluster-level for namespace operations
- Namespaced to store-* namespaces only
```

**Store ServiceAccount (per store)**
```yaml
permissions:
  - secrets: [get, list]  # Own namespace only
  - configmaps: [get, list]
  # No create/delete/update permissions
```

### NetworkPolicy Example

```yaml
# Default deny-all in store namespace
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-all
  namespace: store-<name>
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  - Egress

---
# Allow ingress from ingress controller
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-ingress
  namespace: store-<name>
spec:
  podSelector:
    matchLabels:
      app: wordpress  # or medusa-storefront
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: ingress-nginx
  policyTypes:
  - Ingress

---
# Allow egress to database
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-db-egress
  namespace: store-<name>
spec:
  podSelector:
    matchLabels:
      app: wordpress
  egress:
  - to:
    - podSelector:
        matchLabels:
          app: mysql
    ports:
    - protocol: TCP
      port: 3306
  - to:  # DNS
    - namespaceSelector:
        matchLabels:
          name: kube-system
    ports:
    - protocol: UDP
      port: 53
  policyTypes:
  - Egress
```

### Container Security

**SecurityContext:**
```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 1000
  runAsGroup: 1000
  fsGroup: 1000
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true  # Where possible
  capabilities:
    drop:
    - ALL
  seccompProfile:
    type: RuntimeDefault
```

### Secret Management

**Secrets Lifecycle:**
1. Generated by orchestrator during provisioning
2. Stored in Kubernetes Secrets
3. Mounted as volumes (not env vars)
4. Rotated on store recreation
5. Deleted with namespace

**Secret Types:**
- Database passwords (random 32-char)
- WordPress keys/salts (from WP API)
- JWT secrets (random 64-char)
- Admin credentials (configurable)

**No Hardcoded Secrets:**
- All secrets in Kubernetes Secrets
- Helm values support secret references
- External secret management supported (e.g., Vault)

## Scalability

### Horizontal Scaling Targets

| Component | Scales | Constraint | Max Replicas |
|-----------|--------|------------|--------------|
| Dashboard | Yes | Stateless | Unlimited |
| API | Yes | DB connections | ~10 (200 total connections) |
| Orchestrator | Limited | Single writer | 1 (leader election future) |
| Database | No | StatefulSet | 1 (replica set future) |

### Provisioning Throughput

**Current:**
- 5 concurrent store provisions
- ~2-3 minutes per WooCommerce store
- ~3-5 minutes per MedusaJS store
- Theoretical max: ~60-100 stores/hour

**Bottlenecks:**
1. Database readiness (largest factor)
2. Image pull times
3. Init container execution
4. Kubernetes API rate limits

**Improvements:**
1. Pre-pull images to nodes
2. Use faster storage class
3. Implement warm standby databases
4. Batch operations where possible
5. Add multiple orchestrator instances with work distribution

### Resource Planning

**Per Store:**
- WooCommerce: ~0.3 CPU, ~768Mi RAM, ~3Gi storage
- MedusaJS: ~0.5 CPU, ~1.5Gi RAM, ~7Gi storage

**Platform Overhead:**
- API: 0.2 CPU, 256Mi RAM
- Dashboard: 0.1 CPU, 128Mi RAM
- Orchestrator: 0.1 CPU, 128Mi RAM
- Platform DB: 0.2 CPU, 512Mi RAM

**Example Cluster Sizing:**
- 10 WooCommerce stores: 4 CPU, 10Gi RAM, 50Gi storage
- 10 MedusaJS stores: 6 CPU, 18Gi RAM, 100Gi storage
- Total with platform: 7-11 CPU, 20-30Gi RAM, 100-150Gi storage

## Reliability & Fault Tolerance

### Health Checks

**Liveness Probes:**
- API: HTTP GET /health/live (every 30s)
- Dashboard: HTTP GET / (every 30s)
- Orchestrator: HTTP GET /health/live (every 30s)

**Readiness Probes:**
- API: HTTP GET /health/ready (every 10s)
  - Checks: DB connection, K8s API access
- Dashboard: HTTP GET / (every 10s)
- Orchestrator: HTTP GET /health/ready (every 10s)
  - Checks: DB connection, K8s API access

**Startup Probes:**
- API: 30s timeout
- Orchestrator: 60s timeout (K8s client init)

### Failure Scenarios & Recovery

#### 1. API Pod Crash
- **Detection**: Liveness probe fails
- **Recovery**: Kubernetes restarts pod automatically
- **Impact**: In-flight requests fail, retried by client
- **Mitigation**: Multiple replicas, load balancing

#### 2. Orchestrator Crash During Provisioning
- **Detection**: Pod terminates
- **Recovery**: 
  1. Kubernetes restarts pod
  2. On startup, queries DB for 'provisioning' stores
  3. Resumes provisioning (idempotent operations)
- **Impact**: Provisioning delayed by restart time (~30s)
- **Mitigation**: Idempotent resource creation

#### 3. Database Unavailable
- **Detection**: Readiness probe fails
- **Recovery**: 
  1. Pods marked not ready (no traffic)
  2. Database recovers (manual or automatic)
  3. Pods reconnect automatically
- **Impact**: Platform unavailable during outage
- **Mitigation**: Database replication (production)

#### 4. Store Database Crash
- **Detection**: Application errors, readiness fails
- **Recovery**: StatefulSet controller restarts pod
- **Impact**: Store unavailable during restart (~1-2 min)
- **Mitigation**: PVC ensures data persistence

#### 5. Kubernetes Node Failure
- **Detection**: Node not ready
- **Recovery**: Pods rescheduled to healthy nodes
- **Impact**: Temporary unavailability during reschedule
- **Mitigation**: Multiple nodes, pod anti-affinity

#### 6. Network Partition
- **Detection**: Service mesh / network monitoring
- **Recovery**: Kubernetes re-routes traffic
- **Impact**: Depends on partition location
- **Mitigation**: NetworkPolicies, proper service configuration

### Idempotency Implementation

All orchestrator operations are idempotent:

```typescript
async createNamespace(name: string) {
  try {
    await k8s.createNamespace({ metadata: { name } });
  } catch (err) {
    if (err.statusCode === 409) {  // Already exists
      console.log(`Namespace ${name} already exists`);
      return;  // OK, continue
    }
    throw err;  // Real error
  }
}

async createResource(resource: any) {
  // Try to get existing resource
  const existing = await getResource(resource);
  
  if (existing) {
    // Update if needed (patch)
    await patchResource(resource);
  } else {
    // Create new
    await createResource(resource);
  }
}
```

## Abuse Prevention

### Multi-Layer Defense

1. **Rate Limiting** (API Gateway Level)
   - 100 requests per 15 minutes per IP
   - Sliding window algorithm
   - Returns 429 with Retry-After header

2. **Quotas** (Application Level)
   - Max 5 stores per user
   - Max 10 store creations per hour
   - Max 100 total active stores (platform-wide)

3. **Timeouts** (Orchestrator Level)
   - 10 minutes provisioning timeout per store
   - Stores marked as 'failed' after timeout
   - Resources cleaned up

4. **Resource Limits** (Kubernetes Level)
   - ResourceQuota per namespace
   - LimitRange for default values
   - Prevents resource exhaustion

5. **Audit Logging** (Observability)
   - All actions logged
   - Searchable audit trail
   - Anomaly detection possible

### Quota Enforcement

```typescript
// API checks before creating store
async canCreateStore(userId: string): Promise<boolean> {
  // Check user quota
  const userStores = await db.countStoresByUser(userId);
  if (userStores >= MAX_STORES_PER_USER) {
    throw new Error('User quota exceeded');
  }
  
  // Check platform quota
  const totalStores = await db.countActiveStores();
  if (totalStores >= MAX_TOTAL_STORES) {
    throw new Error('Platform quota exceeded');
  }
  
  // Check rate limit
  const recentCreations = await db.countRecentCreations(userId, '1 hour');
  if (recentCreations >= MAX_CREATIONS_PER_HOUR) {
    throw new Error('Rate limit exceeded');
  }
  
  return true;
}
```

### Blast Radius Limitation

**Namespace Isolation:**
- Each store in own namespace
- ResourceQuota prevents runaway resource usage
- NetworkPolicy prevents lateral movement
- Failure contained to single store

**Resource Limits:**
```yaml
# Per-namespace quota
hard:
  requests.cpu: "1"
  requests.memory: "2Gi"
  persistentvolumeclaims: "10"
  pods: "10"
  services: "10"
```

## Local vs Production

### Key Differences

| Aspect | Local (Kind/k3d) | Production (k3s/VPS) |
|--------|------------------|----------------------|
| Domain | *.local | *.yourdomain.com |
| Ingress | NGINX | Traefik (k3s default) |
| TLS | Disabled | cert-manager + Let's Encrypt |
| Storage | hostPath / local | Persistent volumes |
| Secrets | Simple passwords | Strong generated secrets |
| Replicas | 1 per component | 2-3 for API/Dashboard |
| Resources | Minimal | Production-grade |
| Monitoring | Logs only | Prometheus + Grafana |
| Backups | None | Automated daily backups |

### Helm Values Strategy

**values.yaml** (Base/Defaults)
```yaml
global:
  domain: example.com
  environment: production

dashboard:
  replicas: 1
  image:
    repository: store-dashboard
    tag: latest
```

**values-local.yaml** (Local Overrides)
```yaml
global:
  domain: local
  environment: local

ingress:
  tls:
    enabled: false

database:
  persistence:
    storageClass: standard
```

**values-prod.yaml** (Production Overrides)
```yaml
global:
  domain: yourdomain.com
  environment: production

api:
  replicas: 2

ingress:
  tls:
    enabled: true
    email: admin@yourdomain.com

database:
  persistence:
    size: 20Gi
    storageClass: fast-ssd
```

### Migration Path

**Local → Production:**
1. Setup k3s on VPS
2. Configure DNS records
3. Update values-prod.yaml with your domain
4. Deploy with Helm
5. Enable TLS with cert-manager
6. Setup backups
7. Configure monitoring

**No code changes required** - only Helm values.

## Observability

### Logging Strategy

**Structured Logging:**
```json
{
  "timestamp": "2024-02-07T10:30:00Z",
  "level": "INFO",
  "component": "orchestrator",
  "action": "provision_store",
  "store_name": "my-shop",
  "engine": "woocommerce",
  "status": "success",
  "duration_ms": 120000
}
```

**Log Aggregation:**
- Production: FluentD/Fluentbit → Elasticsearch → Kibana
- Local: kubectl logs -f

### Metrics

**Prometheus Metrics:**
- `store_creation_total{engine="woocommerce",status="success"}` 
- `store_creation_duration_seconds{engine="woocommerce"}`
- `store_deletion_total{status="success"}`
- `store_creation_failures_total{engine="woocommerce",reason="timeout"}`
- `active_stores{engine="woocommerce"}`
- `provisioning_queue_length`
- `api_request_duration_seconds{endpoint="/api/stores",method="POST"}`

**Dashboards:**
- Store creation rate over time
- Provisioning duration percentiles (p50, p95, p99)
- Failure rate and reasons
- Active stores by engine
- Resource utilization per namespace

### Tracing (Future)

- Distributed tracing with OpenTelemetry
- Trace provisioning flow end-to-end
- Identify bottlenecks

### Alerting (Production)

**Critical Alerts:**
- Platform component down > 5 min
- Database unavailable
- Provisioning failure rate > 10%
- Disk usage > 90%

**Warning Alerts:**
- High provisioning duration (> p95)
- API error rate > 1%
- Store quota near limit

## Trade-offs & Design Decisions

### 1. Namespace-per-Store vs Shared Namespace

**Chosen: Namespace-per-Store**

Pros:
- Strong isolation (RBAC, NetworkPolicy, ResourceQuota)
- Clean deletion (delete namespace = delete all)
- Easier multi-tenancy
- Security boundaries

Cons:
- More namespaces (K8s limit: 10k)
- Slightly more overhead
- More complex monitoring

**Rationale:** Security and isolation worth the overhead for a multi-tenant platform.

### 2. Polling vs Event-Driven Orchestrator

**Chosen: Polling**

Pros:
- Simpler implementation
- No message queue needed
- Easy to understand and debug
- Idempotent by nature

Cons:
- Slight delay (poll interval)
- DB load from polling

**Rationale:** Simplicity and reliability. Polling interval (5s) is acceptable for this use case. Can switch to event-driven (Kubernetes Operator pattern) later if needed.

### 3. StatefulSet vs Deployment for Databases

**Chosen: StatefulSet**

Pros:
- Stable network identity
- Ordered deployment
- Persistent storage per pod
- Designed for stateful workloads

Cons:
- More complex than Deployment
- Slower rollouts

**Rationale:** Databases are stateful - StatefulSet is the right primitive.

### 4. Single Orchestrator vs Leader Election

**Chosen: Single Orchestrator (v1), Leader Election (future)**

Pros (current):
- Simple to implement
- No coordination complexity
- Sufficient for small-medium scale

Cons:
- Single point of failure
- Can't scale horizontally

**Rationale:** Start simple. Leader election adds complexity that's not needed yet. Can add later with etcd/Consul or Kubernetes leader election.

### 5. Helm vs Kustomize

**Chosen: Helm (required by spec)**

Pros:
- Templating and value substitution
- Release management
- Rollback support
- Package distribution

Cons:
- Learning curve
- Template complexity

**Rationale:** Requirement. Helm is mature and widely adopted.

### 6. Embedded DB vs Separate StatefulSet

**Chosen: Separate StatefulSet per Store**

Pros:
- True isolation
- Independent scaling
- Failure isolation
- Easier backup/restore

Cons:
- More resource overhead
- Can't share connection pools

**Rationale:** Isolation and reliability trump efficiency in a multi-tenant system.

## Future Enhancements

### Short Term
1. **Authentication & Authorization**
   - User registration/login
   - JWT-based auth
   - Role-based access control

2. **Store Templates**
   - Pre-configured store setups
   - Industry-specific templates
   - Custom branding

3. **Backup & Restore**
   - Automated daily backups
   - Point-in-time recovery
   - Cross-store restore

### Medium Term
1. **Custom Domains**
   - Let users map their own domains
   - Automatic TLS provisioning
   - DNS validation

2. **Monitoring Dashboard**
   - Per-store metrics
   - Cost tracking
   - Performance insights

3. **Auto-scaling**
   - HPA for store components
   - Scale based on traffic
   - Cost optimization

### Long Term
1. **Multi-Region**
   - Deploy stores closer to customers
   - Geographic redundancy
   - Data residency compliance

2. **Marketplace**
   - Plugin/theme marketplace
   - One-click installations
   - Revenue sharing

3. **Advanced Features**
   - A/B testing
   - CDN integration
   - Advanced analytics

## Conclusion

This platform demonstrates production-ready Kubernetes architecture with a focus on:
- **Security** through defense-in-depth
- **Scalability** through horizontal scaling
- **Reliability** through health checks and idempotency
- **Operability** through observability and automation

The design balances simplicity with robustness, making it suitable for both local development and production deployment with minimal configuration changes.
