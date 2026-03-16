# Quick Deployment Examples

## Example 1: Basic Development Deployment

```yaml
# dev-values.yaml
replicaCount: 1

database:
  type: postgresql
  external:
    enabled: true
    host: postgresql
    port: 5432
    name: powerdns
    user: powerdns
    password: "dev-password-change-me"

resources:
  limits:
    cpu: 500m
    memory: 256Mi
  requests:
    cpu: 100m
    memory: 128Mi

podDisruptionBudget:
  enabled: false

autoscaling:
  enabled: false
```

Deploy:
```bash
helm install powerdns-dev ./powerdns-helm-improved -f dev-values.yaml
```

---

## Example 2: Production Deployment with HA

### Step 1: Create secrets

```bash
# Generate secure passwords
API_KEY=$(openssl rand -base64 32)
WEB_PASSWORD=$(openssl rand -base64 32)
DB_PASSWORD="your-secure-db-password"

# Create Kubernetes secret
kubectl create secret generic powerdns-prod-credentials \
  --from-literal=api-key="$API_KEY" \
  --from-literal=webserver-password="$WEB_PASSWORD" \
  --from-literal=db-host="postgresql.database.svc.cluster.local" \
  --from-literal=db-name="powerdns" \
  --from-literal=db-user="powerdns" \
  --from-literal=db-password="$DB_PASSWORD" \
  --namespace production
```

### Step 2: Create production values

```yaml
# prod-values.yaml
replicaCount: 3

existingSecret:
  name: powerdns-prod-credentials

database:
  type: postgresql
  external:
    enabled: true
    host: postgresql.database.svc.cluster.local
    port: 5432
    name: powerdns
    user: powerdns

service:
  type: LoadBalancer
  dns:
    enabled: true
    loadBalancerIP: "203.0.113.10"  # Your static IP

resources:
  limits:
    cpu: 2000m
    memory: 1Gi
  requests:
    cpu: 500m
    memory: 512Mi

podDisruptionBudget:
  enabled: true
  minAvailable: 2

autoscaling:
  enabled: true
  minReplicas: 3
  maxReplicas: 10
  targetCPUUtilizationPercentage: 70
  targetMemoryUtilizationPercentage: 80

affinity:
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchExpressions:
            - key: app.kubernetes.io/name
              operator: In
              values:
                - powerdns
        topologyKey: kubernetes.io/hostname

podAnnotations:
  prometheus.io/scrape: "true"
  prometheus.io/port: "8081"

serviceMonitor:
  enabled: true
  interval: 30s

networkPolicy:
  enabled: true
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              name: production
      ports:
        - protocol: TCP
          port: 53
        - protocol: UDP
          port: 53
```

### Step 3: Deploy

```bash
helm install powerdns-prod ./powerdns-helm-improved \
  -f prod-values.yaml \
  --namespace production \
  --create-namespace
```

---

## Example 3: Deployment with Ingress for API

```yaml
# ingress-values.yaml
ingress:
  enabled: true
  className: nginx
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
    nginx.ingress.kubernetes.io/backend-protocol: "HTTP"
    nginx.ingress.kubernetes.io/whitelist-source-range: "10.0.0.0/8,192.168.0.0/16"
  hosts:
    - host: powerdns-api.example.com
      paths:
        - path: /
          pathType: Prefix
  tls:
    - secretName: powerdns-api-tls
      hosts:
        - powerdns-api.example.com

powerdns:
  api:
    enabled: true
  webserver:
    enabled: true
    allowFrom: "0.0.0.0/0"  # Protected by Ingress whitelist
```

---

## Example 4: Multi-Environment with Kustomize

Directory structure:
```
k8s/
├── base/
│   ├── kustomization.yaml
│   └── values.yaml
├── dev/
│   ├── kustomization.yaml
│   └── values.yaml
└── prod/
    ├── kustomization.yaml
    └── values.yaml
```

**base/kustomization.yaml:**
```yaml
resources:
  - powerdns-namespace.yaml

helmCharts:
  - name: powerdns
    releaseName: powerdns
    version: 2.0.0
    repo: https://charts.example.com
    valuesFile: values.yaml
```

**base/values.yaml:**
```yaml
# Common values
database:
  type: postgresql

podSecurityContext:
  runAsNonRoot: true
  runAsUser: 953
```

**dev/values.yaml:**
```yaml
replicaCount: 1
resources:
  limits:
    cpu: 500m
    memory: 256Mi
```

**prod/values.yaml:**
```yaml
replicaCount: 3
resources:
  limits:
    cpu: 2000m
    memory: 1Gi
podDisruptionBudget:
  enabled: true
```

---

## Example 5: GitOps with ArgoCD

**ArgoCD Application manifest:**

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: powerdns-prod
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/your-org/helm-charts
    targetRevision: main
    path: charts/powerdns
    helm:
      valueFiles:
        - values.yaml
        - values-prod.yaml
  destination:
    server: https://kubernetes.default.svc
    namespace: production
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

---

## Testing Deployment

### 1. Check Pod Status
```bash
kubectl get pods -l app.kubernetes.io/name=powerdns
```

### 2. Check Services
```bash
kubectl get svc -l app.kubernetes.io/name=powerdns
```

### 3. Test DNS Resolution
```bash
# Get service IP
DNS_IP=$(kubectl get svc powerdns-dns -o jsonpath='{.status.loadBalancer.ingress[0].ip}')

# Test query
dig @$DNS_IP example.com
```

### 4. Test API
```bash
# Get API key
API_KEY=$(kubectl get secret powerdns-credentials -o jsonpath='{.data.api-key}' | base64 -d)

# Port forward
kubectl port-forward svc/powerdns-api 8081:8081 &

# Test API
curl -H "X-API-Key: $API_KEY" http://localhost:8081/api/v1/servers/localhost
```

### 5. Check Metrics (if enabled)
```bash
kubectl port-forward svc/powerdns-api 8081:8081 &
curl http://localhost:8081/metrics
```

---

## Rollback

If something goes wrong:

```bash
# List releases
helm list

# Rollback to previous version
helm rollback powerdns-prod

# Rollback to specific revision
helm rollback powerdns-prod 2
```

---

## Cleanup

```bash
# Uninstall release
helm uninstall powerdns-prod

# Delete namespace (if needed)
kubectl delete namespace production
```
