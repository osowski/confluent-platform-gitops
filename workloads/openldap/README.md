# openldap

Local LDAP directory for the `flink-demo-rbac` CMF login evaluation. CMF's
embedded MDS (`cmf.mds.user-store: LDAP_WITH_OAUTH`) authenticates
username/password logins against it, alongside Keycloak SSO. See
[ADR-0016](../../adrs/0016-cmf-embedded-mds-ldap.md) and
[the evaluation runbook](../../docs/cmf-ldap-with-oauth-evaluation.md).

## What this deploys

- `osixia/openldap:1.5.0` Deployment + ClusterIP Service in its own
  `openldap` namespace, plain LDAP on port 389 (no LDAPS, see Security notes
  below).
- A PostSync Job (`seed-job.yaml`) that idempotently loads the demo directory
  tree from `seed-ldif-configmap.yaml`:

  ```
  dc=confluentdemo,dc=local
  ├── ou=services
  │   ├── uid=mds     (MDS's own bind/search credential — see mds-bind-secret.yaml)
  │   ├── uid=kafka
  │   ├── uid=erp     (KafkaRestClass / REST proxy)
  │   ├── uid=sr       (Schema Registry)
  │   └── uid=c3       (Control Center)
  ├── ou=users
  │   ├── uid=admin           (mail: admin@osow.ski)
  │   ├── uid=user-square
  │   └── uid=user-circle
  └── ou=groups
      ├── cn=admins  (member: admin)
      └── cn=shapes  (members: user-square, user-circle)
  ```

  Object classes are plain OpenLDAP (`inetOrgPerson` / `groupOfNames`), not
  Active Directory-flavored. CMF's `ldap.*` extra-configs must match this
  schema (`ldap.user.object.class: inetOrgPerson`,
  `ldap.group.object.class: groupOfNames`, `ldap.group.search.base:
  ou=groups,...`), not the AD-style `CN=...,DC=...` examples in Confluent's docs.

## Why a PostSync seed Job instead of image-native LDIF bootstrap

`osixia/openldap` supports mounting custom bootstrap LDIF, but it only
applies on first container start and re-triggering it cleanly on every
ArgoCD sync is fragile. A PostSync `Job` running `ldapadd -c` against the
already-running service is idempotent (continues past "already exists" on
re-sync) and matches this repo's existing pattern for seeding auxiliary
state — see `workloads/mds-keygen/overlays/*/mds-keygen-job.yaml` and
`workloads/keycloak/base/realm-sync-job.yaml`.

## Default ACL override

`osixia/openldap:1.5.0`'s own default ACL on `olcDatabase={1}mdb,cn=config`
restricts every non-admin principal to reading only its own entry (`by self
read ... by * none`). That breaks LDAP search for any bind/search account —
including the `mds` credential seeded above — that needs to look up *other*
entries, which CMF's embedded MDS user and group search requires.

`acl-bootstrap-configmap.yaml` overrides that one rule via a custom bootstrap
LDIF (`osixia/openldap`'s supported mechanism: any `.ldif` dropped in
`/container/service/slapd/assets/config/bootstrap/ldif/custom` is applied on
container start) mounted into the Deployment. Because both `/var/lib/ldap`
and `/etc/ldap/slapd.d` are `emptyDir` (see Cleanup below), this bootstrap
runs on every pod start, not just a one-time first boot, so the override is
always reapplied. The replacement grants subtree-wide read to any bound
principal under `dc=confluentdemo,dc=local` — sufficient for the bind-then-search
flow, not a hardened production ACL policy, matching this workload's
existing demo-only security posture below.

## Security notes (demo-only)

- All passwords in `seed-ldif-configmap.yaml` and the two Secrets in this
  directory are **plaintext demo values committed to git** — consistent
  with this cluster's existing convention (Keycloak's realm/client secrets
  are handled the same way; see `workloads/keycloak/base/realm-configmap.yaml`).
  Do not reuse these values outside this demo.
- `mds-ldap-credential` is a **dedicated** bind/search-only principal. If you
  rotate it, add a standby user and swap to it rather than editing this
  Secret's content in place.
- LDAP traffic is plaintext (port 389, `LDAP_TLS: "false"`), matching this
  cluster's internal-traffic posture (Keycloak's internal token/JWKS
  endpoints are plain HTTP too). LDAPS is not configured.

## Verify

```bash
kubectl -n openldap get pods
kubectl -n openldap logs job/openldap-seed

# Bind as the MDS credential and confirm search access:
kubectl -n openldap run ldap-test --rm -it --restart=Never \
  --image=osixia/openldap:1.5.0 -- \
  ldapsearch -x -H ldap://openldap.openldap.svc.cluster.local:389 \
    -D "uid=mds,ou=services,dc=confluentdemo,dc=local" -w mds-bind-password \
    -b "dc=confluentdemo,dc=local" "(objectClass=inetOrgPerson)"

# Confirm a demo user can bind with their own credentials:
kubectl -n openldap run ldap-test --rm -it --restart=Never \
  --image=osixia/openldap:1.5.0 -- \
  ldapwhoami -x -H ldap://openldap.openldap.svc.cluster.local:389 \
    -D "uid=user-square,ou=users,dc=confluentdemo,dc=local" -w square123
```

## Render locally

```bash
kubectl kustomize workloads/openldap/overlays/flink-demo-rbac
```

## Cleanup

Deleting the `openldap` Application (or removing it from
`clusters/flink-demo-rbac/workloads/kustomization.yaml`) removes the
namespace and all directory data — there is no persistent volume in this
demo (`emptyDir` for both `/var/lib/ldap` and `/etc/ldap/slapd.d`), so a pod
restart also resets the directory to empty until the seed Job re-runs on the
next ArgoCD sync.
