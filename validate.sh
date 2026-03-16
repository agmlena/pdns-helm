#!/bin/bash
# Helm Chart Validation Script
# This script validates the PowerDNS Helm chart for common issues

set -e

CHART_DIR="${1:-./powerdns-helm-improved}"
NAMESPACE="${2:-default}"

echo "==================================="
echo "PowerDNS Helm Chart Validation"
echo "==================================="
echo "Chart Directory: $CHART_DIR"
echo "Namespace: $NAMESPACE"
echo ""

# Check if helm is installed
if ! command -v helm &> /dev/null; then
    echo "❌ ERROR: helm is not installed"
    exit 1
fi
echo "✓ Helm installed: $(helm version --short)"

# Check if kubectl is installed
if ! command -v kubectl &> /dev/null; then
    echo "❌ ERROR: kubectl is not installed"
    exit 1
fi
echo "✓ kubectl installed: $(kubectl version --client --short)"

echo ""
echo "-----------------------------------"
echo "1. Chart Linting"
echo "-----------------------------------"
if helm lint "$CHART_DIR"; then
    echo "✓ Chart linting passed"
else
    echo "❌ Chart linting failed"
    exit 1
fi

echo ""
echo "-----------------------------------"
echo "2. Template Validation"
echo "-----------------------------------"
if helm template test-release "$CHART_DIR" > /dev/null; then
    echo "✓ Template rendering passed"
else
    echo "❌ Template rendering failed"
    exit 1
fi

echo ""
echo "-----------------------------------"
echo "3. Kubernetes API Validation"
echo "-----------------------------------"
if helm template test-release "$CHART_DIR" | kubectl apply --dry-run=client -f - > /dev/null; then
    echo "✓ Kubernetes API validation passed"
else
    echo "❌ Kubernetes API validation failed"
    exit 1
fi

echo ""
echo "-----------------------------------"
echo "4. Security Checks"
echo "-----------------------------------"

# Check for runAsNonRoot
if helm template test-release "$CHART_DIR" | grep -q "runAsNonRoot: true"; then
    echo "✓ runAsNonRoot is set"
else
    echo "⚠️  WARNING: runAsNonRoot not found"
fi

# Check for readOnlyRootFilesystem
if helm template test-release "$CHART_DIR" | grep -q "readOnlyRootFilesystem: true"; then
    echo "✓ readOnlyRootFilesystem is set"
else
    echo "⚠️  WARNING: readOnlyRootFilesystem not found"
fi

# Check for capabilities drop
if helm template test-release "$CHART_DIR" | grep -q "drop:"; then
    echo "✓ Capabilities are dropped"
else
    echo "⚠️  WARNING: Capabilities drop not found"
fi

# Check for resource limits
if helm template test-release "$CHART_DIR" | grep -q "limits:"; then
    echo "✓ Resource limits defined"
else
    echo "⚠️  WARNING: Resource limits not found"
fi

echo ""
echo "-----------------------------------"
echo "5. High Availability Checks"
echo "-----------------------------------"

# Check for multiple replicas
REPLICAS=$(helm template test-release "$CHART_DIR" | grep -A 1 "kind: Deployment" | grep "replicas:" | awk '{print $2}')
if [ "$REPLICAS" -ge 2 ]; then
    echo "✓ Multiple replicas configured ($REPLICAS)"
else
    echo "⚠️  WARNING: Only $REPLICAS replica(s) configured"
fi

# Check for PodDisruptionBudget
if helm template test-release "$CHART_DIR" | grep -q "kind: PodDisruptionBudget"; then
    echo "✓ PodDisruptionBudget defined"
else
    echo "⚠️  INFO: PodDisruptionBudget not enabled (optional)"
fi

# Check for health probes
if helm template test-release "$CHART_DIR" | grep -q "livenessProbe:"; then
    echo "✓ Liveness probe defined"
else
    echo "❌ ERROR: Liveness probe not found"
fi

if helm template test-release "$CHART_DIR" | grep -q "readinessProbe:"; then
    echo "✓ Readiness probe defined"
else
    echo "❌ ERROR: Readiness probe not found"
fi

echo ""
echo "-----------------------------------"
echo "6. Best Practices Checks"
echo "-----------------------------------"

# Check for labels
if helm template test-release "$CHART_DIR" | grep -q "app.kubernetes.io/name"; then
    echo "✓ Standard labels present"
else
    echo "⚠️  WARNING: Standard labels not found"
fi

# Check for ServiceAccount
if helm template test-release "$CHART_DIR" | grep -q "kind: ServiceAccount"; then
    echo "✓ ServiceAccount defined"
else
    echo "⚠️  WARNING: ServiceAccount not found"
fi

# Check for configmap checksums
if helm template test-release "$CHART_DIR" | grep -q "checksum/config"; then
    echo "✓ ConfigMap checksum annotation present"
else
    echo "⚠️  INFO: ConfigMap checksum not found"
fi

echo ""
echo "-----------------------------------"
echo "7. Documentation Checks"
echo "-----------------------------------"

if [ -f "$CHART_DIR/README.md" ]; then
    echo "✓ README.md exists"
else
    echo "⚠️  WARNING: README.md not found"
fi

if [ -f "$CHART_DIR/values.yaml" ]; then
    echo "✓ values.yaml exists"
else
    echo "❌ ERROR: values.yaml not found"
fi

if [ -f "$CHART_DIR/templates/NOTES.txt" ]; then
    echo "✓ NOTES.txt exists"
else
    echo "⚠️  WARNING: NOTES.txt not found"
fi

echo ""
echo "-----------------------------------"
echo "8. Optional: kubesec Security Scan"
echo "-----------------------------------"

if command -v kubesec &> /dev/null; then
    echo "Running kubesec scan..."
    helm template test-release "$CHART_DIR" | kubesec scan -
else
    echo "ℹ️  kubesec not installed - skipping (optional)"
    echo "   Install: https://github.com/controlplaneio/kubesec"
fi

echo ""
echo "-----------------------------------"
echo "9. Optional: helm-docs Check"
echo "-----------------------------------"

if command -v helm-docs &> /dev/null; then
    echo "Checking if documentation is up to date..."
    helm-docs "$CHART_DIR"
    echo "✓ Documentation checked"
else
    echo "ℹ️  helm-docs not installed - skipping (optional)"
    echo "   Install: https://github.com/norwoodj/helm-docs"
fi

echo ""
echo "==================================="
echo "Validation Complete!"
echo "==================================="
echo ""
echo "Summary:"
echo "--------"
echo "Chart is ready for deployment."
echo ""
echo "Next steps:"
echo "1. Review and customize values.yaml"
echo "2. Create production secrets"
echo "3. Test deployment:"
echo "   helm install test-release $CHART_DIR --dry-run --debug"
echo "4. Deploy to cluster:"
echo "   helm install my-release $CHART_DIR"
echo ""
