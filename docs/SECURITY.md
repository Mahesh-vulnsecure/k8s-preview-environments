# Security

Preview environments run code from pull requests on shared infrastructure. Treat them as untrusted workloads.

## Least-privilege service account

`examples/rbac.yaml` creates a `preview-deployer` ServiceAccount with a ClusterRole limited to what the chart creates (namespaces, services, secrets, deployments, ingresses, network policies, quotas) and what `helm --wait` reads. It has no access to nodes, cluster roles, CRDs or other cluster-scoped objects.

Honest limits: Kubernetes RBAC cannot restrict a ClusterRole to "namespaces that carry label X". Because namespaces are created on demand, the deployer can modify namespaced objects in **any** namespace, including ones it did not create. The practical boundaries are:

1. Use a **dedicated cluster (or node pool and cluster) for previews**, never your production cluster.
2. Optionally add a ValidatingAdmissionPolicy (or Kyverno/Gatekeeper rule) that only lets this identity touch namespaces labelled `kpe.dev/managed=true`.
3. The janitor and teardown script refuse to touch a namespace that lacks that label.

Build the kubeconfig from the ServiceAccount token, store it base64-encoded as the `PREVIEW_KUBECONFIG_B64` repository (or environment) secret, and rotate it. On a managed cloud you can use short-lived credentials instead: log in with OIDC in your own job and use the composite actions directly (see [CLOUDS.md](CLOUDS.md)); the workflows then need no long-lived secret.

## Fork pull requests and secrets

The reusable workflows are designed for the `pull_request` event, never `pull_request_target`. Fork PRs receive no secrets and a read-only token, so deploying them is impossible by design. The workflows therefore **skip** fork PRs (`head.repo.full_name != github.repository`). Do not "fix" this by switching to `pull_request_target` and checking out fork code: that gives untrusted code access to your cluster credentials. If you need fork previews, add a maintainer-approved label gate and a separate, even more restricted cluster.

Inside the composite actions, user-controlled values (PR number, names, refs) are passed through environment variables and validated; they are never interpolated into shell scripts.

## Namespace isolation

Each PR gets its own namespace with:

- **NetworkPolicy**: ingress only from the same namespace and the ingress controller; egress only to the same namespace, DNS and the public internet (private ranges and the cloud metadata address are excluded). This needs a CNI that enforces NetworkPolicy (Calico, Cilium, Azure NPM/Cilium, EKS with network policy enabled, GKE Dataplane V2). On a CNI that ignores NetworkPolicy the objects are accepted but nothing is enforced.
- **ResourceQuota and LimitRange**: caps CPU, memory, pod count, and forbids PVCs, LoadBalancers and NodePorts by default.
- **Pod Security Admission**: `baseline` enforced by default (`pod-security: restricted` is available and what the sample app uses in CI).
- Pods run as non-root, read-only root filesystem, all capabilities dropped, no service account token mounted.

## Other notes

- Preview databases are ephemeral and hold no real data. Do not point previews at production databases or real secrets; give them a dedicated sandbox configuration.
- The preview URL is public unless you add auth at the ingress (basic auth or OAuth proxy annotations) or restrict by IP.
- Container image tags are `pr-<n>-<sha7>`. Registry cleanup is not automated; use your registry's retention rules.
