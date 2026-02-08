import express from 'express';
import cors from 'cors';
import rateLimit from 'express-rate-limit';
import { Pool } from 'pg';
import { promisify } from 'util';
import { register, Counter, Histogram } from 'prom-client';

const app = express();
const PORT = process.env.PORT || 8000;

// Database connection
const pool = new Pool({
  host: process.env.DB_HOST || 'store-postgresql',
  port: parseInt(process.env.DB_PORT || '5432'),
  database: process.env.DB_NAME || 'storeplatform',
  user: process.env.DB_USER || 'postgres',
  password: process.env.DB_PASSWORD || 'postgres',
  max: 20,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 2000,
});

// Initialize database
async function initDatabase() {
  try {
    await pool.query(`
      CREATE TABLE IF NOT EXISTS stores (
        id SERIAL PRIMARY KEY,
        name VARCHAR(255) UNIQUE NOT NULL,
        engine VARCHAR(50) NOT NULL,
        status VARCHAR(50) NOT NULL DEFAULT 'provisioning',
        store_url VARCHAR(255),
        admin_url VARCHAR(255),
        created_at TIMESTAMP DEFAULT NOW(),
        updated_at TIMESTAMP DEFAULT NOW(),
        error_message TEXT,
        namespace VARCHAR(255),
        user_id VARCHAR(255),
        metadata JSONB
      );

      CREATE TABLE IF NOT EXISTS audit_logs (
        id SERIAL PRIMARY KEY,
        timestamp TIMESTAMP DEFAULT NOW(),
        user_id VARCHAR(255),
        ip_address VARCHAR(45),
        action VARCHAR(50),
        resource_type VARCHAR(50),
        resource_name VARCHAR(255),
        status VARCHAR(50),
        error_message TEXT,
        metadata JSONB
      );

      CREATE INDEX IF NOT EXISTS idx_stores_name ON stores(name);
      CREATE INDEX IF NOT EXISTS idx_stores_status ON stores(status);
      CREATE INDEX IF NOT EXISTS idx_audit_logs_timestamp ON audit_logs(timestamp);
    `);
    console.log('✓ Database initialized');
  } catch (err) {
    console.error('Database initialization error:', err);
    throw err;
  }
}

// Prometheus metrics
const storeCreationCounter = new Counter({
  name: 'store_creation_total',
  help: 'Total number of store creation requests',
  labelNames: ['engine', 'status'],
});

const storeDeletionCounter = new Counter({
  name: 'store_deletion_total',
  help: 'Total number of store deletions',
  labelNames: ['status'],
});

const requestDuration = new Histogram({
  name: 'api_request_duration_seconds',
  help: 'API request duration in seconds',
  labelNames: ['method', 'route', 'status'],
  buckets: [0.1, 0.5, 1, 2, 5],
});

// Middleware
app.use(cors());
app.use(express.json());

// Rate limiting
const limiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 100, // 100 requests per window
  message: 'Too many requests from this IP, please try again later',
});
app.use('/api/', limiter);

// Request logging and metrics
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    const duration = (Date.now() - start) / 1000;
    requestDuration.labels(req.method, req.route?.path || req.path, res.statusCode.toString()).observe(duration);
    console.log(`${req.method} ${req.path} ${res.statusCode} ${duration.toFixed(3)}s`);
  });
  next();
});

// Audit logging helper
async function auditLog(action: string, resourceName: string, status: string, userId?: string, ip?: string, error?: string) {
  try {
    await pool.query(
      `INSERT INTO audit_logs (user_id, ip_address, action, resource_type, resource_name, status, error_message) 
       VALUES ($1, $2, $3, $4, $5, $6, $7)`,
      [userId || 'anonymous', ip, action, 'store', resourceName, status, error]
    );
  } catch (err) {
    console.error('Audit log error:', err);
  }
}

// Health checks
app.get('/health/live', (req, res) => {
  res.json({ status: 'ok', timestamp: new Date().toISOString() });
});

app.get('/health/ready', async (req, res) => {
  try {
    await pool.query('SELECT 1');
    res.json({ status: 'ready', database: 'connected' });
  } catch (err) {
    res.status(503).json({ status: 'not ready', database: 'disconnected' });
  }
});

// Metrics endpoint
app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

// API Routes

// List all stores
app.get('/api/stores', async (req, res) => {
  try {
    const result = await pool.query(
      'SELECT name, engine, status, store_url, admin_url, created_at, error_message FROM stores ORDER BY created_at DESC'
    );
    res.json(result.rows);
  } catch (err: any) {
    console.error('List stores error:', err);
    res.status(500).json({ error: 'Failed to fetch stores', details: err.message });
  }
});

// Get store details
app.get('/api/stores/:name', async (req, res) => {
  const { name } = req.params;
  
  try {
    const result = await pool.query('SELECT * FROM stores WHERE name = $1', [name]);
    
    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'Store not found' });
    }
    
    res.json(result.rows[0]);
  } catch (err: any) {
    console.error('Get store error:', err);
    res.status(500).json({ error: 'Failed to fetch store', details: err.message });
  }
});

// Create new store
app.post('/api/stores', async (req, res) => {
  const { name, engine } = req.body;
  const ip = req.ip || req.connection.remoteAddress;

  // Validation
  if (!name || !engine) {
    return res.status(400).json({ error: 'Name and engine are required' });
  }

  if (!/^[a-z0-9-]+$/.test(name)) {
    return res.status(400).json({ error: 'Invalid name format. Use lowercase letters, numbers, and hyphens only' });
  }

  if (!['woocommerce', 'medusa'].includes(engine)) {
    return res.status(400).json({ error: 'Invalid engine. Must be "woocommerce" or "medusa"' });
  }

  try {
    // Check if store already exists
    const existing = await pool.query('SELECT name FROM stores WHERE name = $1', [name]);
    if (existing.rows.length > 0) {
      storeCreationCounter.labels(engine, 'duplicate').inc();
      await auditLog('create', name, 'duplicate', undefined, ip);
      return res.status(409).json({ error: 'Store with this name already exists' });
    }

    // Check quotas (simplified - in production, check per-user quotas)
    const totalStores = await pool.query('SELECT COUNT(*) as count FROM stores WHERE status != \'failed\'');
    const MAX_TOTAL_STORES = parseInt(process.env.MAX_TOTAL_STORES || '100');
    
    if (parseInt(totalStores.rows[0].count) >= MAX_TOTAL_STORES) {
      storeCreationCounter.labels(engine, 'quota_exceeded').inc();
      await auditLog('create', name, 'quota_exceeded', undefined, ip);
      return res.status(429).json({ error: 'Platform quota exceeded. Please try again later' });
    }

    // Create store record
    const namespace = `store-${name}`;
    await pool.query(
      `INSERT INTO stores (name, engine, status, namespace, created_at, updated_at) 
       VALUES ($1, $2, $3, $4, NOW(), NOW())`,
      [name, engine, 'provisioning', namespace]
    );

    storeCreationCounter.labels(engine, 'initiated').inc();
    await auditLog('create', name, 'initiated', undefined, ip);

    console.log(`✓ Store creation initiated: ${name} (${engine})`);
    
    res.status(202).json({ 
      message: 'Store creation initiated',
      name,
      engine,
      status: 'provisioning'
    });
  } catch (err: any) {
    console.error('Create store error:', err);
    storeCreationCounter.labels(engine, 'error').inc();
    await auditLog('create', name, 'error', undefined, ip, err.message);
    res.status(500).json({ error: 'Failed to create store', details: err.message });
  }
});

// Delete store
app.delete('/api/stores/:name', async (req, res) => {
  const { name } = req.params;
  const ip = req.ip || req.connection.remoteAddress;

  try {
    // Check if store exists
    const result = await pool.query('SELECT * FROM stores WHERE name = $1', [name]);
    
    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'Store not found' });
    }

    const store = result.rows[0];

    // Mark for deletion (orchestrator will handle actual cleanup)
    await pool.query('UPDATE stores SET status = $1, updated_at = NOW() WHERE name = $2', ['deleting', name]);

    storeDeletionCounter.labels('initiated').inc();
    await auditLog('delete', name, 'initiated', undefined, ip);

    console.log(`✓ Store deletion initiated: ${name}`);

    res.json({ 
      message: 'Store deletion initiated',
      name
    });
  } catch (err: any) {
    console.error('Delete store error:', err);
    storeDeletionCounter.labels('error').inc();
    await auditLog('delete', name, 'error', undefined, ip, err.message);
    res.status(500).json({ error: 'Failed to delete store', details: err.message });
  }
});

// 404 handler
app.use((req, res) => {
  res.status(404).json({ error: 'Not found' });
});

// Error handler
app.use((err: any, req: express.Request, res: express.Response, next: express.NextFunction) => {
  console.error('Unhandled error:', err);
  res.status(500).json({ error: 'Internal server error', details: err.message });
});

// Start server
async function start() {
  try {
    await initDatabase();
    
    app.listen(PORT, () => {
      console.log(`✅ API Server running on port ${PORT}`);
      console.log(`   Health: http://localhost:${PORT}/health/live`);
      console.log(`   Metrics: http://localhost:${PORT}/metrics`);
    });
  } catch (err) {
    console.error('Failed to start server:', err);
    process.exit(1);
  }
}

// Graceful shutdown
process.on('SIGTERM', async () => {
  console.log('SIGTERM received, shutting down gracefully...');
  await pool.end();
  process.exit(0);
});

start();
