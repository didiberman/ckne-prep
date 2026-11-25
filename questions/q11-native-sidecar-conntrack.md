# Question 11 – Native sidecar with conntrack and capabilities

- **Host:** `ssh ckne1074`
- **Topics:** Sidecar Containers · Security Context

## Scenario (as given)

*StatefulSet* `collector` in *Namespace* `orinoco` should get a native sidecar container which logs the connection events of the *Pod* to stdout.

1. Add a sidecar container `audit` using image `alpine`. On startup it should install `conntrack-tools` and `iptables` via `apk`
2. The sidecar should activate connection tracking with `iptables -I OUTPUT 1 -m conntrack --ctstate NEW -j ACCEPT`
3. The sidecar should run `conntrack -E -o timestamp` to log all connection events
4. The sidecar should use `runAsUser: 0` and only the Linux capabilities it needs

> ℹ️ conntrack needs to run as root with elevated network privileges

## Answer

**Idea:** A *native sidecar* = an entry in `initContainers` with `restartPolicy: Always`. It starts before the main containers and keeps running. `iptables` and `conntrack -E` need `NET_ADMIN`.

```bash
kubectl -n orinoco edit sts collector
```

Add under `spec.template.spec`:

```yaml
      initContainers:
      - name: audit
        image: alpine
        restartPolicy: Always            # <- makes it a native sidecar
        command: ["sh", "-c"]
        args:
        - |
          apk add --no-cache conntrack-tools iptables &&
          iptables -I OUTPUT 1 -m conntrack --ctstate NEW -j ACCEPT &&
          exec conntrack -E -o timestamp
        securityContext:
          runAsUser: 0
          capabilities:
            add: ["NET_ADMIN"]
```

(If iptables complains about raw sockets with the legacy backend, additionally add `NET_RAW`; usually `NET_ADMIN` alone is the minimal answer.)

The StatefulSet rolls its Pods automatically.

## Verify

```bash
kubectl -n orinoco get pods                                 # collector-0 2/2 Running (sidecar counts)
kubectl -n orinoco logs collector-0 -c audit -f             # [timestamp] [NEW] / [UPDATE] ... events
kubectl -n orinoco get sts collector -o yaml | grep -B2 -A12 'name: audit'
```

## Gotchas

- Must be in `initContainers` **with** `restartPolicy: Always`, not in `containers`.
- Use `exec` / keep `conntrack -E` as the foreground process so it logs to stdout and keeps the container alive.
- Don't use `privileged: true` – "only the capabilities it needs".
