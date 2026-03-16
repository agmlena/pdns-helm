# PowerDNS Authoritative Server Helm Chart

This Helm chart deploys PowerDNS Authoritative Server on Kubernetes with production-ready defaults and security best practices.

## Features

- ✅ Production-ready security defaults (non-root user, read-only filesystem, dropped capabilities)
- ✅ Comprehensive health checks (liveness, readiness, startup probes)
- ✅ High availability support (PodDisruptionBudget, anti-affinity)
- ✅ Horizontal Pod Autoscaling
- ✅ Network policies for network segmentation
- ✅ Prometheus metrics integration via ServiceMonitor
- ✅ External secret support for credentials management
- ✅ Multiple database backends (PostgreSQL, MySQL, SQLite)
- ✅ Ingress support for API access
- ✅ Configurable resource limits and requests

## Prerequisites

- Kubernetes 1.24+
- Helm 3.0+
- PostgreSQL/MySQL database (for production use)

## Installation

### Quick Start

```bash
# Add the Helm repository (if published)
helm repo add powerdns https://example.com/charts
helm repo update

# Install with default values
helm install my-powerdns powerdns/powerdns
```

### Production Installation

1. **Create a secret with credentials:**

```bash
kubectl create secret generic powerdns-credentials \
  --from-literal=api-key=$(openssl rand -base64 32) \
  --from-literal=webserver-password=$(openssl rand -base64 32) \
  --from-literal=db-host=postgresql.default.svc.cluster.local \
  --from-literal=db-name=powerdns \
  --from-literal=db-user=powerdns \
  --from-literal=db-password=YOUR_SECURE_PASSWORD
```

2. **Create a values file (production-values.yaml):**

```yaml
replicaCount: 3

existingSecret:
  name: powerdns-credentials

database:
  type: postgresql
  external:
    enabled: true
    host: postgresql.default.svc.cluster.local
    port: 5432
    name: powerdns
    user: powerdns

service:
  type: LoadBalancer
  dns:
    loadBalancerIP: "YOUR_STATIC_IP"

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
```

3. **Install the chart:**

```bash
helm install my-powerdns powerdns/powerdns -f production-values.yaml
```

## Configuration

The following table lists the configurable parameters and their default values.

### Global Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `global.imagePullSecrets` | Global image pull secrets | `[]` |

### Image Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `image.registry` | Container image registry | `docker.io` |
| `image.repository` | Container image repository | `powerdns/pdns-auth-49` |
| `image.tag` | Container image tag | `4.9.1` |
| `image.pullPolicy` | Image pull policy | `IfNotPresent` |

### Deployment Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `replicaCount` | Number of PowerDNS replicas | `2` |
| `updateStrategy` | Update strategy | `RollingUpdate` |

### Security Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `podSecurityContext.runAsNonRoot` | Run as non-root user | `true` |
| `podSecurityContext.runAsUser` | User ID to run as | `953` |
| `securityContext.readOnlyRootFilesystem` | Use read-only root filesystem | `true` |
| `securityContext.allowPrivilegeEscalation` | Allow privilege escalation | `false` |

### PowerDNS Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `powerdns.api.enabled` | Enable API | `true` |
| `powerdns.api.port` | API port | `8081` |
| `powerdns.webserver.enabled` | Enable webserver | `true` |
| `powerdns.master` | Enable master mode | `yes` |
| `powerdns.backend.type` | Backend type | `postgresql` |

### Database Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `database.type` | Database type (postgresql/mysql/sqlite) | `postgresql` |
| `database.external.enabled` | Use external database | `true` |
| `database.external.host` | Database host | `postgresql.default.svc.cluster.local` |
| `database.external.port` | Database port | `5432` |

### Service Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `service.type` | Service type | `ClusterIP` |
| `service.dns.enabled` | Enable DNS service | `true` |
| `service.dns.port` | DNS service port | `53` |
| `service.api.enabled` | Enable API service | `true` |
| `service.api.port` | API service port | `8081` |

### Resource Management

| Parameter | Description | Default |
|-----------|-------------|---------|
| `resources.limits.cpu` | CPU limit | `1000m` |
| `resources.limits.memory` | Memory limit | `512Mi` |
| `resources.requests.cpu` | CPU request | `100m` |
| `resources.requests.memory` | Memory request | `128Mi` |

### High Availability

| Parameter | Description | Default |
|-----------|-------------|---------|
| `podDisruptionBudget.enabled` | Enable PDB | `true` |
| `podDisruptionBudget.minAvailable` | Minimum available pods | `1` |
| `autoscaling.enabled` | Enable HPA | `false` |
| `autoscaling.minReplicas` | Minimum replicas | `2` |
| `autoscaling.maxReplicas` | Maximum replicas | `10` |

## Database Setup

PowerDNS requires a database backend. Here's how to set up PostgreSQL:

### PostgreSQL Schema

```sql
CREATE DATABASE powerdns;
CREATE USER powerdns WITH ENCRYPTED PASSWORD 'your_password';
GRANT ALL PRIVILEGES ON DATABASE powerdns TO powerdns;

\c powerdns

CREATE TABLE domains (
  id                    SERIAL PRIMARY KEY,
  name                  VARCHAR(255) NOT NULL,
  master                VARCHAR(128) DEFAULT NULL,
  last_check            INT DEFAULT NULL,
  type                  VARCHAR(8) NOT NULL,
  notified_serial       BIGINT DEFAULT NULL,
  account               VARCHAR(40) DEFAULT NULL,
  options               TEXT DEFAULT NULL,
  catalog               VARCHAR(255) DEFAULT NULL
);

CREATE UNIQUE INDEX name_index ON domains(name);

CREATE TABLE records (
  id                    BIGSERIAL PRIMARY KEY,
  domain_id             INT DEFAULT NULL,
  name                  VARCHAR(255) DEFAULT NULL,
  type                  VARCHAR(10) DEFAULT NULL,
  content               VARCHAR(65535) DEFAULT NULL,
  ttl                   INT DEFAULT NULL,
  prio                  INT DEFAULT NULL,
  disabled              BOOL DEFAULT 'f',
  ordername             VARCHAR(255),
  auth                  BOOL DEFAULT 't'
);

CREATE INDEX rec_name_index ON records(name);
CREATE INDEX nametype_index ON records(name,type);
CREATE INDEX domain_id ON records(domain_id);
CREATE INDEX orderindex ON records(ordername);

CREATE TABLE supermasters (
  ip                    INET NOT NULL,
  nameserver            VARCHAR(255) NOT NULL,
  account               VARCHAR(40) NOT NULL,
  PRIMARY KEY(ip, nameserver)
);

CREATE TABLE comments (
  id                    SERIAL PRIMARY KEY,
  domain_id             INT NOT NULL,
  name                  VARCHAR(255) NOT NULL,
  type                  VARCHAR(10) NOT NULL,
  modified_at           INT NOT NULL,
  account               VARCHAR(40) DEFAULT NULL,
  comment               VARCHAR(65535) NOT NULL
);

CREATE INDEX comments_domain_id_idx ON comments (domain_id);
CREATE INDEX comments_name_type_idx ON comments (name, type);
CREATE INDEX comments_order_idx ON comments (domain_id, modified_at);

CREATE TABLE domainmetadata (
  id                    SERIAL PRIMARY KEY,
  domain_id             INT REFERENCES domains(id) ON DELETE CASCADE,
  kind                  VARCHAR(32),
  content               TEXT
);

CREATE INDEX domainmetadata_idx ON domainmetadata (domain_id, kind);

CREATE TABLE cryptokeys (
  id                    SERIAL PRIMARY KEY,
  domain_id             INT REFERENCES domains(id) ON DELETE CASCADE,
  flags                 INT NOT NULL,
  active                BOOL,
  published             BOOL DEFAULT TRUE,
  content               TEXT
);

CREATE INDEX domainidindex ON cryptokeys(domain_id);

CREATE TABLE tsigkeys (
  id                    SERIAL PRIMARY KEY,
  name                  VARCHAR(255),
  algorithm             VARCHAR(50),
  secret                VARCHAR(255)
);

CREATE UNIQUE INDEX namealgoindex ON tsigkeys(name, algorithm);
```

## API Usage

Once deployed, you can interact with the PowerDNS API:

```bash
# Get API key
API_KEY=$(kubectl get secret powerdns-credentials -o jsonpath='{.data.api-key}' | base64 -d)

# Port forward to API
kubectl port-forward svc/my-powerdns-api 8081:8081

# Test API
curl -H "X-API-Key: $API_KEY" http://localhost:8081/api/v1/servers/localhost
```

## Monitoring

Enable Prometheus monitoring:

```yaml
serviceMonitor:
  enabled: true
  interval: 30s
```

## Upgrading

```bash
helm upgrade my-powerdns powerdns/powerdns -f production-values.yaml
```

## Uninstalling

```bash
helm uninstall my-powerdns
```

## Security Considerations

1. **Always use external secrets** in production
2. **Enable NetworkPolicy** if your CNI supports it
3. **Use TLS for Ingress** when exposing the API
4. **Restrict API access** using `webserver-allow-from`
5. **Regular security updates** - keep the chart and images updated
6. **Database security** - use encrypted connections and strong passwords

## Troubleshooting

### Pods not starting

Check logs:
```bash
kubectl logs -l app.kubernetes.io/name=powerdns
```

### Database connection issues

Verify database connectivity:
```bash
kubectl exec -it deployment/my-powerdns -- ping postgresql.default.svc.cluster.local
```

### API authentication errors

Verify the API key matches:
```bash
kubectl get secret powerdns-credentials -o jsonpath='{.data.api-key}' | base64 -d
```

## Contributing

Contributions are welcome! Please submit pull requests or open issues.

## License

See [LICENSE](LICENSE) file.

## Support

For issues and questions:
- GitHub Issues: https://github.com/example/powerdns-helm/issues
- PowerDNS Documentation: https://doc.powerdns.com/
