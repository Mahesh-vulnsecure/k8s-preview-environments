# Cloud notes: LKE, AKS, EKS, GKE

The kit needs four things from any cluster: an **ingress controller**, a **wildcard DNS record** pointing at it, a way for the cluster to **pull images**, and a **kubeconfig** for CI. Everything else is plain Kubernetes. These are short pointers, not full runbooks; check your provider's current docs for exact flags.

Common first step: install an ingress controller (this repo defaults to class `nginx`; set `ingress-class` for others) and create `*.preview.<yourdomain>` as an `A` record (or `CNAME` for a load balancer hostname) to its external address.

## Linode LKE (tested once, see [tested-on-lke.md](tested-on-lke.md))

- **Ingress**: ingress-nginx via Helm; its LoadBalancer Service gets a NodeBalancer from the cloud controller. `helm uninstall` it before deleting the cluster so the NodeBalancer is removed too.
- **DNS**: an A record `*.preview` to the NodeBalancer IP. For a throwaway test, `<IP with dashes>.nip.io` works as the domain (the dotted form resolves to the wrong address with `pr-<n>` hosts).
- **NetworkPolicy**: enforced out of the box (Calico).
- **CI access**: the ServiceAccount kubeconfig from `examples/rbac.yaml`; the LKE API server is public by default, so consider the control plane ACL.

## AKS

- **Ingress**: ingress-nginx via Helm, or the managed application routing add-on (set `ingress-class` to its class, usually `webapprouting.kubernetes.io`).
- **DNS**: the ingress controller's Service gets an Azure public IP. Create `*.preview` as an A record in Azure DNS or any DNS provider.
- **Registry auth**: with ACR, attach the registry to the cluster (`az aks update --attach-acr`) so kubelets can pull without `imagePullSecrets`. CI pushes with a service principal or federated identity. With ghcr.io, create a pull secret and set `imagePullSecrets` in a values file.
- **CI access**: prefer Microsoft Entra workload identity federation (GitHub OIDC) in your own job, then call the composite actions. Otherwise use the ServiceAccount kubeconfig from `examples/rbac.yaml`.
- **NetworkPolicy**: enable Azure Network Policy Manager, Calico or Cilium when creating the cluster.
- **Cost**: user node pool on Spot VMs for previews, cluster autoscaler min 0 on that pool.

## EKS

- **Ingress**: ingress-nginx behind an NLB, or the AWS Load Balancer Controller (set `ingress-class: alb` and add the ALB annotations through `ingress.annotations` in a values file). One shared ALB across previews needs the `alb.ingress.kubernetes.io/group.name` annotation.
- **DNS**: Route 53 wildcard alias/CNAME `*.preview` to the load balancer hostname. ExternalDNS can manage per-host records instead.
- **Registry auth**: with ECR, node IAM roles pull from ECR in the same account without secrets. CI logs in with `aws ecr get-login-password` (pass `registry`, `registry-username: AWS`, and the token as `registry-password`) or use GitHub OIDC to assume a role.
- **CI access**: GitHub OIDC to an IAM role, then `aws eks update-kubeconfig` in your own job and the composite actions; or the ServiceAccount kubeconfig. Map the identity with EKS access entries.
- **NetworkPolicy**: enable the VPC CNI network policy feature, or install Calico/Cilium.
- **Cost**: Karpenter or managed node groups with Spot capacity for previews.

## GKE

- **Ingress**: ingress-nginx, or the GKE Gateway/Ingress (set `ingress-class: gce` and use BackendConfig/annotations via values). 
- **DNS**: Cloud DNS wildcard A record to the load balancer IP (reserve a static IP so the record does not change).
- **Registry auth**: Artifact Registry in the same project is readable by the default node service account; for CI use Workload Identity Federation with GitHub OIDC and `gcloud auth configure-docker REGION-docker.pkg.dev`, passing an access token as `registry-password` (username `oauth2accesstoken`).
- **CI access**: Workload Identity Federation, then `gcloud container clusters get-credentials` in your own job and the composite actions.
- **NetworkPolicy**: use Dataplane V2 (Cilium) or enable network policy enforcement at cluster creation.
- **Cost**: Spot VMs node pool with autoscaling from 0; Autopilot bills per pod request, which suits idle-heavy previews.

## TLS everywhere

Install cert-manager, create a ClusterIssuer, then pass `tls: true` and `cluster-issuer: <name>`. Per-PR hosts with HTTP-01 hit Let's Encrypt rate limits on busy repos; use a single wildcard certificate (DNS-01) and set `ingress.tls.secretName` to a secret replicated into preview namespaces by a tool such as Reflector or cert-manager's trust tooling.
