# Tested on a managed cluster: Linode Kubernetes Engine (LKE)

On 2026-12-16 the kit ran end to end on a real managed cluster, which was deleted afterwards. This page records what ran, what broke, and what is still untested.

![Live deploy of PR 101 on LKE: deploy script, Helm, URL probe, curl over the internet](demo-lke-live.gif)

## Setup

| | |
|---|---|
| Cluster | Linode Kubernetes Engine, standard (free) control plane, region `ap-west` (Mumbai) |
| Kubernetes | 1.37 (API server v1.37.4, kubelets v1.37.1), Debian 13 nodes, containerd 2.4.2 |
| Nodes | 2 x `g6-standard-2` (shared, 2 vCPU, 4 GB) |
| CNI | Calico v3.32.2 (LKE default; enforces NetworkPolicy) |
| Ingress | ingress-nginx chart 4.15.1 (controller 1.15.1), Service type LoadBalancer, which created one NodeBalancer |
| DNS | `pr-<n>.<IP with dashes>.nip.io` (no DNS records created) |
| Image | the sample app, built on a workstation and pushed to the anonymous `ttl.sh` registry (expires on its own) |
| Client | kubectl 1.38.0 and Helm 4.3.3 in a container on a workstation, driving `scripts/deploy.sh`, `teardown.sh`, `janitor.sh` and `charts/preview` directly. Not GitHub Actions (see below). |
| Lifetime | cluster created 17:33 UTC, deleted about 18:09 UTC; account checked empty at 18:10 UTC |

## What ran

| Check | Result |
|---|---|
| Deploy PR 101 with Postgres and `restricted` Pod Security, Helm `--wait`, URL probe | Passed; the app answered over the internet with `databaseConfigured: true` |
| Deploy PR 102 (baseline Pod Security), both previews reachable at their own host names in a browser | Passed |
| Quota, limit range and network policy present in each namespace | Passed |
| Pod in PR 102's namespace -> PR 101's service | Blocked (curl timeout) |
| Pod in an unmanaged namespace -> PR 101's service | Blocked (curl timeout) |
| Control: same unmanaged namespace -> a service without a policy | Reached (HTTP 404 from the ingress controller's default backend) |
| PR 101 public URL through the ingress | HTTP 200 |
| `teardown.sh` for PR 102 | Namespace deleted |
| Janitor dry run (TTL 0) / long TTL / real run (TTL 0) | Reported only / kept / deleted; no preview namespaces left |
| Least-privilege ServiceAccount from `examples/rbac.yaml`: deploy, teardown, janitor | Passed after the fix below; `kubectl auth can-i` confirmed it cannot read nodes or create cluster role bindings |
| Failed upgrade (image that does not exist, 60 s timeout) | Rolled back to the previous revision; the preview kept serving |
| `helm uninstall ingress-nginx` | NodeBalancer removed by the cloud controller |

## What needed changes

1. **RBAC example could not watch namespaces.** `kubectl delete namespace --wait` (teardown and janitor) watches the namespace; under the example ServiceAccount every delete printed repeated "forbidden" watch errors. Fixed by adding `watch` on namespaces; the kind e2e job now deploys and tears down with that ServiceAccount and fails on any "forbidden" output.
2. **Helm 4 deprecates `--atomic`.** Every deploy printed a deprecation warning. `deploy.sh` now passes `--rollback-on-failure` with Helm 4 and `--atomic` with Helm 3. Unit test in `test/lib-test.sh`.
3. **Wildcard-IP DNS trap.** With the domain `172.105.50.157.nip.io`, the host `pr-101.172.105.50.157.nip.io` resolved to `101.172.105.50`: nip.io and sslip.io read the first four numbers. The dashed form `172-105-50-157.nip.io` works. `deploy.sh` now warns about the dotted pattern. Unit test in `test/lib-test.sh`.

Observed, no change needed: the URL probe saw a few HTTP 503s while the ingress controller picked up the new backend, then succeeded on retry. Within minutes of the NodeBalancer getting a public IP, the ingress logs showed internet scanners probing it for open proxies: preview URLs are public unless you add authentication at the ingress (see [SECURITY.md](SECURITY.md)).

## Not tested

- The GitHub Actions workflows (`preview.yml`, `teardown.yml`) against this cluster. They were exercised on kind only; the run here used the same scripts and chart from a workstation.
- TLS and cert-manager issuance.
- Other managed clouds: AKS, EKS and GKE remain guidance only.
- Scale: two nodes and at most three previews at a time.
- Private registries and `imagePullSecrets` (the image was public and anonymous).
- The scheduled janitor trigger and the fork-PR skip condition.

## Cost

List prices at the time: about $0.036/h per node and $0.015/h for the NodeBalancer, control plane free. About 37 minutes of run time; at most $0.09 if each resource is billed as a full hour. Paid from promotional credit.
