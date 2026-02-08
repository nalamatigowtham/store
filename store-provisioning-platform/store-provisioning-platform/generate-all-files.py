#!/usr/bin/env python3
"""
Complete Store Provisioning Platform Generator
Generates all source code, configs, and Helm charts
"""

import os
import json
from pathlib import Path

BASE_DIR = "/home/claude/store-provisioning-platform"

def create_file(path: str, content: str):
    """Create a file with content"""
    full_path = os.path.join(BASE_DIR, path)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    with open(full_path, 'w') as f:
        f.write(content)
    print(f"✓ Created {path}")

def create_json_file(path: str, data: dict):
    """Create a JSON file"""
    full_path = os.path.join(BASE_DIR, path)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    with open(full_path, 'w') as f:
        json.dump(data, f, indent=2)
    print(f"✓ Created {path}")

def main():
    print("🚀 Generating Store Provisioning Platform\n")
    
    # Dashboard package.json
    create_json_file("src/dashboard/package.json", {
        "name": "store-dashboard",
        "version": "1.0.0",
        "type": "module",
        "scripts": {
            "dev": "vite --host 0.0.0.0",
            "build": "tsc && vite build",
            "preview": "vite preview"
        },
        "dependencies": {
            "react": "^18.2.0",
            "react-dom": "^18.2.0",
            "axios": "^1.6.2"
        },
        "devDependencies": {
            "@types/react": "^18.2.43",
            "@types/react-dom": "^18.2.17",
            "@vitejs/plugin-react": "^4.2.1",
            "autoprefixer": "^10.4.16",
            "postcss": "^8.4.32",
            "tailwindcss": "^3.3.6",
            "typescript": "^5.3.3",
            "vite": "^5.0.8"
        }
    })
    
    # Dashboard tsconfig.json
    create_json_file("src/dashboard/tsconfig.json", {
        "compilerOptions": {
            "target": "ES2020",
            "useDefineForClassFields": True,
            "lib": ["ES2020", "DOM", "DOM.Iterable"],
            "module": "ESNext",
            "skipLibCheck": True,
            "moduleResolution": "bundler",
            "allowImportingTsExtensions": True,
            "resolveJsonModule": True,
            "isolatedModules": True,
            "noEmit": True,
            "jsx": "react-jsx",
            "strict": True,
            "noUnusedLocals": True,
            "noUnusedParameters": True,
            "noFallthroughCasesInSwitch": True
        },
        "include": ["src"],
        "references": [{"path": "./tsconfig.node.json"}]
    })
    
    # Dashboard vite.config.ts
    create_file("src/dashboard/vite.config.ts", '''import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  server: {
    host: '0.0.0.0',
    port: 3000
  }
})
''')
    
    # Dashboard tailwind.config.js
    create_file("src/dashboard/tailwind.config.js", '''/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  theme: {
    extend: {},
  },
  plugins: [],
}
''')
    
    # Dashboard postcss.config.js
    create_file("src/dashboard/postcss.config.js", '''export default {
  plugins: {
    tailwindcss: {},
    autoprefixer: {},
  },
}
''')
    
    # Dashboard index.html
    create_file("src/dashboard/index.html", '''<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <link rel="icon" type="image/svg+xml" href="/vite.svg" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>Store Provisioning Platform</title>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/src/main.tsx"></script>
  </body>
</html>
''')
    
    # Dashboard Dockerfile
    create_file("src/dashboard/Dockerfile", '''FROM node:20-alpine AS builder

WORKDIR /app

COPY package*.json ./
RUN npm ci

COPY . .
RUN npm run build

FROM nginx:alpine

COPY --from=builder /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
''')
    
    # Dashboard nginx.conf
    create_file("src/dashboard/nginx.conf", '''server {
    listen 80;
    server_name _;
    root /usr/share/nginx/html;
    index index.html;

    location / {
        try_files $uri $uri/ /index.html;
    }

    location /api {
        proxy_pass http://store-api:8000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_cache_bypass $http_upgrade;
    }
}
''')
    
    print("\n✅ Dashboard configuration files created")
    print("\nℹ️  Now creating dashboard source files...")

if __name__ == "__main__":
    main()
