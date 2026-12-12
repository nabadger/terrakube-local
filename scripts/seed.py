"""Seed Terrakube with a "Demo" organization: workspaces and a registry module.

Runs once as the `seed` compose service. Safe to re-run: anything that
already exists (matched by name) is left alone. Uses only the Python standard library.

It logs in through Dex with the local demo LDAP user (admin@example.com/admin),
just like the UI does, then calls the Terrakube JSON:API.
"""

import http.cookiejar
import json
import os
import re
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://terrakube-api.localhost/api/v1"
DEX = "https://terrakube-dex.localhost/dex"
UI = "https://terrakube.localhost"
USER = os.environ.get("SEED_USER", "admin@example.com")
PASSWORD = os.environ.get("SEED_PASSWORD", "admin")
ORG = os.environ.get("SEED_ORG", "Demo")
TF_VERSION = os.environ.get("SEED_TERRAFORM_VERSION", "1.9.8")
ADMIN_GROUP = os.environ.get("SEED_ADMIN_GROUP", "TERRAKUBE_ADMIN")

# This repo, served read-only by the git-server container. Workspaces use the
# demo branch; module versions are this repo's tags.
REPO = os.environ.get("SEED_REPO_URL", "git://git-server/terrakube-local.git")
BRANCH = os.environ.get("SEED_DEMO_BRANCH", "main")

# Terrakube creates these templates for every new organization; jobs use them by name.
DEFAULT_TEMPLATE = "Plan and apply"

# git: True  -> cloned from REPO (BRANCH) at the given folder.
# git: False -> CLI-driven; the configuration is uploaded by `terraform plan/apply`.
WORKSPACES = [
    {"name": "hello", "git": True, "folder": "/infra/hello",
     "description": "No cloud, no mocks: random_pet only"},
    {"name": "aws-mock", "git": True, "folder": "/infra/aws-mock",
     "description": "AWS provider against the Moto mock"},
    {"name": "module-test", "git": True, "folder": "/infra/module-test",
     "description": "Uses the pet-name module from the private registry"},
    {"name": "cli-demo", "git": False, "folder": "/",
     "description": "CLI-driven: terraform login + terraform plan from infra/cli"},
]

# Org tags attached to every Demo workspace (filter by them in the workspace list).
WORKSPACE_TAGS = ["team/demo-team"]

# Monorepo modules: versions are tags "<tagPrefix>v<semver>", code lives in <folder>.
MODULES = [
    {"name": "pet-name", "provider": "random", "folder": "/modules/pet-name", "tagPrefix": "pet-name/",
     "description": "Demo module: random_pet name generator"},
]

ctx = ssl.create_default_context(cafile=os.environ.get("SEED_CA", "/certs/rootCA.pem"))


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


jar = http.cookiejar.CookieJar()
browser = urllib.request.build_opener(
    urllib.request.HTTPSHandler(context=ctx),
    urllib.request.HTTPCookieProcessor(jar),
    NoRedirect,
)


def fetch(url, data=None):
    """Request without following redirects. Returns (status, location, body)."""
    body = urllib.parse.urlencode(data).encode() if data is not None else None
    try:
        with browser.open(url, body) as r:
            return r.status, r.headers.get("Location"), r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.headers.get("Location"), e.read().decode()


def absolute(url):
    return urllib.parse.urljoin(DEX + "/", url)


def login():
    query = urllib.parse.urlencode({
        "client_id": "terrakube-app",
        "redirect_uri": UI,
        "response_type": "code",
        "scope": "openid email profile groups offline_access",
        "state": "seed",
    })
    status, loc, body = fetch(f"{DEX}/auth?{query}")
    # Follow redirects until the LDAP login form.
    while loc:
        url = absolute(loc)
        status, loc, body = fetch(url)
    action = re.search(r'action="([^"]+)"', body)
    if not action:
        sys.exit("seed: could not find the Dex login form")
    status, loc, body = fetch(absolute(action.group(1).replace("&amp;", "&")),
                              {"login": USER, "password": PASSWORD})
    if not loc:
        sys.exit("seed: Dex login failed (check LDAP and the demo user)")
    # Approve the client if Dex asks, then follow until the redirect back to the UI.
    while loc and not loc.startswith(UI):
        url = absolute(loc)
        if "/approval" in url:
            q = dict(urllib.parse.parse_qsl(urllib.parse.urlparse(url).query))
            status, loc, body = fetch(f"{DEX}/approval", {"approval": "approve", **q})
        else:
            status, loc, body = fetch(url)
    code = dict(urllib.parse.parse_qsl(urllib.parse.urlparse(loc or "").query)).get("code")
    if not code:
        sys.exit("seed: no authorization code returned by Dex")
    status, _, body = fetch(f"{DEX}/token", {
        "grant_type": "authorization_code",
        "client_id": "terrakube-app",
        "code": code,
        "redirect_uri": UI,
    })
    if status != 200:
        sys.exit(f"seed: token exchange failed ({status}): {body}")
    return json.loads(body)["id_token"]


def api(token, method, path, payload=None):
    req = urllib.request.Request(
        API + path,
        method=method,
        data=json.dumps({"data": payload}).encode() if payload is not None else None,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/vnd.api+json",
            "Accept": "application/vnd.api+json",
        },
    )
    try:
        with urllib.request.urlopen(req, context=ctx) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit(f"seed: {method} {path} failed ({e.code}): {e.read().decode()}")


def wait_for_api():
    for _ in range(90):
        try:
            with urllib.request.urlopen("https://terrakube-api.localhost/actuator/health", context=ctx) as r:
                if r.status == 200:
                    return
        except Exception:
            pass
        time.sleep(2)
    sys.exit("seed: Terrakube API did not become healthy")


def find_or_create(token, path, name, payload):
    """Return the id of the item called `name` under `path`, creating it if missing."""
    for item in api(token, "GET", path)["data"]:
        if item["attributes"].get("name") == name:
            return item["id"], False
    return api(token, "POST", path, payload)["data"]["id"], True


def main():
    wait_for_api()
    token = login()

    org_id, created = find_or_create(token, "/organization", ORG, {
        "type": "organization",
        "attributes": {"name": ORG, "description": "Local demo: workspaces from infra/, registry modules from modules/"},
    })
    print(f"seed: organization '{ORG}' {'created' if created else 'exists'}")

    # Lets the demo admin group (from LDAP) manage and run everything in the org.
    find_or_create(token, f"/organization/{org_id}/team", ADMIN_GROUP, {
        "type": "team",
        "attributes": {
            "name": ADMIN_GROUP,
            "manageState": True, "manageCollection": True, "manageJob": True,
            "manageWorkspace": True, "manageModule": True, "manageProvider": True,
            "manageVcs": True, "manageTemplate": True,
        },
    })

    templates = {t["attributes"]["name"]: t["id"]
                 for t in api(token, "GET", f"/organization/{org_id}/template")["data"]}
    if DEFAULT_TEMPLATE not in templates:
        sys.exit(f"seed: template '{DEFAULT_TEMPLATE}' not found in '{ORG}'")

    for mod in MODULES:
        _, created = find_or_create(token, f"/organization/{org_id}/module", mod["name"], {
            "type": "module",
            "attributes": {
                "name": mod["name"],
                "provider": mod["provider"],
                "description": mod["description"],
                "source": REPO,
                "folder": mod["folder"],
                "tagPrefix": mod["tagPrefix"],
            },
        })
        print(f"seed: module '{mod['name']}/{mod['provider']}' {'created' if created else 'exists'}")

    tag_ids = {}
    for tag_name in WORKSPACE_TAGS:
        tag_ids[tag_name], created = find_or_create(token, f"/organization/{org_id}/tag", tag_name, {
            "type": "tag",
            "attributes": {"name": tag_name},
        })
        print(f"seed: tag '{tag_name}' {'created' if created else 'exists'}")

    for ws in WORKSPACES:
        attributes = {
            "name": ws["name"],
            "description": ws["description"],
            "folder": ws["folder"],
            "iacType": "terraform",
            "terraformVersion": TF_VERSION,
            "executionMode": "remote",
            "defaultTemplate": templates[DEFAULT_TEMPLATE],
        }
        if ws["git"]:
            attributes.update({"source": REPO, "branch": BRANCH})
        else:
            attributes.update({"source": "empty", "branch": "remote-content"})
        ws_id, created = find_or_create(token, f"/organization/{org_id}/workspace", ws["name"], {
            "type": "workspace",
            "attributes": attributes,
        })
        print(f"seed: workspace '{ws['name']}' {'created' if created else 'exists'}")

        # Attach tags (matched by tag id, so re-runs don't duplicate them)
        path = f"/organization/{org_id}/workspace/{ws_id}/workspaceTag"
        attached = {t["attributes"]["tagId"] for t in api(token, "GET", path)["data"]}
        for tag_name, tag_id in tag_ids.items():
            if tag_id not in attached:
                api(token, "POST", path, {"type": "workspacetag", "attributes": {"tagId": tag_id}})
                print(f"seed:   tagged '{ws['name']}' with '{tag_name}'")


if __name__ == "__main__":
    main()
