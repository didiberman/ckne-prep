# Isovalent Task A-04 – Route through an InferencePool

- **Host:** `ssh ckne-taskA-04`
- **Topics:** Gateway API Inference Extension · Cilium Gateway API

## Scenario (as given)

In namespace `model-serving`, the Gateway `llm-gateway` (Cilium) sends OpenAI-style chat completions to three replicas of the `chat-model` model server, through the HTTPRoute `chat`.

The route targets the `chat-model` Service, so repeated requests for the same conversation land on random replicas and never reuse a replica's KV cache. An `InferencePool` named `chat-model` and its Endpoint Picker are already deployed.

Reconfigure the `chat` HTTPRoute so the Gateway sends requests through the `chat-model` InferencePool instead of the Service.

> ⚠️ Change the existing `chat` HTTPRoute rather than creating a new one. Do not change the InferencePool, the Endpoint Picker or the model servers.

**Check your work**

Send the same prompt six times. Each response names the replica that served it in the `x-inference-pod` header:

```bash
GW=$(kubectl -n model-serving get gateway llm-gateway -o jsonpath='{.status.addresses[0].value}')
for i in 1 2 3 4 5 6; do
  curl -s -D - -o /dev/null http://$GW/v1/chat/completions \
    -H 'Content-Type: application/json' -d @/root/exam/task4/prompt.json | grep -i x-inference-pod
done
```

After the first request, every response should name the same replica.

## Answer

Swap the Service backendRef for the InferencePool. An InferencePool backendRef needs the **group** and **kind**, and no port (the pool defines its target port):

```bash
kubectl -n model-serving edit httproute chat
```

```yaml
  rules:
  - matches:
    - path: {type: PathPrefix, value: /v1}
    backendRefs:
    - group: inference.networking.k8s.io
      kind: InferencePool
      name: chat-model
```

Non-interactive:

```bash
kubectl -n model-serving patch httproute chat --type=json -p '[
  {"op": "replace", "path": "/spec/rules/0/backendRefs", "value": [
    {"group": "inference.networking.k8s.io", "kind": "InferencePool", "name": "chat-model"}]}]'
```

The Gateway now asks the Endpoint Picker (`chat-model-epp`) for every request; its prefix-cache scorer remembers which replica already served this prompt.

### Verify

```bash
kubectl -n model-serving get httproute chat -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status}{"\n"}{end}'
# then the 6-request loop above: replica 2..6 identical
```

### Gotchas

- Without `group`, the backendRef means a core Service called `chat-model` (that is exactly the old behaviour).
- The InferencePool API group is `inference.networking.k8s.io` (v1). The old alpha group `inference.networking.x-k8s.io` is only for `InferenceObjective` & co.
- The first request has no cache yet, so it can land anywhere.
- Lab note: InferencePool backends in the **Cilium** Gateway need Cilium **1.21** (`gatewayAPI.inferenceExtension.enabled=true` and the GIE CRDs installed before the operator starts). The lab runs Cilium 1.21.0-pre.5 for this reason.
