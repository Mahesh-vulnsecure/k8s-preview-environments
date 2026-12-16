# Demo script (about two minutes)

A silent recording of the kind flow is in [`demo-kind-flow.svg`](demo-kind-flow.svg). It is an animated replay of real lines from the end-to-end CI run, condensed; it is not a screen capture. No screen-recording tool (asciinema, a GIF recorder) was available when the repo was built, so record your own with the steps below if you want a live capture.

## Before you record

- A cluster with ingress and wildcard DNS (`*.preview.example.com`), or use kind locally (`kind create cluster --config .github/actions/setup-kind-ingress/kind-config.yaml`, then install ingress-nginx).
- A repo that uses the caller workflows from the README, with the `PREVIEW_KUBECONFIG_B64` secret set.
- A browser window (left) and a terminal with `watch kubectl get ns -l kpe.dev/managed=true` (right). Increase font size; hide bookmarks and other tabs.
- A trivial change ready on a branch, for example edit the text in `app/server.js`.

## Steps for the screen recording

1. Show the terminal: no preview namespaces yet.
2. In the browser, open a pull request from the prepared branch.
3. Switch to the Actions tab and open the **Preview** run; expand "Deploy with Helm" while it runs.
4. Back on the PR: show the single comment with the URL and commit.
5. Click the URL; the page shows "Hello from preview environment for PR #N".
6. In the terminal, point at the new namespace, then run `kubectl -n preview-<app>-pr-<N> get deploy,svc,ingress,resourcequota,networkpolicy`.
7. Push a one-line change to the branch; show the same comment updating (no second comment) and the page changing.
8. Close the PR. Show the **Preview teardown** run, the comment changing to "removed", and the namespace disappearing in the terminal.
9. Open the **Preview janitor** workflow and run it manually with `dry-run: true`; expand the table in the job summary.

## Narration (read at a calm pace, about 2 minutes)

> **0:00** Every team that reviews pull requests wants to click the change, not read about it. This is a small kit that gives every PR its own environment on any Kubernetes cluster.
>
> **0:15** I open a pull request. A reusable GitHub Actions workflow builds the image, creates a namespace just for this PR, and installs a Helm chart into it.
>
> **0:30** The chart brings the deployment, service and ingress, plus guard rails: a resource quota, a limit range, and a network policy so previews cannot talk to each other.
>
> **0:45** When Helm reports healthy, the workflow also curls the public URL, then posts one comment on the PR with the link. Here it is. I click it, and this is that branch, running.
>
> **1:05** Pushing another commit redeploys into the same namespace and updates the same comment. There is never a pile of comments.
>
> **1:20** When I close the PR, a second workflow deletes the namespace and the comment says it was removed. Everything the preview created goes with it.
>
> **1:35** And for the PRs nobody closes, a scheduled janitor deletes preview namespaces that have been idle longer than a TTL. It runs as a dry run first, so you see exactly what it would delete before you let it.
>
> **1:50** It works on AKS, EKS, GKE or a local kind cluster. The repository has notes for DNS, ingress and registry auth on each, and a section on keeping the bill small. Link is in the description.
