# Question 12 – Gateway API Inference Extension

- **Host:** `ssh ckne4619`
- **Topics:** Inference Extension · InferencePool

> The screenshot of this question did not show the question number; the task path `/course/12/` identifies it as Q12.

## Scenario (as given)

The Gateway API Inference Extension is installed and *InferencePool* `vllm-sim` and *Gateway* `inference-gateway` exist in *Namespace* `elbe`.

1. Create *HTTPRoute* `llm-route` which attaches to the *Gateway* and routes all traffic to *InferencePool* `vllm-sim`
2. Create *InferenceObjective* `chat-high` with priority `10` referencing the *InferencePool*
3. Send a completion request to the model using the request body from `/course/12/payload.json`. Write the JSON response to `/course/12/completion.json`

You can send requests to the model API like this:

```bash
curl -X POST -H "Content-Type: application/json" -d @/course/12/payload.json ckne4619:30012/v1/completions
```

> ℹ️ The model servers are simulated, so completion contents will look artificial
>
> ℹ️ There is an *InferenceObjective* template at `/course/12/inferenceobjective.yaml` with placeholders that need to be replaced

### Diagram (from the lab)

![Q12 diagram: HTTPRoute llm-route, InferencePool vllm-sim, InferenceObjective chat-high, Endpoint Picker, Model Pods](../images/q12-inference-extension.png)

## Answer

### 1. HTTPRoute

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: llm-route
  namespace: elbe
spec:
  parentRefs:
  - name: inference-gateway
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - group: inference.networking.k8s.io
      kind: InferencePool
      name: vllm-sim
```

### 2. InferenceObjective (fill the template)

```yaml
apiVersion: inference.networking.x-k8s.io/v1alpha2
kind: InferenceObjective
metadata:
  name: chat-high
  namespace: elbe
spec:
  priority: 10
  poolRef:
    group: inference.networking.k8s.io
    name: vllm-sim
```

Use the **apiVersion/group values from the template file** if they differ (`kubectl api-resources | grep -i inference` shows what's installed).

```bash
kubectl apply -f httproute.yaml
kubectl apply -f /course/12/inferenceobjective.yaml     # after replacing the placeholders
```

### 3. Send the request

```bash
curl -X POST -H "Content-Type: application/json" \
  -d @/course/12/payload.json ckne4619:30012/v1/completions \
  -o /course/12/completion.json
cat /course/12/completion.json
```

## Verify

```bash
kubectl -n elbe get httproute llm-route -o yaml | grep -A6 conditions      # Accepted + ResolvedRefs True
kubectl -n elbe get inferenceobjective chat-high
cat /course/12/completion.json                                              # JSON with "choices"
```

## Gotchas

- The route's backendRef is an `InferencePool` (group `inference.networking.k8s.io`), **not** a Service.
- `poolRef` links the objective to the pool; `priority` is an integer.
- Use the API group from the template: in GIE ≤ v1.5 `InferenceObjective` is `inference.networking.x-k8s.io/v1alpha2`; newer releases moved it to `llm-d.ai/v1alpha2` (llm-d-router).
- *(Tested on the lab: `labs/q12`, Istio 1.32 as inference gateway, GIE v1.5.0, llm-d-inference-sim.)*
