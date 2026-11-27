# ckne lab reaper - runs as a Cloud Run job every 10 minutes (Cloud Scheduler).
#
# Deletes every Hetzner lab whose `ckne-expires` label (unix time, set from ttl_hours)
# is in the past: servers first, then firewalls, networks and SSH keys with the same
# `ckne-lab=<qNN>` label, then the lab's Terraform state in GCS so `./lab` and the
# workflows see it as gone. Labs without an expiry (laptop labs without CKNE_TTL_HOURS)
# are never touched. Python stdlib only, so it runs on a stock python image.
import json, os, sys, time, urllib.error, urllib.parse, urllib.request

HETZNER = "https://api.hetzner.cloud/v1"
TOKEN = os.environ["HCLOUD_TOKEN"].strip()
BUCKET = os.environ.get("STATE_BUCKET", "")
DRY_RUN = os.environ.get("DRY_RUN") == "1"


def call(method, url, headers, ok404=False):
    req = urllib.request.Request(url, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            body = r.read()
            return json.loads(body) if body else {}
    except urllib.error.HTTPError as e:
        if ok404 and e.code == 404:
            return None
        raise RuntimeError("%s %s -> %s %s" % (method, url, e.code, e.read()[:300]))


def hz(method, path, ok404=False):
    return call(method, HETZNER + path, {"Authorization": "Bearer " + TOKEN}, ok404)


def gcs(method, obj):
    tok = call("GET", "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token",
               {"Metadata-Flavor": "Google"})["access_token"]
    url = "https://storage.googleapis.com/storage/v1/b/%s/o/%s" % (BUCKET, urllib.parse.quote(obj, safe=""))
    return call(method, url, {"Authorization": "Bearer " + tok}, ok404=True)


def delete_with_retry(path, tries=24):
    """firewalls/networks stay 'in use' for a few seconds after their servers are gone"""
    for i in range(tries):
        try:
            hz("DELETE", path, ok404=True)
            return
        except RuntimeError as e:
            if i == tries - 1:
                raise
            print("  waiting (%s)" % str(e)[:120], flush=True)
            time.sleep(5)


def reap(q):
    sel = "?label_selector=" + urllib.parse.quote("ckne-lab=" + q)
    for kind in ("servers", "firewalls", "networks", "ssh_keys"):
        for item in hz("GET", "/%s%s&per_page=50" % (kind, sel))[kind]:
            print("  delete %s/%s (%s)" % (kind, item["id"], item.get("name")), flush=True)
            if DRY_RUN:
                continue
            if kind == "servers":
                hz("DELETE", "/servers/%d" % item["id"], ok404=True)
            else:
                delete_with_retry("/%s/%d" % (kind, item["id"]))
        if kind == "servers" and not DRY_RUN:
            for _ in range(36):  # until the servers are really gone
                if not hz("GET", "/servers%s" % sel)["servers"]:
                    break
                time.sleep(5)
    if BUCKET and not DRY_RUN:
        prefix = "ckne-labs/%s/" % q
        if gcs("GET", prefix + "default.tflock") is not None:
            print("  state is locked (terraform running?) - leaving it", flush=True)
        elif gcs("DELETE", prefix + "default.tfstate") is not None:
            print("  deleted state gs://%s/%sdefault.tfstate" % (BUCKET, prefix), flush=True)


def main():
    now = time.time()
    servers = hz("GET", "/servers?label_selector=ckne-lab&per_page=50")["servers"]
    expired = sorted({s["labels"]["ckne-lab"] for s in servers
                      if 0 < int(s["labels"].get("ckne-expires") or 0) < now})
    running = sorted({s["labels"]["ckne-lab"] for s in servers} - set(expired))
    print("running: %s | expired: %s%s" % (" ".join(running) or "-", " ".join(expired) or "-",
                                           " (dry run)" if DRY_RUN else ""), flush=True)
    failed = []
    for q in expired:
        print("reaping %s" % q, flush=True)
        try:
            reap(q)
        except Exception as e:  # keep going with the other labs
            print("  FAILED: %s" % e, flush=True)
            failed.append(q)
    sys.exit(1 if failed else 0)


main()
