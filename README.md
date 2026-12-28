# aws-platform

`Platform` creates an AWS EKS cluster and configures it as a hops development platform. Foundation and network are assumed to already exist. Creating a `Platform` composes the current hops-ops cluster and stack APIs.

## Why Platform?

**Without Platform:**
- Each cluster needs a hand-wired set of stack claims
- Auto Mode and Karpenter clusters drift apart
- Stack names and API groups change independently

**With Platform:**
- One claim creates the cluster and the default development stacks
- `spec.cluster.type` selects EKS Auto Mode or Karpenter on Fargate
- Optional stacks stay off until you enable them

## The Journey

### Stage 1: Getting Started

Minimal development platform on an existing network. Core stacks are enabled by default: Crossplane, ExternalDNS, cert-manager, External Secrets, and ArgoCD.

```yaml
apiVersion: aws.hops.ops.com.ai/v1alpha1
kind: Platform
metadata:
  name: dev
  namespace: default
spec:
  clusterName: dev
  region: us-east-1
  accountId: "123456789012"
  cluster:
    subnetSelector:
      matchLabels:
        hops.ops.com.ai/network: dev
        hops.ops.com.ai/tier: private
  config:
    gitops:
      repository:
        org: my-org
    dns:
      clusterIssuer:
        email: admin@example.com
```

`cluster.type` defaults to `auto` (`AutoEKSCluster`). Use `type: karpenter` to compose `EKSCluster` instead.

### Stage 2: Growing

Add production identity, DNS, and GitOps repository settings. See `examples/platforms/standard.yaml`.

### Stage 3: Karpenter control

When you need deeper Karpenter customization, select the Fargate-bootstrapped cluster:

```yaml
spec:
  cluster:
    type: karpenter
    version: "1.35"
    subnetIds:
      - subnet-0000000000000000a
      - subnet-0000000000000000b
    karpenter:
      nodePools:
        default:
          name: hops-apps
```

Karpenter platforms enable `LBCStack` by default. Auto Mode already includes load balancing, so LBC stays off unless you enable it.

### Stage 4: Optional stacks

Enable additional current stacks under `spec.config`:

| Key | XR | Default |
|---|---|---|
| `crossplane` | `CrossplaneStack` | on |
| `dns` | `DNSStack` | on |
| `cert` | `CertStack` | on |
| `secret` | `SecretStack` | on |
| `gitops` | `GitopsStack` | on |
| `lbc` | `LBCStack` | on for Karpenter |
| `istio` | `IstioStack` (+ `GatewayAPIStack`) | off |
| `knative` | `KnativeStack` | off (requires Istio) |
| `psql` | `PSQLStack` | off |
| `observe` | `ObserveStack` | off |
| `auth` | `AuthStack` | off (install `auth-stack` separately; its current `psql-stack` constraint conflicts with `psql-stack` v0.30.0) |

Pass-through fields on each stack object are forwarded to the composed XR.

## Status

- `status.cluster.type` / `ready` / `endpoint` / `oidc`
- `status.stacks.<name>.ready` for each enabled stack
- `status.ready` when the cluster and every enabled stack are Ready

## Composed Resources

- `AutoEKSCluster` or `EKSCluster`
- Core stacks listed above
- Optional stacks when enabled
- Usage resources that delete stacks before the cluster

## Development

```bash
make render
make validate
make test
make e2e
```

E2E tests use the persistent hops-test network (`PRIVATE_SUBNET_ID_A` / `PRIVATE_SUBNET_ID_B`) and require AWS plus GitHub credentials, matching the other hops-ops XR suites.

CI runs only the Karpenter e2e suite (`tests/e2etest-platform-karpenter`). The Auto Mode suite remains in `tests/e2etest-platform-auto` and can be started with the `e2e-auto-manual` workflow. Auto Mode is still covered by examples and render/unit tests.

CI e2e also needs these repository or organization settings on `hops-ops/aws-platform`:
- Secret `GH_APP_KEY` for GitHub App `2650923`, the same key used by `gitops-stack`
- Variables `ADMIN_ROLE_ARN`, `PRIVATE_SUBNET_ID_A`, and `PRIVATE_SUBNET_ID_B`

## License

Apache-2.0
