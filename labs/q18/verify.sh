# Q18 verification (runs on ckne9348)
gw() { kubectl -n ebro-gateway get gateway web -o json; }
https() { gw | jq '.spec.listeners[] | select(.name == "https")'; }
secret_ok() {
  local s
  s=$(kubectl -n ebro-shop get secret shop-tls -o json) || return 1
  jq -e '.type == "kubernetes.io/tls"' <<<"$s" >/dev/null &&
  diff <(jq -r '.data["tls.crt"]' <<<"$s" | base64 -d | openssl x509 -noout -fingerprint) <(openssl x509 -in /course/18/shop.crt -noout -fingerprint)
}
listener_ok() {
  https | jq -e '.port == 443 and .protocol == "HTTPS" and ((.tls.mode // "Terminate") == "Terminate")
    and any(.tls.certificateRefs[]; .name == "shop-tls" and .namespace == "ebro-shop" and ((.kind // "Secret") == "Secret"))'
}
listener_status() { gw | jq -e '.status.listeners[] | select(.name == "https") | [.conditions[] | select(.type == "ResolvedRefs" or .type == "Programmed") | .status] | length == 2 and all(. == "True")'; }
refgrant() {
  kubectl -n ebro-shop get referencegrant -o json | jq -e 'any(.items[];
    any(.spec.from[]; .group == "gateway.networking.k8s.io" and .kind == "Gateway" and .namespace == "ebro-gateway") and
    any(.spec.to[]; .group == "" and .kind == "Secret" and ((.name // "shop-tls") == "shop-tls")))'
}
route_https_only() { kubectl -n ebro-shop get httproute shop -o json | jq -e '(.spec.parentRefs | length) > 0 and all(.spec.parentRefs[]; .sectionName == "https")'; }
redirect_route() {
  kubectl -n ebro-shop get httproute shop-redirect -o json | jq -e '
    all(.spec.parentRefs[]; .sectionName == "http" and .name == "web") and
    any(.spec.rules[].filters[]?; .type == "RequestRedirect" and .requestRedirect.scheme == "https" and .requestRedirect.statusCode == 301)'
}
accepted() { kubectl -n ebro-shop get httproute "$1" -o json | jq -e '[.status.parents[].conditions[] | select(.type == "Accepted") | .status] | length > 0 and all(. == "True")'; }
http_301() {
  local r
  r=$(curl -s -o /dev/null -m 5 -w '%{http_code} %{redirect_url}' http://shop.ebro.internal/basket)
  echo "got: $r"; [[ "$r" == "301 https://shop.ebro.internal/basket" ]]
}
follow() { curl -sL -m 8 --cacert /course/18/ca.crt http://shop.ebro.internal | grep -q 'Ebro Shop'; }
tls_valid() { echo | openssl s_client -connect shop.ebro.internal:443 -servername shop.ebro.internal -CAfile /course/18/ca.crt 2>/dev/null | grep -q 'Verify return code: 0'; }

IMPORTER_IP=$(kubectl -n ebro-import get pods -l app=importer -o jsonpath='{.items[0].status.podIP}')
log_ok() {
  python3 - "$IMPORTER_IP" <<'PY'
import re, sys
ip = sys.argv[1]
lines = [l for l in open("/course/18/access.log").read().splitlines() if l.strip()]
print("lines:", len(lines))
bad = []
for l in lines:
    importer = "ebro-importer" in l or re.search(r"\b%s\b" % re.escape(ip), l)
    is301 = re.search(r'(^|[\s":,])301([\s",]|$)', l) is not None
    looks_envoy = "/api/import/orders" in l
    if not (importer and is301 and looks_envoy):
        bad.append(l[:200])
for b in bad[:5]: print("not an importer 301 entry:", b)
sys.exit(0 if lines and not bad else 1)
PY
}

section "1. TLS Secret"
check "Secret shop-tls (kubernetes.io/tls) in ebro-shop built from /course/18/shop.crt" secret_ok
section "2. HTTPS listener + ReferenceGrant"
check "listener https: port 443, HTTPS, Terminate, certificateRef ebro-shop/shop-tls" listener_ok
check "ReferenceGrant in ebro-shop allows Gateways from ebro-gateway to read the Secret" refgrant
check "listener https is ResolvedRefs + Programmed" listener_status
check "TLS on shop.ebro.internal:443 validates against /course/18/ca.crt" tls_valid
section "3. Routes"
check "HTTPRoute shop attaches only to sectionName https" route_https_only
check "HTTPRoute shop is Accepted" 'accepted shop'
check "HTTPRoute shop-redirect: http listener, RequestRedirect https 301" redirect_route
check "HTTPRoute shop-redirect is Accepted" 'accepted shop-redirect'
check "http://shop.ebro.internal/basket -> 301 https://shop.ebro.internal/basket" http_301
check "curl -L --cacert ca.crt http://shop.ebro.internal serves the shop" follow
section "4. /course/18/access.log"
check "file exists" '[[ -s /course/18/access.log ]]'
check "contains only the importer's redirected (301) requests" log_ok
summary
