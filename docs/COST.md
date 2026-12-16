# Keeping preview clusters cheap

Preview environments cost money in proportion to how many exist and how long they stay idle. Levers, from most to least effective. These are design guidance, not measured savings.

1. **TTL and the janitor.** Teardown on PR close handles the happy path; the janitor catches everything else (abandoned PRs, missed webhooks). Run it every few hours with a TTL of 24-72h. Use `kpe.dev/ttl-hours` for exceptions and `kpe.dev/keep: "true"` to pin a namespace. Start with `dry-run: true`.
2. **Quotas and limit ranges.** The chart defaults cap each namespace at 1 CPU / 1 GiB requested, 10 pods, no PVCs and no load balancers. Tune `quota.hard` to your app. Small requests also let the scheduler bin-pack many previews on few nodes.
3. **Spot / preemptible nodes.** Previews tolerate interruption. Put them on a dedicated Spot node pool (taint it and add `tolerations` via a values file) with autoscaling down to zero nodes.
4. **Share the expensive parts.** One ingress controller and one load balancer for all previews with wildcard DNS (this kit's default). Avoid a `LoadBalancer` Service per PR (the quota forbids it).
5. **Scale to zero when idle.** Options: KEDA with the HTTP add-on, Knative Serving, or a cron job that scales preview deployments to 0 at night. The chart's `replicaCount` is a plain value, so any of these can drive it. Note that re-running `helm upgrade` resets replicas to the chart value.
6. **Lean databases.** The optional Postgres is a single emptyDir pod, with no storage bill and gone on teardown. For heavier needs, share one database server and create a schema per PR.
7. **Cap concurrency.** Limit open previews with a label gate (only PRs labelled `preview`), or a workflow `if:` condition, if your team opens many drafts.
8. **Registry hygiene.** Per-PR image tags pile up; set retention rules in your registry.
