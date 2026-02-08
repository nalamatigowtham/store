# Quick Start Guide

## Local Development (5 minutes)

### Prerequisites
- Docker
- kubectl  
- Helm 3.8+
- Kind (or k3d/Minikube)

### Steps

**1. Clone and navigate:**
```bash
cd store-provisioning-platform
```

**2. Run local setup:**
```bash
./scripts/local-setup.sh
```

**3. Add to /etc/hosts:**
```bash
echo "127.0.0.1 dashboard.local api.local" | sudo tee -a /etc/hosts
```

**4. Access dashboard:**
```
http://dashboard.local
```

**5. Create your first store:**
- Click "Create New Store"
- Name: `my-first-store`
- Engine: WooCommerce or MedusaJS
- Click "Create"
- Wait 3-5 minutes for provisioning
- Access at `http://my-first-store.local`

## Test End-to-End Order

### WooCommerce
1. Open `http://my-first-store.local`
2. Add product to cart (sample products pre-loaded)
3. Checkout → Cash on Delivery
4. Place order
5. Verify in admin: `http://my-first-store.local/wp-admin`
   - User: `admin` / Pass: `admin123`

### MedusaJS
1. Open `http://my-medusa-store.local`
2. Login to admin: `http://my-medusa-store.local/app`
   - Email: `admin@medusa-test.com` / Pass: `supersecret`
3. Add products in admin
4. Place order on storefront
5. Verify in admin orders

## Production Deployment

See full `README.md` for production deployment on k3s/VPS.

## Troubleshooting

**Pods not starting:**
```bash
kubectl get pods -n store-platform
kubectl logs -n store-platform <pod-name>
```

**Store stuck in provisioning:**
```bash
kubectl get events -n store-<store-name> --sort-by='.lastTimestamp'
```

**Can't access URLs:**
- Check `/etc/hosts` has entries
- Verify ingress: `kubectl get ingress -A`
- Check ingress controller: `kubectl get pods -n ingress-nginx`

## Clean Up

```bash
# Delete all stores
kubectl get namespaces | grep '^store-' | awk '{print $1}' | xargs kubectl delete namespace

# Uninstall platform
helm uninstall store-platform -n store-platform

# Delete Kind cluster
kind delete cluster
```

For full documentation, see `README.md`.
