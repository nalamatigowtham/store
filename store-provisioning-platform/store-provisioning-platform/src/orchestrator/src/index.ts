import { KubeConfig, CoreV1Api, AppsV1Api, NetworkingV1Api, BatchV1Api, RbacAuthorizationV1Api } from '@kubernetes/client-node';
import { Pool } from 'pg';

// Database connection
const pool = new Pool({
  host: process.env.DB_HOST || 'store-postgresql',
  port: parseInt(process.env.DB_PORT || '5432'),
  database: process.env.DB_NAME || 'storeplatform',
  user: process.env.DB_USER || 'postgres',
  password: process.env.DB_PASSWORD || 'postgres',
  max: 10,
});

// Kubernetes clients
const kc = new KubeConfig();
kc.loadFromDefault();

const k8sApi = kc.makeApiClient(CoreV1Api);
const appsApi = kc.makeApiClient(AppsV1Api);
const networkingApi = kc.makeApiClient(NetworkingV1Api);
const batchApi = kc.makeApiClient(BatchV1Api);
const rbacApi = kc.makeApiClient(RbacAuthorizationV1Api);

const DOMAIN = process.env.DOMAIN || 'local';
const CONCURRENCY_LIMIT = parseInt(process.env.CONCURRENCY_LIMIT || '5');

interface Store {
  name: string;
  engine: 'woocommerce' | 'medusa';
  status: string;
  namespace: string;
}

console.log('🚀 Store Orchestrator starting...');
console.log(`   Domain: ${DOMAIN}`);
console.log(`   Concurrency: ${CONCURRENCY_LIMIT}`);

// Provision WooCommerce store
async function provisionWooCommerce(store: Store): Promise<void> {
  const namespace = store.namespace;
  const storeName = store.name;
  
  console.log(`📦 Provisioning WooCommerce: ${storeName}`);

  // Create namespace
  try {
    await k8sApi.createNamespace({
      metadata: { name: namespace, labels: { 'app': 'store', 'store-engine': 'woocommerce' } }
    });
  } catch (err: any) {
    if (err.statusCode !== 409) throw err; // Ignore if exists
  }

  // Create MySQL secret
  const mysqlPassword = generatePassword();
  await k8sApi.createNamespacedSecret(namespace, {
    metadata: { name: `${storeName}-mysql-secret` },
    stringData: {
      'mysql-root-password': mysqlPassword,
      'mysql-password': mysqlPassword,
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Create WordPress secret  
  await k8sApi.createNamespacedSecret(namespace, {
    metadata: { name: `${storeName}-wordpress-secret` },
    stringData: {
      'wordpress-db-password': mysqlPassword,
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // MySQL PVC
  await k8sApi.createNamespacedPersistentVolumeClaim(namespace, {
    metadata: { name: `${storeName}-mysql-pvc` },
    spec: {
      accessModes: ['ReadWriteOnce'],
      resources: { requests: { storage: '2Gi' } }
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // MySQL StatefulSet
  await appsApi.createNamespacedStatefulSet(namespace, {
    metadata: { name: `${storeName}-mysql` },
    spec: {
      serviceName: `${storeName}-mysql`,
      replicas: 1,
      selector: { matchLabels: { app: 'mysql', store: storeName } },
      template: {
        metadata: { labels: { app: 'mysql', store: storeName } },
        spec: {
          containers: [{
            name: 'mysql',
            image: 'mysql:8.0',
            env: [
              { name: 'MYSQL_ROOT_PASSWORD', valueFrom: { secretKeyRef: { name: `${storeName}-mysql-secret`, key: 'mysql-root-password' } } },
              { name: 'MYSQL_DATABASE', value: 'wordpress' },
              { name: 'MYSQL_USER', value: 'wordpress' },
              { name: 'MYSQL_PASSWORD', valueFrom: { secretKeyRef: { name: `${storeName}-mysql-secret`, key: 'mysql-password' } } },
            ],
            ports: [{ containerPort: 3306, name: 'mysql' }],
            volumeMounts: [{ name: 'data', mountPath: '/var/lib/mysql' }],
            resources: {
              requests: { cpu: '100m', memory: '256Mi' },
              limits: { cpu: '500m', memory: '512Mi' }
            }
          }],
          volumes: [{ name: 'data', persistentVolumeClaim: { claimName: `${storeName}-mysql-pvc` } }]
        }
      },
      volumeClaimTemplates: []
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // MySQL Service
  await k8sApi.createNamespacedService(namespace, {
    metadata: { name: `${storeName}-mysql` },
    spec: {
      selector: { app: 'mysql', store: storeName },
      ports: [{ port: 3306, targetPort: 3306 as any }],
      clusterIP: 'None'
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Wait for MySQL
  await waitForStatefulSet(namespace, `${storeName}-mysql`);

  // WordPress PVC
  await k8sApi.createNamespacedPersistentVolumeClaim(namespace, {
    metadata: { name: `${storeName}-wordpress-pvc` },
    spec: {
      accessModes: ['ReadWriteOnce'],
      resources: { requests: { storage: '1Gi' } }
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // WordPress Deployment
  await appsApi.createNamespacedDeployment(namespace, {
    metadata: { name: `${storeName}-wordpress` },
    spec: {
      replicas: 1,
      selector: { matchLabels: { app: 'wordpress', store: storeName } },
      template: {
        metadata: { labels: { app: 'wordpress', store: storeName } },
        spec: {
          containers: [{
            name: 'wordpress',
            image: 'wordpress:6.4-php8.2-apache',
            env: [
              { name: 'WORDPRESS_DB_HOST', value: `${storeName}-mysql` },
              { name: 'WORDPRESS_DB_USER', value: 'wordpress' },
              { name: 'WORDPRESS_DB_PASSWORD', valueFrom: { secretKeyRef: { name: `${storeName}-wordpress-secret`, key: 'wordpress-db-password' } } },
              { name: 'WORDPRESS_DB_NAME', value: 'wordpress' },
            ],
            ports: [{ containerPort: 80, name: 'http' }],
            volumeMounts: [{ name: 'wordpress-data', mountPath: '/var/www/html' }],
            resources: {
              requests: { cpu: '200m', memory: '512Mi' },
              limits: { cpu: '500m', memory: '1Gi' }
            },
            readinessProbe: {
              httpGet: { path: '/', port: 80 as any },
              initialDelaySeconds: 30,
              periodSeconds: 10
            }
          }],
          volumes: [{ name: 'wordpress-data', persistentVolumeClaim: { claimName: `${storeName}-wordpress-pvc` } }]
        }
      }
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // WordPress Service
  await k8sApi.createNamespacedService(namespace, {
    metadata: { name: `${storeName}-wordpress` },
    spec: {
      selector: { app: 'wordpress', store: storeName },
      ports: [{ port: 80, targetPort: 80 as any }]
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Ingress
  const storeUrl = `http://${storeName}.${DOMAIN}`;
  await networkingApi.createNamespacedIngress(namespace, {
    metadata: { 
      name: `${storeName}-ingress`,
      annotations: {
        'nginx.ingress.kubernetes.io/rewrite-target': '/',
      }
    },
    spec: {
      ingressClassName: 'nginx',
      rules: [{
        host: `${storeName}.${DOMAIN}`,
        http: {
          paths: [{
            path: '/',
            pathType: 'Prefix',
            backend: {
              service: {
                name: `${storeName}-wordpress`,
                port: { number: 80 }
              }
            }
          }]
        }
      }]
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Wait for deployment
  await waitForDeployment(namespace, `${storeName}-wordpress`);

  // Update store status
  await pool.query(
    'UPDATE stores SET status = $1, store_url = $2, admin_url = $3, updated_at = NOW() WHERE name = $4',
    ['ready', storeUrl, `${storeUrl}/wp-admin`, storeName]
  );

  console.log(`✅ WooCommerce store ready: ${storeName} -> ${storeUrl}`);
}

// Provision MedusaJS store
async function provisionMedusa(store: Store): Promise<void> {
  const namespace = store.namespace;
  const storeName = store.name;
  
  console.log(`📦 Provisioning MedusaJS: ${storeName}`);

  // Create namespace
  try {
    await k8sApi.createNamespace({
      metadata: { name: namespace, labels: { 'app': 'store', 'store-engine': 'medusa' } }
    });
  } catch (err: any) {
    if (err.statusCode !== 409) throw err;
  }

  // Secrets
  const dbPassword = generatePassword();
  const jwtSecret = generatePassword(64);
  const cookieSecret = generatePassword(32);

  await k8sApi.createNamespacedSecret(namespace, {
    metadata: { name: `${storeName}-medusa-secret` },
    stringData: {
      'db-password': dbPassword,
      'jwt-secret': jwtSecret,
      'cookie-secret': cookieSecret,
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // PostgreSQL PVC
  await k8sApi.createNamespacedPersistentVolumeClaim(namespace, {
    metadata: { name: `${storeName}-postgres-pvc` },
    spec: {
      accessModes: ['ReadWriteOnce'],
      resources: { requests: { storage: '5Gi' } }
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // PostgreSQL StatefulSet
  await appsApi.createNamespacedStatefulSet(namespace, {
    metadata: { name: `${storeName}-postgres` },
    spec: {
      serviceName: `${storeName}-postgres`,
      replicas: 1,
      selector: { matchLabels: { app: 'postgres', store: storeName } },
      template: {
        metadata: { labels: { app: 'postgres', store: storeName } },
        spec: {
          containers: [{
            name: 'postgres',
            image: 'postgres:15-alpine',
            env: [
              { name: 'POSTGRES_USER', value: 'medusa' },
              { name: 'POSTGRES_PASSWORD', valueFrom: { secretKeyRef: { name: `${storeName}-medusa-secret`, key: 'db-password' } } },
              { name: 'POSTGRES_DB', value: 'medusa' },
            ],
            ports: [{ containerPort: 5432, name: 'postgres' }],
            volumeMounts: [{ name: 'data', mountPath: '/var/lib/postgresql/data' }],
            resources: {
              requests: { cpu: '100m', memory: '256Mi' },
              limits: { cpu: '500m', memory: '512Mi' }
            }
          }],
          volumes: [{ name: 'data', persistentVolumeClaim: { claimName: `${storeName}-postgres-pvc` } }]
        }
      },
      volumeClaimTemplates: []
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // PostgreSQL Service
  await k8sApi.createNamespacedService(namespace, {
    metadata: { name: `${storeName}-postgres` },
    spec: {
      selector: { app: 'postgres', store: storeName },
      ports: [{ port: 5432, targetPort: 5432 as any }],
      clusterIP: 'None'
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  await waitForStatefulSet(namespace, `${storeName}-postgres`);

  // Redis Deployment
  await appsApi.createNamespacedDeployment(namespace, {
    metadata: { name: `${storeName}-redis` },
    spec: {
      replicas: 1,
      selector: { matchLabels: { app: 'redis', store: storeName } },
      template: {
        metadata: { labels: { app: 'redis', store: storeName } },
        spec: {
          containers: [{
            name: 'redis',
            image: 'redis:7-alpine',
            ports: [{ containerPort: 6379, name: 'redis' }],
            resources: {
              requests: { cpu: '50m', memory: '128Mi' },
              limits: { cpu: '200m', memory: '256Mi' }
            }
          }]
        }
      }
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Redis Service
  await k8sApi.createNamespacedService(namespace, {
    metadata: { name: `${storeName}-redis` },
    spec: {
      selector: { app: 'redis', store: storeName },
      ports: [{ port: 6379, targetPort: 6379 as any }]
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Medusa Backend Deployment - using the official medusa-admin image for simplicity
  await appsApi.createNamespacedDeployment(namespace, {
    metadata: { name: `${storeName}-medusa-backend` },
    spec: {
      replicas: 1,
      selector: { matchLabels: { app: 'medusa-backend', store: storeName } },
      template: {
        metadata: { labels: { app: 'medusa-backend', store: storeName } },
        spec: {
          initContainers: [{
            name: 'wait-for-db',
            image: 'busybox:latest',
            command: ['sh', '-c', `until nc -z ${storeName}-postgres 5432; do echo waiting for db; sleep 2; done`]
          }],
          containers: [{
            name: 'medusa',
            image: 'medusajs/medusa:latest',
            env: [
              { name: 'DATABASE_TYPE', value: 'postgres' },
              { name: 'DATABASE_URL', value: `postgres://medusa:$(cat /secrets/db-password)@${storeName}-postgres:5432/medusa` },
              { name: 'REDIS_URL', value: `redis://${storeName}-redis:6379` },
              { name: 'JWT_SECRET', valueFrom: { secretKeyRef: { name: `${storeName}-medusa-secret`, key: 'jwt-secret' } } },
              { name: 'COOKIE_SECRET', valueFrom: { secretKeyRef: { name: `${storeName}-medusa-secret`, key: 'cookie-secret' } } },
              { name: 'NPM_CONFIG_PRODUCTION', value: 'false' },
            ],
            ports: [{ containerPort: 9000, name: 'http' }],
            volumeMounts: [{ name: 'secrets', mountPath: '/secrets', readOnly: true }],
            resources: {
              requests: { cpu: '200m', memory: '512Mi' },
              limits: { cpu: '1000m', memory: '1Gi' }
            },
            readinessProbe: {
              httpGet: { path: '/health', port: 9000 as any },
              initialDelaySeconds: 60,
              periodSeconds: 10
            }
          }],
          volumes: [{ name: 'secrets', secret: { secretName: `${storeName}-medusa-secret` } }]
        }
      }
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Medusa Service
  await k8sApi.createNamespacedService(namespace, {
    metadata: { name: `${storeName}-medusa-backend` },
    spec: {
      selector: { app: 'medusa-backend', store: storeName },
      ports: [{ port: 9000, targetPort: 9000 as any }]
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  // Ingress
  const storeUrl = `http://${storeName}.${DOMAIN}`;
  await networkingApi.createNamespacedIngress(namespace, {
    metadata: { 
      name: `${storeName}-ingress`,
      annotations: {
        'nginx.ingress.kubernetes.io/rewrite-target': '/',
      }
    },
    spec: {
      ingressClassName: 'nginx',
      rules: [{
        host: `${storeName}.${DOMAIN}`,
        http: {
          paths: [{
            path: '/',
            pathType: 'Prefix',
            backend: {
              service: {
                name: `${storeName}-medusa-backend`,
                port: { number: 9000 }
              }
            }
          }]
        }
      }]
    }
  }).catch(e => { if (e.statusCode !== 409) throw e; });

  await waitForDeployment(namespace, `${storeName}-medusa-backend`);

  await pool.query(
    'UPDATE stores SET status = $1, store_url = $2, admin_url = $3, updated_at = NOW() WHERE name = $4',
    ['ready', storeUrl, `${storeUrl}/app`, storeName]
  );

  console.log(`✅ MedusaJS store ready: ${storeName} -> ${storeUrl}`);
}

// Delete store
async function deleteStore(store: Store): Promise<void> {
  console.log(`🗑️  Deleting store: ${store.name}`);
  
  try {
    await k8sApi.deleteNamespace(store.namespace);
    await pool.query('DELETE FROM stores WHERE name = $1', [store.name]);
    console.log(`✅ Store deleted: ${store.name}`);
  } catch (err: any) {
    console.error(`Failed to delete store ${store.name}:`, err.message);
    await pool.query('UPDATE stores SET status = $1, error_message = $2 WHERE name = $3', 
      ['failed', `Deletion failed: ${err.message}`, store.name]);
  }
}

// Helper functions
function generatePassword(length = 32): string {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  let result = '';
  for (let i = 0; i < length; i++) {
    result += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return result;
}

async function waitForStatefulSet(namespace: string, name: string, timeout = 300000): Promise<void> {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    try {
      const ss = await appsApi.readNamespacedStatefulSet(name, namespace);
      if (ss.body.status?.readyReplicas === ss.body.spec?.replicas) {
        return;
      }
    } catch (err) {
      // Continue waiting
    }
    await new Promise(r => setTimeout(r, 5000));
  }
  throw new Error(`Timeout waiting for StatefulSet ${name}`);
}

async function waitForDeployment(namespace: string, name: string, timeout = 300000): Promise<void> {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    try {
      const dep = await appsApi.readNamespacedDeployment(name, namespace);
      if (dep.body.status?.readyReplicas === dep.body.spec?.replicas) {
        return;
      }
    } catch (err) {
      // Continue waiting
    }
    await new Promise(r => setTimeout(r, 5000));
  }
  throw new Error(`Timeout waiting for Deployment ${name}`);
}

// Main reconciliation loop
async function reconcile(): Promise<void> {
  try {
    // Process provisioning stores
    const provisioningStores = await pool.query(
      `SELECT * FROM stores WHERE status = 'provisioning' LIMIT $1`,
      [CONCURRENCY_LIMIT]
    );

    for (const store of provisioningStores.rows) {
      try {
        if (store.engine === 'woocommerce') {
          await provisionWooCommerce(store);
        } else if (store.engine === 'medusa') {
          await provisionMedusa(store);
        }
      } catch (err: any) {
        console.error(`Provisioning failed for ${store.name}:`, err.message);
        await pool.query(
          'UPDATE stores SET status = $1, error_message = $2, updated_at = NOW() WHERE name = $3',
          ['failed', err.message, store.name]
        );
      }
    }

    // Process deleting stores
    const deletingStores = await pool.query(`SELECT * FROM stores WHERE status = 'deleting'`);
    for (const store of deletingStores.rows) {
      await deleteStore(store);
    }

  } catch (err) {
    console.error('Reconciliation error:', err);
  }
}

// Start orchestrator
async function start() {
  console.log('✅ Orchestrator ready');
  
  // Initial reconciliation
  await reconcile();
  
  // Poll every 10 seconds
  setInterval(reconcile, 10000);
}

// Graceful shutdown
process.on('SIGTERM', async () => {
  console.log('SIGTERM received, shutting down...');
  await pool.end();
  process.exit(0);
});

start().catch((err) => {
  console.error('Failed to start orchestrator:', err);
  process.exit(1);
});
