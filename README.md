# k8s-preview-environments

A drop-in kit that gives **every pull request its own isolated environment on any Kubernetes cluster**, posts the URL on the PR, and removes the environment when the PR closes or goes stale. GitHub Actions + Helm, no vendor lock-in.

▶ [Watch the narrated recording of a live run on a managed cluster](https://mahesh-vulnsecure.github.io/portfolio/assets/videos/k8s-preview-environments-live-demo.mp4) (about 2 minutes; waits shortened).

```mermaid
flowchart LR
  PR([Pull request<br/>opened / pushed]) --> B[Build image<br/>pr-N-sha]
  B --> P[Push to registry<br/>or load into kind]
  P --> N[Create namespace<br/>preview-app-pr-N<br/>labels + last-deployed]
  N --> H[helm upgrade --install<br/>deploy, svc, ingress,<br/>quota, network policy,<br/>optional Postgres]
  H --> W{Healthy?<br/>helm --wait +<br/>curl the URL}
  W -- yes --> C[(Create or update<br/>ONE PR comment<br/>with the URL)]
  W -- no --> F[Roll back, dump<br/>diagnostics,<br/>comment status]
  C -.-> X
  X([PR closed]) --> T[Teardown workflow<br/>delete namespace]
  J([Schedule: janitor]) --> D[Delete namespaces<br/>idle > TTL<br/>dry-run supported]
```

What you get:

| Piece | Where |
|---|---|
| Reusable deploy workflow (`workflow_call`) | [`.github/workflows/preview.yml`](.github/workflows/preview.yml) |
| Composite actions: deploy, teardown, janitor, kind+ingress for tests | [`.github/actions/`](.github/actions) |
| Reusable teardown (PR closed) and janitor (scheduled, TTL, dry-run) | [`teardown.yml`](.github/workflows/teardown.yml), [`janitor.yml`](.github/workflows/janitor.yml) |
| Generic Helm chart | [`charts/preview/`](charts/preview) |
| Sample app deployed end to end | [`app/`](app) |
| Docs | [`docs/`](docs): [Security](docs/SECURITY.md), [Clouds](docs/CLOUDS.md), [Cost](docs/COST.md), [Tested on LKE](docs/tested-on-lke.md), [Demo script](docs/DEMO-SCRIPT.md) |

![Live recording on a managed Linode LKE cluster: deploy script, Helm, URL probe, curl over the internet](docs/demo-lke-live.gif)

Recorded live on a Linode Kubernetes Engine cluster on 2026-12-16 (since deleted); see [docs/tested-on-lke.md](docs/tested-on-lke.md). An [animated replay of the kind CI run](docs/demo-kind-flow.svg) is also available.

## Five-minute setup

You need a Kubernetes cluster with an ingress controller, and wildcard DNS (`*.preview.example.com`) pointing at it. See [docs/CLOUDS.md](docs/CLOUDS.md) for AKS, EKS and GKE.

> Replace `@main` with a tag once you cut one.

**1. Create a deploy identity** on the cluster and store its kubeconfig:

```bash
kubectl apply -f examples/rbac.yaml
# build a kubeconfig from the preview-deployer ServiceAccount token (see docs/SECURITY.md),
# then add it to your repo as the secret PREVIEW_KUBECONFIG_B64:
base64 -w0 preview-kubeconfig.yaml | gh secret set PREVIEW_KUBECONFIG_B64
```

**2. Add the caller workflows** to your repo (your repo needs a `Dockerfile`, the app must answer `GET /healthz` on port 8080, or override `health-path` / `containerPort`):

`.github/workflows/preview.yml`
```yaml
name: Preview
on:
  pull_request:
    types: [opened, reopened, synchronize]
jobs:
  preview:
    permissions: { contents: read, pull-requests: write, packages: write }
    uses: Mahesh-vulnsecure/k8s-preview-environments/.github/workflows/preview.yml@main
    with:
      domain: preview.example.com
    secrets:
      KUBECONFIG_B64: ${{ secrets.PREVIEW_KUBECONFIG_B64 }}
```

`.github/workflows/preview-teardown.yml`
```yaml
name: Preview teardown
on:
  pull_request:
    types: [closed]
jobs:
  teardown:
    permissions: { contents: read, pull-requests: write }
    uses: Mahesh-vulnsecure/k8s-preview-environments/.github/workflows/teardown.yml@main
    secrets:
      KUBECONFIG_B64: ${{ secrets.PREVIEW_KUBECONFIG_B64 }}
```

`.github/workflows/preview-janitor.yml`: copy [`examples/preview-janitor.yml`](examples/preview-janitor.yml). It is a **dry run until you flip it**; read the first log.

**3. Open a PR.** A comment appears with `https://pr-<n>.preview.example.com`, updated on every push, and replaced with a "removed" note when the PR closes.

### Using your own job instead (OIDC, custom steps)

If you authenticate with cloud OIDC, run the composite action in your own job after your login step; it uses whatever `kubectl` context is active:

```yaml
- uses: Mahesh-vulnsecure/k8s-preview-environments/.github/actions/deploy-preview@main
  with:
    domain: preview.example.com
    image-repository: myregistry.example.com/app
    registry: myregistry.example.com
    registry-username: ${{ secrets.REG_USER }}
    registry-password: ${{ secrets.REG_PASS }}
```

## Reusable workflow inputs

| Input | Default | Meaning |
|---|---|---|
| `domain` | required | Base domain; host is `pr-<n>.<domain>` |
| `host-template` | `pr-{pr}.{domain}` | Placeholders `{pr}`, `{name}`, `{domain}` |
| `image-repository` | `ghcr.io/<owner>/<repo>` | Where the image is pushed |
| `name` | repo name | Used in the namespace: `preview-<name>-pr-<n>` |
| `context`, `dockerfile` | `.`, `Dockerfile` | Build settings |
| `tls`, `cluster-issuer` | `false`, empty | cert-manager TLS annotation and `tls:` block |
| `ingress-class` | `nginx` | |
| `postgres` | `false` | Ephemeral Postgres, injects `DATABASE_URL` |
| `ttl-hours` | empty | Per-namespace janitor TTL (annotation) |
| `values-file`, `set` | empty | Extra Helm values |

The composite action has more (`pod-security`, `timeout`, `probe-*`, `chart`, ...); see [`action.yml`](.github/actions/deploy-preview/action.yml). Chart values are documented in [`charts/preview/values.yaml`](charts/preview/values.yaml).

## How the janitor decides

Namespaces carry `kpe.dev/managed=true`, `kpe.dev/pr`, and the annotation `kpe.dev/last-deployed` (refreshed on every deploy). The janitor deletes managed namespaces whose idle time is at least the TTL (default 72h). Per namespace: `kpe.dev/ttl-hours` overrides the TTL, `kpe.dev/keep=true` pins it. `dry-run: true` (the default of the reusable workflow) only prints a table.

## Security

Summary (details in [docs/SECURITY.md](docs/SECURITY.md)): a dedicated least-privilege ServiceAccount, with the honest caveat that RBAC cannot scope to labelled namespaces, so use a dedicated preview cluster; fork PRs are skipped because `pull_request` gives them no secrets (the kit never uses `pull_request_target`); per-PR namespaces get a network policy, quota, limit range, Pod Security Admission, non-root read-only pods.

## Testing and verification

The [end-to-end workflow](.github/workflows/e2e.yml) runs on a throwaway kind cluster in GitHub Actions, no cloud: builds the sample app, deploys it with the action, curls it through ingress-nginx, checks other namespaces cannot reach it, deploys and tears down a second PR, runs the janitor (dry run, long TTL, real) and asserts the namespace is gone. A second job exercises the reusable workflow on pull requests, including the PR comment. See [Verification status](#verification-status) for exactly what was run where.

Run the offline checks yourself:

```bash
helm lint charts/preview --strict --set ingress.host=pr-1.example.com
helm template preview charts/preview --set ingress.host=pr-1.example.com | kubeconform -strict -summary -
actionlint
test/janitor-test.sh
```

## Limits

- Tested with kind, ingress-nginx and GitHub-hosted Linux runners, and once on a managed Linode LKE cluster (Kubernetes 1.37, scripts and chart driven from a workstation, not from Actions). The AKS/EKS/GKE notes are guidance and were not exercised on real clusters.
- ingress-nginx is being retired upstream; any ingress controller works by setting `ingress-class` and annotations.
- `helm upgrade --atomic` (Helm 3) or `--rollback-on-failure` (Helm 4) rolls back failed updates; the first failed install leaves nothing running but the namespace remains until teardown or the janitor.

## Licence

MIT, see [LICENSE](LICENSE).

## Verification status

Run on 2026-12-16 (kind v0.27.0, ingress-nginx controller-v1.12.1, GitHub-hosted `ubuntu-latest`).

| Check | Where it ran | Result |
|---|---|---|
| Full flow: build, deploy action, curl through ingress, quota/limit range/network policy present, cross-namespace access blocked, second PR deploy + teardown action, janitor dry run, janitor long TTL, janitor delete, namespace gone | GitHub Actions, kind ([e2e.yml](.github/workflows/e2e.yml)) | Passed |
| Reusable `preview.yml` on a real pull request, one PR comment created | GitHub Actions, kind, PR path | Passed (comment verified) |
| "Removed" comment update | `scripts/pr-comment.sh` run from a workstation against a test PR | Worked; the teardown **workflow** on a PR-closed event with a real cluster was not exercised |
| `helm lint --strict`, `helm template` + kubeconform (default and Postgres+TLS values) | Locally via Docker images, and in the Lint workflow | Passed |
| actionlint | Locally and in the Lint workflow | Passed |
| shellcheck, janitor and script-helper unit tests | Lint workflow (unit tests also local) | Passed |
| Least-privilege ServiceAccount from `examples/rbac.yaml`: deploy and teardown with no "forbidden" errors | GitHub Actions, kind ([e2e.yml](.github/workflows/e2e.yml)) | Passed |
| Scripts and chart on a managed cluster: deploy with Postgres and restricted Pod Security, public URL, browser, isolation from another preview and an unmanaged namespace, teardown, janitor dry run and real, least-privilege ServiceAccount, Helm 4 rollback | Linode LKE, Kubernetes 1.37, 2026-12-16, from a workstation container ([details](docs/tested-on-lke.md)) | Passed after three fixes (RBAC watch, Helm 4 flag, nip.io warning) |

Not verified: AKS, EKS and GKE (notes are guidance only); the reusable GitHub Actions workflows against a managed cluster (LKE was driven from a workstation); cert-manager TLS issuance; the scheduled janitor trigger; the Postgres option beyond starting it and injecting `DATABASE_URL` (the sample app does not connect to it); the fork-PR skip condition (written, not run); no local kind run (kind is not installed on the author's machine, so the Actions run is the end-to-end proof). The pull-request checks above were run in a pre-release copy of this repository, so they do not appear in this repository's Actions history.
