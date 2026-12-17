# CMF login with SSO and LDAP at the same time

Runbook for testing that Confluent Manager for Apache Flink (CMF) accepts Keycloak SSO and LDAP username/password logins on one instance, in the UI and the CLI (`cmf.mds.user-store: LDAP_WITH_OAUTH`).

This variant of `flink-demo-rbac` exists only on branch `feature-607/cmf-ldap-with-oauth-eval`. It is not what `flink-demo-rbac` is on `main`, where the CMF UI is SSO-only and authorizes through the Kafka broker's MDS.

## What is different from `main`

| Area | This branch | `main` |
|---|---|---|
| CMF login | Embedded MDS, `LDAP_WITH_OAUTH`: LDAP form and Keycloak SSO | SSO only, via the broker MDS |
| CMF authorization | Embedded MDS (`authority: cmf`), super-users in `values.yaml` | Broker MDS role bindings |
| CMF listener | HTTPS only, client certificate optional | HTTP |
| CFK to CMF | mTLS (`CMFRestClass` `type: mtls`) | OAuth |
| Kafka, Schema Registry, Control Center, Flink apps | unchanged, Keycloak OAuth | same |
| AI functions and model server (`flink-resources`) | not deployed | deployed |

Background: [ADR-0016](../adrs/0016-cmf-embedded-mds-ldap.md) (embedded MDS), [ADR-0018](../adrs/0018-cfk-cmf-mtls.md) (CFK over mTLS). Control Center does not support the embedded MDS and keeps using the broker MDS.

## Prerequisites

- kind cluster `flink-demo-rbac` (`clusters/flink-demo-rbac/kind-config.yaml`), `kubectl`, `helm`, `kustomize`, `confluent` CLI v4.81.0 or newer.
- `/etc/hosts` entries for `*.flink-demo-rbac.confluentdemo.local`: `./scripts/generate-hosts-entries.sh flink-demo-rbac`.
- Every `kubectl` below uses `--context kind-flink-demo-rbac`. Do not run these against another cluster.

## Bring-up

From an empty kind cluster, on this branch:

```bash
kubectl --context kind-flink-demo-rbac create namespace argocd
kubectl --context kind-flink-demo-rbac apply --namespace argocd --server-side --force-conflicts \
  --filename https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl --context kind-flink-demo-rbac wait pods --namespace argocd --all --for=condition=Ready --timeout=420s
kubectl --context kind-flink-demo-rbac apply -f clusters/flink-demo-rbac/bootstrap.yaml
kubectl --context kind-flink-demo-rbac apply -f clusters/flink-demo-rbac/bootstrap.yaml
```

Wait about 5 minutes for the CMF pod (`kubectl --context kind-flink-demo-rbac -n operator get pods`, `confluent-manager-for-apache-flink` is `2/2 Running`). Then sync the manual-sync app that holds `CMFRestClass`:

```bash
kubectl --context kind-flink-demo-rbac patch application flink-resources -n argocd --type merge \
  -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'
```

`confluent-resources` (Kafka) and `colors-and-shapes` are not needed for this test and are not synced. The AI-functions setup Job and model server are excluded on this variant (`exclude-ai-functions.yaml`): the Job calls CMF over plain HTTP with a Keycloak service-account token, which an HTTPS-only CMF with an embedded MDS rejects.

Health check:

```bash
kubectl --context kind-flink-demo-rbac -n flink get cmfrestclass cmf-rest-class \
  -o jsonpath='state=[{.status.state}] observed={.status.observedGeneration}/{.metadata.generation}{"\n"}'
```

Healthy is an empty `state` with matching generations. An `ERROR` state is the failure signal.

The Keycloak sync Job also reconciles an already-provisioned realm (client scopes, device grant, and the `offline_access`/`uma_authorization` realm roles for every user), so the realm does not need to be recreated when a cluster is retargeted at this branch. Only the bring-up from an empty cluster was tested end to end.

## Accounts

| Login | Where it comes from | Expected access |
|---|---|---|
| LDAP `admin` / `admin123` | `workloads/openldap/base/seed-ldif-configmap.yaml` | super-user, sees `default` |
| LDAP `user-square` / `square123` | same | authenticated, sees nothing |
| Keycloak `admin@osow.ski` | password in `workloads/keycloak/base/realm-configmap.yaml` | super-user, sees `default` |
| Keycloak `user-square@osow.ski` | same | authenticated, sees nothing |

Access is granted through `cmf.mds.super-users` in `workloads/cmf-operator/overlays/flink-demo-rbac/values.yaml` (`User:admin;User:admin@osow.ski;User:cfk-operator`). Role bindings for non-super-users were not exercised.

## Setup for the CLI and curl tests

```bash
CMF=https://cmf.flink-demo-rbac.confluentdemo.local
kubectl --context kind-flink-demo-rbac -n operator get secret cmf-tls \
  -o jsonpath='{.data.ca\.crt}' | base64 -d > cmf-ca.crt
```

`curl` below uses `-k` for the self-signed ingress certificate.

## Tests

| # | Action | Expected |
|---|---|---|
| 1 | Open `https://cmf-ui.flink-demo-rbac.confluentdemo.local` in a browser | One login page with the username/password form and an SSO button |
| 2 | `curl -sk $CMF/cmf/api/v1/c3/auth-config` | `"basicAuthEnabled":true,"ssoEnabled":true` (the flags the UI reads to render both) |
| 3 | UI: log in as LDAP `admin` | UI loads, environment `default` is listed. Log out |
| 4 | UI: click the SSO button, log in at Keycloak as `admin@osow.ski` | UI loads, `default` is listed. Log out |
| 5 | Repeat 3, 4, 3 in the same browser, without clearing cookies | Every login works |
| 6 | UI: LDAP `user-square`, then SSO `user-square@osow.ski` | Logs in, no environments listed |
| 7 | LDAP login with a wrong password, and with an unknown user (`curl`, below) | Rejected, `401`; SSO still works right after |
| 8 | CLI LDAP login (below) | Logged in, `default` listed for `admin` |
| 9 | CLI SSO login (below) | Link and code printed; after approving in the browser, `default` listed |
| 10 | Restart CMF (below) | Both login modes work again; a token from before the restart is still accepted |
| 11 | CFK check (below) | `CMFRestClass` healthy, `FlinkEnvironment` `Created` |

Steps 1 to 6 are done in a browser. They were verified over HTTP only (the same redirects, cookies and Keycloak form posts a browser performs); the login page itself has not been looked at, so look at it once before showing it to anyone. In that HTTP check a second SSO login in the same cookie jar showed the Keycloak form again and signed in as the requested user. If your browser instead signs you in silently as the previous SSO user, use a private window or log out of Keycloak first. How the UI reacts when an action is denied (the API answers `401`) was not observed.

### LDAP token and what it contains (tests 3, 7)

```bash
TOKEN=$(curl -sk -u admin:admin123 $CMF/security/1.0/authenticate \
  | python3 -c 'import sys,json; print(json.load(sys.stdin)["auth_token"])')
echo "$TOKEN" | cut -d. -f2 \
  | python3 -c 'import sys,base64,json; s=sys.stdin.read().strip(); print(json.loads(base64.urlsafe_b64decode(s+"="*(-len(s)%4))))'
curl -sk -H "Authorization: Bearer $TOKEN" $CMF/cmf/api/v1/environments
curl -sk -u admin:wrong -o /dev/null -w '%{http_code}\n' $CMF/security/1.0/authenticate
curl -sk -u nobody:nope -o /dev/null -w '%{http_code}\n' $CMF/security/1.0/authenticate
```

Expected: claims `iss: Confluent`, `sub: admin`; environments include `default`; the wrong password and the unknown user each print `401`.

### CLI, LDAP (test 8)

```bash
export CONFLUENT_PLATFORM_USERNAME=admin CONFLUENT_PLATFORM_PASSWORD=admin123
confluent login --url $CMF:443 --certificate-authority-path cmf-ca.crt
confluent flink environment list --url $CMF:443 --certificate-authority-path cmf-ca.crt
unset CONFLUENT_PLATFORM_USERNAME CONFLUENT_PLATFORM_PASSWORD
```

The URL needs an explicit `:443`; without a port the CLI assumes 8090.

### CLI, SSO (test 9)

```bash
confluent login --url $CMF:443 --certificate-authority-path cmf-ca.crt --no-browser
```

With no credentials set, the CLI uses the SSO device flow. Press Enter at the prompts, open the printed `https://keycloak...device?user_code=...` link, log in as `admin@osow.ski`, then:

```bash
confluent flink environment list --url $CMF:443 --certificate-authority-path cmf-ca.crt
```

`confluent context list` shows the active context as `login-admin@osow.ski-...`.

### Restart (test 10)

```bash
kubectl --context kind-flink-demo-rbac -n operator rollout restart deployment confluent-manager-for-apache-flink
kubectl --context kind-flink-demo-rbac -n operator rollout status deployment confluent-manager-for-apache-flink
curl -sk -H "Authorization: Bearer $TOKEN" -o /dev/null -w '%{http_code}\n' $CMF/cmf/api/v1/environments
```

Expected `200`: the signing key pair lives in the `cmf-embedded-mds-keypair` Secret, which the `cmf-keygen` hook Job never overwrites.

### CFK (test 11)

```bash
kubectl --context kind-flink-demo-rbac -n flink get cmfrestclass cmf-rest-class \
  -o jsonpath='state=[{.status.state}] observed={.status.observedGeneration}/{.metadata.generation}{"\n"}'
kubectl --context kind-flink-demo-rbac get flinkenvironments -A \
  -o custom-columns=NS:.metadata.namespace,N:.metadata.name,SYNC:.status.cmfSync.status
```

## Things to know

- **SSO principal.** Without configuration an SSO user's principal is the Keycloak user UUID, which no grant can match. Two settings must both be `preferred_username`: `confluent.oidc.idp.sub.claim.name` (browser and CLI SSO login) and `cmf.mds.sub-claim-name` (documented for Keycloak tokens sent directly to the API; a direct token was not tested). `cmf.mds.sub-claim-name` alone does not change SSO logins.
- **Authenticated is not authorized.** A user without a grant logs in and sees an empty environment list; creating an environment returns `401` with an empty body.
- **CLI SSO needs the device grant** on the Keycloak `cmf` client (`oauth2.device.authorization.grant.enabled`). Without it the CLI fails with `500` and CMF logs `unauthorized_client`.
- **SSO needs `offline_access`** wired on the `cmf` client and on every realm user, or Keycloak rejects the token exchange.
- **CFK uses mTLS with the embedded MDS.** Confluent documents mTLS as the supported way for CFK to reach CMF and the embedded MDS does not accept CFK's OAuth client credentials ([ADR-0018](../adrs/0018-cfk-cmf-mtls.md)); `eks-demo` and `flink-demo-rbac-mtls` still use OAuth because they authorize through the broker MDS. CMF accepts both certificates and tokens because `cmf.ssl.client-auth: want` and `ssl.client.authentication: REQUESTED`.
- **Two namespaces for one person.** LDAP `uid` and Keycloak `preferred_username` both become `User:<name>`. The same person is two principals (`admin` and `admin@osow.ski`), the two would collide if the names were ever equal, and `preferred_username` can change in Keycloak. Grant by principal accordingly.
- **LDAP data is not persistent.** The directory lives in `emptyDir` volumes and is loaded by a PostSync Job, so after the `openldap` pod is replaced every LDAP login fails (SSO keeps working) until the Job reruns: `kubectl --context kind-flink-demo-rbac patch application openldap -n argocd --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'`.
- **AI functions and model server are not deployed here** (see Bring-up).
- **Not checked:** role bindings for non-super-users, Control Center SSO, and a statement compiled through the compile worker (no CMF artifact was uploaded). Nothing in this repo scrapes CMF's metrics, so the HTTPS listener affects no scrape.

## Revert and teardown

To point the cluster back at `main`, from this branch (shown here as a dry run, which makes no changes):

```bash
./scripts/update-target-revision.sh flink-demo-rbac HEAD --dry-run
```

Run it without `--dry-run`, commit and push, then check out `main` and apply `clusters/flink-demo-rbac/bootstrap.yaml` twice. Pointing at `HEAD` resolves to `main`, which has no `openldap` or embedded-MDS config, so expect the cluster to change substantially. To discard the environment instead, `kind delete cluster --name flink-demo-rbac`.

Undo what the tests created on your machine:

```bash
confluent logout
confluent context list
confluent context delete <each login-...-cmf.flink-demo-rbac... context listed>
rm -f cmf-ca.crt
unset CMF TOKEN
```
