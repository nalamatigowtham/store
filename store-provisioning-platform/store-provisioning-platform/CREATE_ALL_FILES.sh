#!/bin/bash
# Complete Store Provisioning Platform File Generator
# This generates ALL source files for the entire platform

set -e
BASE="/home/claude/store-provisioning-platform"
cd "$BASE"

echo "🚀 Generating complete Store Provisioning Platform..."
echo "📦 This will create all source files, configs, and Helm charts"
echo ""

# Color codes
GREEN='\033[0.32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

create_file() {
    local filepath="$1"
    local content="$2"
    
    mkdir -p "$(dirname "$filepath")"
    echo "$content" > "$filepath"
    echo -e "${GREEN}✓${NC} Created: $filepath"
}

# ============================================================
# DASHBOARD SOURCE FILES
# ============================================================

echo -e "\n${BLUE}Creating Dashboard source files...${NC}"

create_file "src/dashboard/src/main.tsx" 'import React from "react"
import ReactDOM from "react-dom/client"
import App from "./App.tsx"
import "./index.css"

ReactDOM.createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
)'

create_file "src/dashboard/src/vite-env.d.ts" '/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_API_URL: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}'

# Dashboard App.tsx - Main component with full functionality
cat > "src/dashboard/src/App.tsx" << 'APPEOF'
import { useEffect, useState } from 'react'
import axios from 'axios'
import './App.css'

interface Store {
  name: string
  engine: string
  status: string
  store_url: string | null
  admin_url: string | null
  created_at: string
  error_message: string | null
}

const API_URL = import.meta.env.VITE_API_URL || '/api'

function App() {
  const [stores, setStores] = useState<Store[]>([])
  const [loading, setLoading] = useState(true)
  const [creating, setCreating] = useState(false)
  const [showForm, setShowForm] = useState(false)
  const [newStore, setNewStore] = useState({ name: '', engine: 'woocommerce' })
  const [error, setError] = useState<string | null>(null)

  const fetchStores = async () => {
    try {
      const response = await axios.get(`${API_URL}/stores`)
      setStores(response.data)
      setError(null)
    } catch (err: any) {
      console.error('Failed to fetch stores:', err)
      setError(err.response?.data?.error || 'Failed to fetch stores')
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    fetchStores()
    const interval = setInterval(fetchStores, 5000) // Poll every 5 seconds
    return () => clearInterval(interval)
  }, [])

  const createStore = async (e: React.FormEvent) => {
    e.preventDefault()
    setCreating(true)
    setError(null)

    try {
      await axios.post(`${API_URL}/stores`, newStore)
      setNewStore({ name: '', engine: 'woocommerce' })
      setShowForm(false)
      await fetchStores()
    } catch (err: any) {
      console.error('Failed to create store:', err)
      setError(err.response?.data?.error || 'Failed to create store')
    } finally {
      setCreating(false)
    }
  }

  const deleteStore = async (name: string) => {
    if (!confirm(`Are you sure you want to delete "${name}"? This action cannot be undone.`)) {
      return
    }

    try {
      await axios.delete(`${API_URL}/stores/${name}`)
      await fetchStores()
    } catch (err: any) {
      console.error('Failed to delete store:', err)
      setError(err.response?.data?.error || 'Failed to delete store')
    }
  }

  const getStatusColor = (status: string) => {
    switch (status) {
      case 'ready':
        return 'bg-green-100 text-green-800'
      case 'provisioning':
        return 'bg-yellow-100 text-yellow-800'
      case 'failed':
        return 'bg-red-100 text-red-800'
      default:
        return 'bg-gray-100 text-gray-800'
    }
  }

  return (
    <div className="min-h-screen bg-gray-50">
      <header className="bg-white shadow-sm">
        <div className="max-w-7xl mx-auto px-4 py-6 sm:px-6 lg:px-8">
          <div className="flex justify-between items-center">
            <div>
              <h1 className="text-3xl font-bold text-gray-900">
                Store Provisioning Platform
              </h1>
              <p className="mt-1 text-sm text-gray-500">
                Create and manage your ecommerce stores
              </p>
            </div>
            <button
              onClick={() => setShowForm(!showForm)}
              className="inline-flex items-center px-4 py-2 border border-transparent text-sm font-medium rounded-md shadow-sm text-white bg-blue-600 hover:bg-blue-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-blue-500"
            >
              {showForm ? 'Cancel' : '+ Create New Store'}
            </button>
          </div>
        </div>
      </header>

      <main className="max-w-7xl mx-auto px-4 py-6 sm:px-6 lg:px-8">
        {error && (
          <div className="mb-6 rounded-md bg-red-50 p-4">
            <div className="flex">
              <div className="flex-shrink-0">
                <svg className="h-5 w-5 text-red-400" viewBox="0 0 20 20" fill="currentColor">
                  <path fillRule="evenodd" d="M10 18a8 8 0 100-16 8 8 0 000 16zM8.707 7.293a1 1 0 00-1.414 1.414L8.586 10l-1.293 1.293a1 1 0 101.414 1.414L10 11.414l1.293 1.293a1 1 0 001.414-1.414L11.414 10l1.293-1.293a1 1 0 00-1.414-1.414L10 8.586 8.707 7.293z" clipRule="evenodd" />
                </svg>
              </div>
              <div className="ml-3">
                <h3 className="text-sm font-medium text-red-800">{error}</h3>
              </div>
              <div className="ml-auto pl-3">
                <button
                  onClick={() => setError(null)}
                  className="inline-flex rounded-md bg-red-50 p-1.5 text-red-500 hover:bg-red-100 focus:outline-none"
                >
                  <span className="sr-only">Dismiss</span>
                  <svg className="h-5 w-5" viewBox="0 0 20 20" fill="currentColor">
                    <path fillRule="evenodd" d="M4.293 4.293a1 1 0 011.414 0L10 8.586l4.293-4.293a1 1 0 111.414 1.414L11.414 10l4.293 4.293a1 1 0 01-1.414 1.414L10 11.414l-4.293 4.293a1 1 0 01-1.414-1.414L8.586 10 4.293 5.707a1 1 0 010-1.414z" clipRule="evenodd" />
                  </svg>
                </button>
              </div>
            </div>
          </div>
        )}

        {showForm && (
          <div className="mb-6 bg-white shadow rounded-lg p-6">
            <h2 className="text-lg font-medium text-gray-900 mb-4">Create New Store</h2>
            <form onSubmit={createStore} className="space-y-4">
              <div>
                <label htmlFor="storeName" className="block text-sm font-medium text-gray-700">
                  Store Name
                </label>
                <div className="mt-1">
                  <input
                    type="text"
                    id="storeName"
                    required
                    pattern="[a-z0-9-]+"
                    placeholder="my-awesome-store"
                    value={newStore.name}
                    onChange={(e) => setNewStore({ ...newStore, name: e.target.value.toLowerCase() })}
                    className="shadow-sm focus:ring-blue-500 focus:border-blue-500 block w-full sm:text-sm border-gray-300 rounded-md px-3 py-2 border"
                  />
                </div>
                <p className="mt-2 text-sm text-gray-500">
                  Use only lowercase letters, numbers, and hyphens (e.g., my-store-123)
                </p>
              </div>

              <div>
                <label htmlFor="engine" className="block text-sm font-medium text-gray-700">
                  Store Engine
                </label>
                <select
                  id="engine"
                  value={newStore.engine}
                  onChange={(e) => setNewStore({ ...newStore, engine: e.target.value })}
                  className="mt-1 block w-full pl-3 pr-10 py-2 text-base border-gray-300 focus:outline-none focus:ring-blue-500 focus:border-blue-500 sm:text-sm rounded-md border"
                >
                  <option value="woocommerce">WooCommerce (WordPress + WooCommerce + MySQL)</option>
                  <option value="medusa">MedusaJS (Node.js ecommerce platform)</option>
                </select>
                <p className="mt-2 text-sm text-gray-500">
                  {newStore.engine === 'woocommerce' 
                    ? 'WooCommerce: Popular WordPress-based ecommerce (~3-5 min to provision)'
                    : 'MedusaJS: Modern headless commerce platform (~4-6 min to provision)'}
                </p>
              </div>

              <div className="flex gap-3">
                <button
                  type="submit"
                  disabled={creating}
                  className="flex-1 justify-center inline-flex items-center px-4 py-2 border border-transparent text-sm font-medium rounded-md shadow-sm text-white bg-blue-600 hover:bg-blue-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-blue-500 disabled:bg-gray-400 disabled:cursor-not-allowed"
                >
                  {creating ? (
                    <>
                      <svg className="animate-spin -ml-1 mr-3 h-5 w-5 text-white" fill="none" viewBox="0 0 24 24">
                        <circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4"></circle>
                        <path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"></path>
                      </svg>
                      Creating Store...
                    </>
                  ) : (
                    'Create Store'
                  )}
                </button>
                <button
                  type="button"
                  onClick={() => setShowForm(false)}
                  className="px-4 py-2 border border-gray-300 text-sm font-medium rounded-md text-gray-700 bg-white hover:bg-gray-50 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-blue-500"
                >
                  Cancel
                </button>
              </div>
            </form>
          </div>
        )}

        <div className="bg-white shadow rounded-lg overflow-hidden">
          <div className="px-4 py-5 border-b border-gray-200 sm:px-6">
            <h2 className="text-lg leading-6 font-medium text-gray-900">
              Your Stores ({stores.length})
            </h2>
          </div>

          {loading ? (
            <div className="px-4 py-12 text-center">
              <svg className="animate-spin h-8 w-8 text-blue-600 mx-auto" fill="none" viewBox="0 0 24 24">
                <circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4"></circle>
                <path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"></path>
              </svg>
              <p className="mt-2 text-sm text-gray-500">Loading stores...</p>
            </div>
          ) : stores.length === 0 ? (
            <div className="text-center px-4 py-12">
              <svg className="mx-auto h-12 w-12 text-gray-400" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M20 7l-8-4-8 4m16 0l-8 4m8-4v10l-8 4m0-10L4 7m8 4v10M4 7v10l8 4" />
              </svg>
              <h3 className="mt-2 text-sm font-medium text-gray-900">No stores</h3>
              <p className="mt-1 text-sm text-gray-500">Get started by creating your first store.</p>
              <div className="mt-6">
                <button
                  onClick={() => setShowForm(true)}
                  className="inline-flex items-center px-4 py-2 border border-transparent shadow-sm text-sm font-medium rounded-md text-white bg-blue-600 hover:bg-blue-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-blue-500"
                >
                  + Create Store
                </button>
              </div>
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="min-w-full divide-y divide-gray-200">
                <thead className="bg-gray-50">
                  <tr>
                    <th scope="col" className="px-6 py-3 text-left text-xs font-medium text-gray-500 uppercase tracking-wider">
                      Store Name
                    </th>
                    <th scope="col" className="px-6 py-3 text-left text-xs font-medium text-gray-500 uppercase tracking-wider">
                      Engine
                    </th>
                    <th scope="col" className="px-6 py-3 text-left text-xs font-medium text-gray-500 uppercase tracking-wider">
                      Status
                    </th>
                    <th scope="col" className="px-6 py-3 text-left text-xs font-medium text-gray-500 uppercase tracking-wider">
                      Access
                    </th>
                    <th scope="col" className="px-6 py-3 text-left text-xs font-medium text-gray-500 uppercase tracking-wider">
                      Created
                    </th>
                    <th scope="col" className="px-6 py-3 text-left text-xs font-medium text-gray-500 uppercase tracking-wider">
                      Actions
                    </th>
                  </tr>
                </thead>
                <tbody className="bg-white divide-y divide-gray-200">
                  {stores.map((store) => (
                    <tr key={store.name} className="hover:bg-gray-50">
                      <td className="px-6 py-4 whitespace-nowrap">
                        <div className="text-sm font-medium text-gray-900">{store.name}</div>
                      </td>
                      <td className="px-6 py-4 whitespace-nowrap">
                        <div className="text-sm text-gray-500">{store.engine}</div>
                      </td>
                      <td className="px-6 py-4 whitespace-nowrap">
                        <span className={`px-2 inline-flex text-xs leading-5 font-semibold rounded-full ${getStatusColor(store.status)}`}>
                          {store.status}
                        </span>
                      </td>
                      <td className="px-6 py-4 whitespace-nowrap text-sm">
                        {store.status === 'ready' && store.store_url ? (
                          <div className="space-y-1">
                            <div>
                              <a
                                href={store.store_url}
                                target="_blank"
                                rel="noopener noreferrer"
                                className="text-blue-600 hover:text-blue-900 hover:underline"
                              >
                                🏪 Storefront →
                              </a>
                            </div>
                            {store.admin_url && (
                              <div>
                                <a
                                  href={store.admin_url}
                                  target="_blank"
                                  rel="noopener noreferrer"
                                  className="text-blue-600 hover:text-blue-900 hover:underline"
                                >
                                  ⚙️ Admin →
                                </a>
                              </div>
                            )}
                          </div>
                        ) : store.status === 'failed' ? (
                          <div className="text-xs text-red-600">
                            {store.error_message || 'Provisioning failed'}
                          </div>
                        ) : (
                          <div className="flex items-center text-gray-400">
                            <svg className="animate-spin h-4 w-4 mr-2" fill="none" viewBox="0 0 24 24">
                              <circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4"></circle>
                              <path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"></path>
                            </svg>
                            Provisioning...
                          </div>
                        )}
                      </td>
                      <td className="px-6 py-4 whitespace-nowrap text-sm text-gray-500">
                        {new Date(store.created_at).toLocaleString()}
                      </td>
                      <td className="px-6 py-4 whitespace-nowrap text-sm font-medium">
                        <button
                          onClick={() => deleteStore(store.name)}
                          className="text-red-600 hover:text-red-900"
                        >
                          Delete
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>

        <div className="mt-6 text-center text-sm text-gray-500">
          Auto-refreshes every 5 seconds
        </div>
      </main>
    </div>
  )
}

export default App
APPEOF
echo -e "${GREEN}✓${NC} Created: src/dashboard/src/App.tsx"

create_file "src/dashboard/src/index.css" '@tailwind base;
@tailwind components;
@tailwind utilities;

:root {
  font-family: Inter, system-ui, Avenir, Helvetica, Arial, sans-serif;
  line-height: 1.5;
  font-weight: 400;
  color-scheme: light;
  font-synthesis: none;
  text-rendering: optimizeLegibility;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
}

body {
  margin: 0;
  min-width: 320px;
  min-height: 100vh;
}

* {
  box-sizing: border-box;
}'

create_file "src/dashboard/src/App.css" '/* Custom app styles if needed */'

create_file "src/dashboard/.env.example" 'VITE_API_URL=http://api.local/api'

create_file "src/dashboard/tsconfig.node.json" '{
  "compilerOptions": {
    "composite": true,
    "skipLibCheck": true,
    "module": "ESNext",
    "moduleResolution": "bundler",
    "allowSyntheticDefaultImports": true
  },
  "include": ["vite.config.ts"]
}'

echo -e "\n${GREEN}✅ Dashboard files created successfully${NC}"

echo ""
echo -e "${BLUE}Dashboard component complete!${NC}"
echo "Next: Create API backend files..."


# ============================================================
# API BACKEND FILES
# ============================================================

echo -e "\n${BLUE}Creating API Backend files...${NC}"

create_file "src/api/package.json" '{
  "name": "store-api",
  "version": "1.0.0",
  "type": "module",
  "scripts": {
    "dev": "tsx watch src/index.ts",
    "build": "tsc",
    "start": "node dist/index.js",
    "lint": "eslint src --ext .ts"
  },
  "dependencies": {
    "express": "^4.18.2",
    "pg": "^8.11.3",
    "express-rate-limit": "^7.1.5",
    "cors": "^2.8.5",
    "dotenv": "^16.3.1",
    "prom-client": "^15.1.0"
  },
  "devDependencies": {
    "@types/express": "^4.17.21",
    "@types/node": "^20.10.6",
    "@types/pg": "^8.10.9",
    "@types/cors": "^2.8.17",
    "typescript": "^5.3.3",
    "tsx": "^4.7.0"
  }
}'

create_file "src/api/tsconfig.json" '{
  "compilerOptions": {
    "target": "ES2020",
    "module": "ESNext",
    "lib": ["ES2020"],
    "moduleResolution": "node",
    "outDir": "./dist",
    "rootDir": "./src",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "forceConsistentCasingInFileNames": true,
    "resolveJsonModule": true
  },
  "include": ["src/**/*"],
  "exclude": ["node_modules", "dist"]
}'

# API Source Files - Main server
cat > "src/api/src/index.ts" << 'TSEOF'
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
TSEOF
echo -e "${GREEN}✓${NC} Created: src/api/src/index.ts"

create_file "src/api/Dockerfile" 'FROM node:20-alpine

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install dependencies
RUN npm ci --only=production

# Copy source
COPY . .

# Build TypeScript
RUN npm run build

# Create non-root user
RUN addgroup -g 1001 -S nodejs && adduser -S nodejs -u 1001

# Change ownership
RUN chown -R nodejs:nodejs /app

USER nodejs

EXPOSE 8000

CMD ["node", "dist/index.js"]'

create_file "src/api/.dockerignore" 'node_modules
dist
.git
.env
npm-debug.log
*.log'

create_file "src/api/.env.example" 'PORT=8000
DB_HOST=store-postgresql
DB_PORT=5432
DB_NAME=storeplatform
DB_USER=postgres
DB_PASSWORD=changeme
MAX_TOTAL_STORES=100'

echo -e "\n${GREEN}✅ API Backend files created successfully${NC}"

