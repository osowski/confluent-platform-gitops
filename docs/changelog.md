# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **LDAP-backed MDS RBAC decisions on `main`** ([#408](https://github.com/osowski/confluent-platform-gitops/issues/408)): ADR-0016, ADR-0017 and ADR-0018 record what the `flink-demo-rbac` LDAP variant found; no cluster runs it.
  The implementation is kept at tag [`archive/feature-409-openldap-workload`](https://github.com/osowski/confluent-platform-gitops/tree/archive/feature-409-openldap-workload).
- **CMF SQL Assistant on Claude Haiku 5.5 for `eks-demo`** ([#589](https://github.com/osowski/confluent-platform-gitops/issues/589)): the SQL Assistant answers on `eks-demo` with no API key to set, through Amazon Bedrock and an IAM role that only a sidecar in the CMF pod can use.
  Checks and troubleshooting: [runbook](../workloads/cmf-operator/README.md#sql-assistant-on-amazon-bedrock-eks-demo).
- **Stable outbound IP for `eks-demo`** ([#593](https://github.com/osowski/confluent-platform-gitops/issues/593)): the NAT gateway's Elastic IP lives in `terraform/eks-demo-egress/`, so rebuilding the cluster keeps the same outbound IP and external IP allowlists keep working.
  Apply that root once before the cluster ([README](../terraform/eks-demo-egress/README.md)).
- **Spare Flink slots for ad-hoc Device Trust Mesh queries on `eks-demo`** ([#583](https://github.com/osowski/confluent-platform-gitops/issues/583)): `dtm-shared-pool` keeps one idle TaskManager, so a query in a CMF workspace or from the SQL Assistant starts at once instead of waiting for a new TaskManager pod.
- **Device Trust Mesh UI device filter on `eks-demo`** ([#584](https://github.com/osowski/confluent-platform-gitops/issues/584)): the DTM images run `device-trust-mesh-v1.7.0`, so Agent traffic can be filtered to one device by clicking its row in Devices · live or typing its id above the maximized feed.
- **Flink Platform Grafana dashboard** ([#581](https://github.com/osowski/confluent-platform-gitops/issues/581)): a platform owner's view of CP Flink on every cluster, with the peak CPU cores allocated to Flink in the selected time range, cores in use over time, and fleet inventory and health.
  Each cluster in its inventory table links to the per-job **Flink** dashboard ([docs](confluent-flink.md#flink-platform-dashboard)).
- **`ttm` model server for the Flink AI functions** ([#574](https://github.com/osowski/confluent-platform-gitops/issues/574)): `flink-resources` runs `model-server-ttm` on every cluster, with its model download kept on a PVC and ingress limited to Flink pods where the CNI enforces NetworkPolicy.
  Flink SQL reaches it at `http://model-server-ttm.flink.svc.cluster.local:8080/v1/forecast`.
- **AI functions in the `default` Flink environment** ([#575](https://github.com/osowski/confluent-platform-gitops/issues/575)): `default` can run `AI_FORECAST` and `AI_DETECT_ANOMALIES` once `flink-resources` has synced and the `ttm` model server is Ready, with no manual steps.
  Before deleting a cluster, drop the functions and delete the artifact first ([ADR-0026](../adrs/0026-cmf-ai-functions-in-owning-applications.md#consequences)).
- **AI functions in the `colors-env` and `shapes-env` Flink environments** ([#576](https://github.com/osowski/confluent-platform-gitops/issues/576)): `AI_FORECAST` and `AI_DETECT_ANOMALIES` are registered in both environments as soon as `colors-and-shapes` syncs, with the `ttm` model server's URL set.
  Calls work once the `flink-resources` model server pod is Ready ([README](../workloads/colors-and-shapes/README.md#ai-functions)).
- **Device Trust Mesh agent log trail** ([#555](https://github.com/osowski/confluent-platform-gitops/issues/555)): every agent logs a JSON line for each step of each task, from `received` to `committed`, in `kubectl logs -c fluent-bit` on the mesh workers and in the Ray dashboard's replica logs.
  Follow one task with `jq 'select(.dtm.task_id == "...")'` ([README](../workloads/device-trust-mesh/README.md#following-one-task)).
- **CMF SQL Assistant with Gemini on every cluster** ([#553](https://github.com/osowski/confluent-platform-gitops/issues/553)): ask questions in plain language in the CMF UI and get Flink SQL back, such as "what was the approval path for device dev-0007?" for the Device Trust Mesh on `eks-demo`.
  No key is needed to deploy; to turn it on, add your Gemini key to the cluster by hand ([runbook](../workloads/cmf-operator/README.md#sql-assistant-api-key)).
- **CMF compile workers on every cluster** ([#562](https://github.com/osowski/confluent-platform-gitops/issues/562)): `flink-demo-rbac`, `flink-demo-rbac-mtls` and `eks-demo` each run one compile worker, so `USING JAR 'cmf://...'` UDFs compile there too.
- **Flink dashboard job health rows** ([#527](https://github.com/osowski/confluent-platform-gitops/issues/527)): collapsed **Checkpoints**, **Restarts and uptime** and **Lag** rows show, for each selected job or statement, checkpoint duration and failures, restarts, and Kafka and event-time lag.
- **Flink dashboard covers Flink SQL compute pools** ([#525](https://github.com/osowski/confluent-platform-gitops/issues/525)): Prometheus scrapes every Flink cluster in any namespace, including CMF compute pools, with no per-namespace Service.
  The **Flink** dashboard selects by namespace, cluster and job (one per SQL statement on a shared pool), and shows TaskManager heap.
- **Agentic Device Trust Mesh on `flink-demo`** ([#441](https://github.com/osowski/confluent-platform-gitops/issues/441)): a demo where AI agents on KubeRay decide device trust by exchanging A2A messages over Kafka, with Flink SQL keeping device and customer context and risk signals fresh, and a local Ollama `qwen3:4b` model doing the reasoning.
  A live UI at `https://device-trust-mesh.flink-demo.confluentdemo.local` shows each device's trust status, the agent traffic and the messages agents exchange, and `kubectl create -f workloads/device-trust-mesh/reset-job.yaml` clears it between sessions.
  Opt in with the `kuberay-operator` and `device-trust-mesh` Applications; see the [use-case README](../workloads/device-trust-mesh/README.md).
- **Device Trust Mesh on `eks-demo`** ([#487](https://github.com/osowski/confluent-platform-gitops/issues/487)): the mesh runs at 100 devices with two replicas per agent, OAuth/RBAC for every Kafka and Schema Registry client, and Ollama on a GPU node, at `https://dtm.eks-demo.platform.dspdemos.com`.
  A **Device Trust Mesh** Grafana dashboard tracks agent hop, context-tool, materialization and LLM latency against the targets, and the Ray dashboard is at `https://ray.eks-demo.platform.dspdemos.com` (VPC only, no auth).
  Set `gpu_node_group_enabled = true` and run `terraform apply` first; it also creates the mesh's OAuth client secrets.
- **eks-demo node autoscaling and GPU scheduling** ([#494](https://github.com/osowski/confluent-platform-gitops/issues/494)): cluster-autoscaler grows `workers-v2` between 4 and 10 nodes on demand, and the NVIDIA device plugin makes the GPU node's `nvidia.com/gpu` schedulable.

### Changed
- **`eks-demo` Terraform plans show only the changes you make** ([#595](https://github.com/osowski/confluent-platform-gitops/issues/595)): the bastion AMI, node AMI release and EKS add-on versions are pinned, so a routine apply no longer replaces the bastion or rolls the nodes.
  Bump them deliberately ([README](../terraform/clusters/eks-demo/README.md#updating-pinned-versions)).
- **CMF statement status updates within seconds on all clusters** ([#591](https://github.com/osowski/confluent-platform-gitops/issues/591)): the Flink operator reconciles every 10s instead of every minute, so a statement shows RUNNING or COMPLETED soon after its job does.
- **CMF 2.5.0 and Flink SQL on Flink 2.3 on all clusters** ([#550](https://github.com/osowski/confluent-platform-gitops/issues/550)): every compute pool runs `cp-flink-sql:2.3-cmf2.5-cp1` on Flink Kubernetes Operator 1.16.1-cp1, so Flink 2.3 SQL features (process table functions, batch statements) work.
  Pools start without their 1.19 state: rebuild the cluster rather than upgrading in place. CMF compiles only Flink 2.3. Only flink-demo has a compile worker, so `cmf://` UDFs load only there ([ADR-0023](../adrs/0023-cmf-2-5-flink-2-3-sql-compilation.md)).
- **Device Trust Mesh context service runs as its own Deployment on eks-demo** ([#557](https://github.com/osowski/confluent-platform-gitops/issues/557)): `device-trust-mesh-context` has its own image and Keycloak client `sa-dtm-context`, so rolling it leaves the agents alone and agents no longer read the context topics directly.
  Run `terraform apply` for the new client secret before syncing ([ADR-0022](../adrs/0022-dtm-context-service-off-ray-serve.md)).
- **Device Trust Mesh schemas come from flink-sandbox** ([#469](https://github.com/osowski/confluent-platform-gitops/issues/469)): the schemas and their ConfigMaps are generated in `osowski/flink-sandbox` and pulled in as a Kustomize remote base pinned to a `device-trust-mesh-v*` release, the same one eks-demo's images run.
  Edit schemas there; this repo keeps the Schema CRs ([ADR-0021](../adrs/0021-device-trust-mesh-schemas-from-flink-sandbox.md)).
- **Flink dashboard shows one line per statement** ([#545](https://github.com/osowski/confluent-platform-gitops/issues/545)): checkpoint and uptime panels no longer split a re-created statement into two series, and **Restarts in range** is a stat panel.
- **eks-demo Device Trust Mesh Flink pool scales out by TaskManager** ([#524](https://github.com/osowski/confluent-platform-gitops/issues/524)): 5-slot TaskManagers (2 CPU, 4 GiB, managed memory 0.1) run the statements on two TaskManagers, with nearly three times the heap per statement, and the pool adds a TaskManager for each further 5 statements.
  Roll it out as in the README's "Growing the shared pool".
- **eks-demo Schema Registry honors group role bindings** ([#505](https://github.com/osowski/confluent-platform-gitops/issues/505)): it reads the token's `groups` claim like the Kafka listeners, so subject bindings on Keycloak groups (`colors`, `shapes`, `dtm-*`) now apply.
- **Flink Kubernetes Operator watches new namespaces without a restart** ([#505](https://github.com/osowski/confluent-platform-gitops/issues/505)): `kubernetes.operator.dynamic.namespaces.enabled` is on for all clusters, so a `watchNamespaces` change takes effect within about 5 minutes.
  Restart the operator once after this lands so it reads the new setting.
- **Terraform state locks in S3 instead of DynamoDB** ([#493](https://github.com/osowski/confluent-platform-gitops/issues/493)): both Terraform roots set `use_lockfile` in place of the deprecated `dynamodb_table`, and require Terraform >= 1.11.
  Run `terraform init -reconfigure` once in each existing checkout.
- **Vault and Kafka Connect disabled by default on `flink-demo`** ([#478](https://github.com/osowski/confluent-platform-gitops/issues/478)): frees CPU and memory on the kind VM; uncomment them in the cluster's kustomizations to re-enable.
- **`flink-demo` infra keeps CPU at peak** ([#476](https://github.com/osowski/confluent-platform-gitops/issues/476)): cert-manager, trust-manager and Traefik get CPU requests, and the RustFS CPU limit rises to 2, so they no longer crash-loop when workloads saturate the kind VM.
- **CMF 2.4.4, CFK 3.3.1 and Flink Kubernetes Operator 1.15.0-cp4 on all clusters** ([#442](https://github.com/osowski/confluent-platform-gitops/issues/442)): enables stateful shared compute pools (stop/resume no longer loses statement state) and picks up CFK's Flink status and `KafkaTopic` fixes. RBAC/mTLS/EKS clusters rendered but not live-tested in this change.
- **C3's CMF (CP Flink UI) integration disabled by default** ([#439](https://github.com/osowski/confluent-platform-gitops/issues/439)): `confluent.controlcenter.cmf.enable` is now `false` on all four clusters, since the CMF UI is the primary CP Flink UI going forward.
- **`flink-agents` no longer created by default on `flink-demo`** ([#439](https://github.com/osowski/confluent-platform-gitops/issues/439)): it sat unsynced most of the time; apply it manually per the [Flink Agents README](../workloads/flink-agents/README.md) when needed.
- **flink-agents Ollama default flipped to native macOS host** ([#439](https://github.com/osowski/confluent-platform-gitops/issues/439)): in-cluster Ollama is now opt-in per overlay instead of the default.

### Removed
- **Device Trust Mesh on `flink-demo`** ([#558](https://github.com/osowski/confluent-platform-gitops/issues/558)): the mesh runs on eks-demo only. The flink-demo `device-trust-mesh` and `kuberay-operator` Applications, their overlays and the UI route are gone.
  If they were applied on flink-demo, delete both Applications and the `device-trust-mesh` namespace.

### Fixed
- **Device Trust Mesh Ray workers always become Ready on eks-demo** ([#564](https://github.com/osowski/confluent-platform-gitops/issues/564)): each mesh worker holds one replica of every 2-replica agent, so a session reset or Ray restart no longer stalls on a worker with no Serve proxy.
- **Re-creating the Device Trust Mesh task router no longer re-runs every conversation** ([#549](https://github.com/osowski/confluent-platform-gitops/issues/549)): `dtm-a2a-task-router` resumes from its committed offsets instead of re-sending every retained `device.events` record to the agents.
  Roll it out by deleting `dtm-a2a-task-router` and syncing `device-trust-mesh`.
- **Other Flink SQL pools stop leaking Kafka producers** ([#544](https://github.com/osowski/confluent-platform-gitops/issues/544)): `shapes-pool`, `colors-pool`, `pool` and `secure-sql-pool` now chain operators like `dtm-shared-pool`, so long-running statements writing to Kafka no longer leak a producer thread on every checkpoint.
  CMF rejects a pool update while statements run, so delete each pool's statements before syncing; the sync re-creates the ones in Git.
- **Device Trust Mesh TaskManagers no longer run out of memory** ([#541](https://github.com/osowski/confluent-platform-gitops/issues/541)): `dtm-shared-pool` chains operators again, so its Kafka sinks stop leaking a producer thread on every checkpoint and the statements stop restarting every 1 to 2 hours.
  Roll it out as in the README's "Growing the shared pool".
- **eks-demo KRaft controllers spread across nodes** ([#500](https://github.com/osowski/confluent-platform-gitops/issues/500)): preferred pod anti-affinity keeps one node loss from taking down the whole quorum.
- **eks-demo node group updates no longer stall on Schema Registry** ([#498](https://github.com/osowski/confluent-platform-gitops/issues/498)): its PodDisruptionBudget allows one of the two replicas to be evicted, so node drains and AMI updates complete.
- **RustFS starts on `eks-demo`** ([#491](https://github.com/osowski/confluent-platform-gitops/issues/491)): the pod sets `fsGroup: 10001` so the non-root server can write its gp3 EBS volume instead of crash-looping on `Permission denied`.

## [0.10.0] - 2026-09-29

### Changed
- **minio replaced with RustFS** ([#431](https://github.com/osowski/confluent-platform-gitops/issues/431)): quay.io/minio/minio moved to the license-gated AIStor product with no free path back, superseding the short-lived `quay.io/osowski/minio` mirror ([#430](https://github.com/osowski/confluent-platform-gitops/issues/430)) — neither the original nor the mirrored image can run without a paid license. Storage backend is now RustFS (Apache-2.0, quay.io-hosted), same ports and bucket layout.
  Breaking change for any cluster already running workloads against minio — see the cutover runbook in [PR #434](https://github.com/osowski/confluent-platform-gitops/pull/434) before applying to a live cluster.

## [0.9.0] - 2026-09-17

### Added
- **`secure-sql` Flink SQL tenant on `flink-demo-rbac-mtls`** ([#377](https://github.com/osowski/confluent-platform-gitops/issues/377)): the cluster's first client-facing mTLS path — a Flink SQL statement's Kafka connection now authenticates with a cert-manager-issued client certificate instead of Keycloak OAuth, with the CMF-side `FlinkSecret` holding only file paths, never certificate bytes. See [ADR-0011](../adrs/0011-flink-sql-kafka-mtls-cert-manager.md).
- **`scripts/generate-hosts-entries.sh`** ([#370](https://github.com/osowski/confluent-platform-gitops/issues/370)): prints a `/etc/hosts` block for a cluster, discovered directly from its overlay manifests instead of hand-maintained. Defaults to `127.0.0.1` on macOS, auto-detects the public IP on a remote Linux VM, and prompts otherwise. Also fixed a `schemaregistry` → `schema-registry` typo it caught in `flink-demo`'s existing hand-written block.
- **flink-resources now deployed on the RBAC clusters too** ([#349](https://github.com/osowski/confluent-platform-gitops/issues/349)): `flink-demo-rbac`, `flink-demo-rbac-mtls`, and `eks-demo` now run the same `flink-resources` Application as `flink-demo` (CMFRestClass + `default` FlinkEnvironment + generic Flink SQL demo), with a new `oauth` Kustomize Component layering on OAuth authentication and a dedicated `default`-env credential chain. `confluent-resources` grants `cmf`/`admin` a `ClusterAdmin` `ConfluentRolebinding` scoped to `default` — without it, CMF rejects FlinkApplication writes with a 401 (see [flink-resources README](../workloads/flink-resources/README.md#who-can-write-to-the-default-environment-rbac-clusters)). Part of [#345](https://github.com/osowski/confluent-platform-gitops/issues/345).
- **colors-and-shapes demo now available on flink-demo** ([#347](https://github.com/osowski/confluent-platform-gitops/issues/347)): a new Application deploys the shapes/colors two-tenant Flink demo (JAR + SQL side by side) anonymously, extracted from `flink-resources-rbac` with all OAuth-specific fields stripped. RBAC clusters gain the same demo, plus their K8s RBAC and OAuth layer, in a later phase. Part of [#345](https://github.com/osowski/confluent-platform-gitops/issues/345).
- **flink-demo — CMF environment catalog enabled** ([#335](https://github.com/osowski/confluent-platform-gitops/issues/335)): `_env_flink-demo`-style catalogs now let Flink SQL DDL run without any grant on `_confluent_sr_catalog`, testing whether Confluent Cloud Kafka access can skip that Confluent-internal topic entirely.
- **eks-demo — Flink SQL CR chain and CMF secret encryption** ([#324](https://github.com/osowski/confluent-platform-gitops/issues/324)): completes the fleet-wide rollout of the declarative Flink SQL chain, with `encryption.enabled: true` and a valid 32-byte key. Part of [#318](https://github.com/osowski/confluent-platform-gitops/issues/318).
- **flink-demo-rbac-mtls — Flink SQL CR chain and CMF secret encryption** ([#323](https://github.com/osowski/confluent-platform-gitops/issues/323)): the shared `flink-resources-rbac` CR chain is now verified on the mTLS cluster, with `encryption.enabled: true` and a valid 32-byte key brought over from [#321](https://github.com/osowski/confluent-platform-gitops/issues/321). Part of [#318](https://github.com/osowski/confluent-platform-gitops/issues/318).
- **ArgoCD health checks for CMF-backed Flink resources** ([#320](https://github.com/osowski/confluent-platform-gitops/issues/320)): the eight Flink kinds (`FlinkEnvironment`, `FlinkApplication`, and the six CFK 3.3 Flink SQL CRDs) now report Degraded with the CMF error message instead of a misleading Healthy, so broken catalogs and failed statements are visible and sync waves actually gate. Part of [#318](https://github.com/osowski/confluent-platform-gitops/issues/318).

### Changed
- **CMF 2.4.1 upgrade on all clusters** ([#374](https://github.com/osowski/confluent-platform-gitops/issues/374)): CMF operator chart 2.4.0 → 2.4.1 (bug-fix/CVE patch, no new required values) and `flink-kubernetes-operator` 1.140.3 → 1.150.3 (`1.15.0-cp3`, the CMF 2.4.x-paired line — the prior 1.14.0-cp3 pin was already below the documented floor) across all four clusters. Also bumped every `cp-flink-sql` compute pool image `1.19-cp8` → `1.19-cp10`, fixing a silent bug where `cp8` ignored a `FlinkApplication`'s `--user-jar-uris` and never loaded UDFs.
- **colors-and-shapes replaces flink-rbac + flink-resources-rbac on the RBAC clusters** ([#348](https://github.com/osowski/confluent-platform-gitops/issues/348)): `flink-demo-rbac`, `flink-demo-rbac-mtls`, and `eks-demo` now run the same `colors-and-shapes` Application as `flink-demo`, with Kubernetes RBAC and Keycloak OAuth layered on via a new `rbac-oauth` Kustomize Component instead of two separate Applications. Part of [#345](https://github.com/osowski/confluent-platform-gitops/issues/345).
- **flink-resources collapses cp-flink-sql-sandbox into one Application** ([#346](https://github.com/osowski/confluent-platform-gitops/issues/346)): the generic Flink SQL demo (topics, schemas, catalog, database, compute pool) now lives in `flink-resources` alongside a single `default` FlinkEnvironment, replacing the separate `cp-flink-sql-sandbox` Application and the `env1`/`default-flink-env` naming split. Part of [#345](https://github.com/osowski/confluent-platform-gitops/issues/345).
- **flink-resources-rbac — Flink SQL resources now declarative** ([#322](https://github.com/osowski/confluent-platform-gitops/issues/322)): the two 744-line `sql-init` PostSync hook Jobs and their JSON ConfigMaps are replaced by 20 CFK 3.3 custom resources, so catalogs, databases, compute pools, and statements are visible, diffable, and prunable in ArgoCD. Schema Registry now authenticates with `OAUTHBEARER` and CMF-managed token refresh, retiring the `STATIC_TOKEN` that had to be re-minted on every sync. Part of [#318](https://github.com/osowski/confluent-platform-gitops/issues/318).
- **cp-flink-sql-sandbox — Flink SQL resources now declarative** ([#319](https://github.com/osowski/confluent-platform-gitops/issues/319)): the catalog, database, and compute pool are CFK 3.3 `FlinkKafkaCatalog`/`FlinkKafkaDatabase`/`FlinkComputePool` CRs instead of two PostSync hook Jobs, so they are visible and prunable in ArgoCD rather than fire-and-forget. Part of [#318](https://github.com/osowski/confluent-platform-gitops/issues/318).
- **CMF UI native SSO on the RBAC clusters** ([#356](https://github.com/osowski/confluent-platform-gitops/issues/356)): `cmf.ui.auth` now sets `basicAuthEnabled: false`/`ssoEnabled: true`, so logging into the CMF UI redirects through Keycloak instead of falling back to CMF's basic-auth form. Paved the way for retiring `oauth2-proxy-cmf` below.

### Removed
- **oauth2-proxy-cmf retired on the RBAC clusters** ([#362](https://github.com/osowski/confluent-platform-gitops/issues/362)): `cmf-ui.*` now routes directly to the CMF service, same as `cmf.*`, relying on CMF's native SSO instead of a dedicated reverse proxy. Removes the `oauth2-proxy-cmf` Application and the `cmf-ui` Keycloak client on `flink-demo-rbac`, `flink-demo-rbac-mtls`, and `eks-demo`. Part of [#345](https://github.com/osowski/confluent-platform-gitops/issues/345).

### Fixed
- **colors/shapes JAR FlinkApplications no longer crash-loop on Schema Registry OAuth** ([#400](https://github.com/osowski/confluent-platform-gitops/issues/400)): these JARs run their own unshaded Kafka/Schema-Registry clients and never picked up `colors-pool`/`shapes-pool`'s (shaded) allow-list. Each `FlinkApplication` now sets the unshaded property directly (see [ADR-0013](../adrs/0013-schema-registry-oauth-allowed-urls-unshaded.md)).
- **JAR Flink pipelines now deserialize Avro on every cluster** ([#341](https://github.com/osowski/confluent-platform-gitops/issues/341)): eks-demo pinned a hand-built amd64 image whose JAR was the JSON-only build, so the job emitted an error record per event while never leaving `RUNNING`. The image is now multi-arch, letting eks-demo consume the base pin and removing its `FlinkApplication` image override entirely.
- **eks-demo producers now emit Avro, unblocking the Flink SQL statements** ([#338](https://github.com/osowski/confluent-platform-gitops/issues/338)): the pinned amd64 producer image was built without the Avro serializer and wrote plain JSON, so every statement restart-looped on `Unknown magic byte!` while the JAR pipeline (which does its own parsing) looked healthy. Now pins `v0.2.1-avro-amd64`; verified end-to-end on eks-demo with 8k+ records and zero deserialization errors.
- **eks-demo nodes now register when an AZ is at its NAT gateway quota** ([#333](https://github.com/osowski/confluent-platform-gitops/issues/333)): new `nat_gateway_az` variable steers the single NAT gateway to an AZ with headroom, so `CreateNatGateway` no longer fails and strands the private subnets without a default route. Added the `ec2` interface VPC endpoint that AL2023 `nodeadm` needs before kubelet starts — without it nodes boot healthy in EC2 but never join the cluster.
- **CMF secret encryption now actually enabled on flink-demo-rbac** ([#321](https://github.com/osowski/confluent-platform-gitops/issues/321)): `encryption.enabled: true` was never set (the chart defaults it to `false`) and the committed key was 36 bytes where CMF accepts only 16 or 32 — so encryption was off and would have failed had it been switched on. Required by the `FlinkSecret` CRD; enabling it on an existing CMF database needs a database reset (procedure in the cluster README). Part of [#318](https://github.com/osowski/confluent-platform-gitops/issues/318).

### Documentation
- **Flink SQL CR constraints and preview-adoption ADR** ([#326](https://github.com/osowski/confluent-platform-gitops/issues/326)): `architecture.md` is now the canonical reference for the Flink SQL dependency chain, its sync-wave scheme, and the constraints that are not validated by CFK — notably the three-way secret naming rule and the status fields that cannot be used as health signals; [ADR-0010](../adrs/0010-adopt-cfk-preview-flink-sql-crds.md) records the decision to adopt preview CRDs. Part of [#318](https://github.com/osowski/confluent-platform-gitops/issues/318).
- **Colima inotify limit required for local kind clusters**: documented the one-time `fs.inotify.max_user_instances` increase (default `128` is too low) plus a "Too Many Open Files" troubleshooting section, since exhausting it breaks `kube-proxy`/`coredns` and prevents Kafka brokers from starting.

## [0.8.2] - 2026-07-17

### Added
- **flink-demo-rbac — CMF UI browser login** ([#311](https://github.com/osowski/confluent-platform-gitops/issues/311)): new `cmf-ui.flink-demo-rbac…` host fronted by oauth2-proxy provides Keycloak SSO to the CMF UI (and its artifacts upload page); the existing `cmf.*` host stays direct for CLI/API bearer access. Requires a `cmf-ui.*` `/etc/hosts` entry. (Native CMF SSO evaluated as a follow-up in [#312](https://github.com/osowski/confluent-platform-gitops/issues/312).)
- **CMF UI endpoint on all clusters** ([#313](https://github.com/osowski/confluent-platform-gitops/issues/313)): uniform `cmf-ui.<cluster>` host — Keycloak SSO via oauth2-proxy on flink-demo-rbac-mtls and eks-demo, direct pass-through on flink-demo; oauth2-proxy/realm-sync refactored to be cluster-generic. (flink-demo-rbac-mtls `cmf.*` also brought to HTTPS.)

### Fixed
- **Control Center SSO on flink-demo-rbac-mtls** ([#316](https://github.com/osowski/confluent-platform-gitops/issues/316)): the shared base realm's `controlcenter` client now lists both the flink-demo-rbac and flink-demo-rbac-mtls redirect URIs, so a fresh mtls Keycloak import registers the mtls callback (previously only flink-demo-rbac's, causing `Invalid parameter: redirect_uri`). eks-demo (own realm) unaffected.

## [0.8.1] - 2026-07-16

### Added
- **CMF Artifact Management on all clusters** ([#306](https://github.com/osowski/confluent-platform-gitops/issues/306)): CMF 2.4.0 artifact management enabled fleet-wide, backed by the in-cluster MinIO (dedicated `artifacts` bucket, `basePath: s3://artifacts/cmf`); credentials injected via `extraEnv` from the reflected `minio-credentials` secret.

### Fixed
- **HTTPS on MinIO, CMF, and Schema Registry endpoints** ([#309](https://github.com/osowski/confluent-platform-gitops/issues/309)): the previously HTTP-only `s3`, `s3-console`, `cmf`, and `schema-registry` IngressRoutes now serve valid HTTPS via per-route cert-manager `Certificate`s + `websecure`/`tls` on flink-demo and flink-demo-rbac; eks-demo's `cmf` route likewise gets a proper cert (was falling back to Traefik's default self-signed cert).

## [0.8.0] - 2026-07-15

### Added
- **CFK Flink SQL controllers (RFC 68, preview)** ([#304](https://github.com/osowski/confluent-platform-gitops/issues/304)): enabled `enableFlinkSQL` on CFK 3.3.0 and whitelisted the six new CRDs (`FlinkComputePool`, `FlinkKafkaCatalog`, `FlinkKafkaDatabase`, `FlinkStatement`, `FlinkSecret`, `FlinkEnvironmentSecretMapping`) so CMF Flink SQL objects can be managed declaratively via GitOps.
- **Headlamp Kubernetes dashboard on all clusters** ([#148](https://github.com/osowski/confluent-platform-gitops/issues/148)): token-based login, reachable at `headlamp.<cluster>.<domain>`; new clusters get it automatically via `new-cluster.sh`. (Keycloak SSO deferred to a future auth-proxy design.)
- **flink-demo-rbac — Flink SQL statement pipeline** ([#158](https://github.com/osowski/confluent-platform-gitops/issues/158)): standalone RBAC-secured Flink SQL `INSERT INTO` statement that reads the existing `shapes-input` topic and writes enriched records to a new `shapes-sql-output` topic, created via the CMF Statements API by the shapes init job. Coexists with the JAR FlinkApplications (same input, parallel output); scale `shapes-producer` to 1 to feed it. Requires CMF chart 2.3.1; Flink SQL image bumped to `cp-flink-sql:1.19-cp8`.
- **flink-demo — in-cluster image registry** ([#281](https://github.com/osowski/confluent-platform-gitops/issues/281)): `registry:2` at pinned ClusterIP `10.96.0.50:5000`, with per-node containerd `hosts.toml` written by an ArgoCD PostSync-hook Job. Requires a freshly created kind cluster to pick up the new containerd `config_path` setting.
- **flink-demo-rbac-mtls — Kafka↔KRaft controller mTLS** ([#273](https://github.com/osowski/confluent-platform-gitops/issues/273)): controller quorum listener now uses cert-manager-issued mTLS (cert CN→`User:kafka`) while OIDC/RBAC stays for all other auth. Changing listener auth requires a clean CFK redeploy (see cluster README).
- **flink-demo-rbac-mtls — inter-broker (REPLICATION listener) mTLS** ([#274](https://github.com/osowski/confluent-platform-gitops/issues/274)): broker-to-broker replication now TLS + mandatory client certs; internal OAuth clients (SR/C3/CMF) unaffected. Cert renewal verified live: CFK performs an automatic URP-gated one-broker-at-a-time roll (see cluster README).

### Changed
- **CMF 2.4.0 upgrade on all clusters** ([#304](https://github.com/osowski/confluent-platform-gitops/issues/304)): CMF operator chart 2.3.1 → 2.4.0 and cp-flink Kubernetes operator (`flink-kubernetes-operator`) 1.140.1 → 1.140.3 (`1.14.0-cp3`, latest patch on the CMF-paired 1.14.x line) across all four clusters; `cp-flink-sql:1.19-cp8` unchanged (≥ the 1.19-cp7 interop floor).
- **CFK 3.2.3 → 3.3.0 on all clusters** ([#304](https://github.com/osowski/confluent-platform-gitops/issues/304)): operator chart `0.1514.76` → `0.1718.10` and `confluent-init-container` `3.1.1` → `3.3.0` (required for the 3.3.0 `cfkprober` liveness probe). CP data-plane application images stay pinned at `8.2.0` — this is an operator-only upgrade, no Kafka/SR/C3 version change.
- **Operator baseline alignment on all clusters** ([#302](https://github.com/osowski/confluent-platform-gitops/issues/302)): CMF operator chart 2.3.0 → 2.3.1 on flink-demo, flink-demo-rbac-mtls, and eks-demo (flink-demo-rbac was already there), aligning every cluster with the officially-paired CMF 2.3.1 + `cp-flink-sql:1.19-cp8` release; CFK chart 0.1514.19 (3.2.1) → 0.1514.76 (3.2.3, latest 3.2.x patch — supports CP 7.4–8.2) on all four clusters. FKO verified already at the latest 1.140.1 (`1.14.0-cp1`), the version paired with CMF 2.3.x — no change. Also bumped the cp-flink-sql-sandbox compute pool image `1.19-cp5` → `1.19-cp8` — cp5 is below the 1.19-cp7 minimum for CMF 2.3.x and fails statement-plan loading with a `key.format requires ... confluent.key.fields` error.

### Fixed
- **`workloads` AppProject permits ValidatingAdmissionPolicy** ([#304](https://github.com/osowski/confluent-platform-gitops/issues/304)): CFK 3.2.3 renders a KRaft-migration `ValidatingAdmissionPolicy`/`ValidatingAdmissionPolicyBinding` on Kubernetes ≥1.30; added both to the project's `clusterResourceWhitelist` so `cfk-operator` syncs cleanly (previously failed with "resource ... is not permitted in project workloads").

## [0.7.0] - 2026-05-13

### Added
- **Terraform remote state and reusable EKS module** ([#254](https://github.com/osowski/confluent-platform-gitops/issues/254)): S3+DynamoDB backend for `dns-bootstrap` and `eks-demo`; EKS cluster resources extracted into `terraform/modules/eks-cluster/` with per-cluster instance roots under `terraform/clusters/`
- **eks-demo cluster — AWS EKS reference deployment** ([#24](https://github.com/osowski/confluent-platform-gitops/issues/24))
  - Private EKS cluster (Kubernetes 1.35) with Terraform-managed infrastructure — VPC, IAM, IRSA, and EBS CSI driver — accessed exclusively through an SSM+SOCKS5 bastion tunnel with no public Kubernetes API endpoint exposed
  - AWS-native ingress replacing Traefik: AWS Load Balancer Controller (ALB), ExternalDNS with automatic Route53 registration, and ACM-backed TLS for all public service endpoints across `platform.dspdemos.com`
  - Full Confluent Platform stack with Keycloak OAuth/OIDC SSO, MDS authorization, and 40 ConfluentRoleBindings covering admin, operator service accounts, and group-scoped flink-shapes/flink-colors permissions
  - CMF operator with PostgreSQL backend and Flink Kubernetes Operator managing FlinkApplications across `flink-shapes` and `flink-colors` namespaces with MinIO providing S3-compatible checkpoint storage
  - External-secrets operator added as infrastructure application; Schema Registry replicas set to 2 for drain-safe node upgrades
- **`clone-cluster.sh` script**: Clone an existing cluster's GitOps configuration as the starting point for a new cluster
- **`cmf-examples-catalog` added to all cluster overlays**: Enables Flink SQL and streaming example catalogs across all demo clusters

### Changed
- **flink-demo-rbac component upgrades**: CMF 2.2.0 → 2.3, CFK → 3.2.1, Control Center 2.4.0 → 2.5.0 (required for CMF 2.3 compatibility)

## [0.6.1] - 2026-04-15

### Added
- **Flink Agents demo with Ollama LLM backend on flink-demo cluster** ([#163](https://github.com/osowski/confluent-platform-gitops/issues/163))
  - Deploys Flink Agents workflow and ReAct agent quickstarts as CMF-managed `FlinkApplication` resources, using Ollama as the local LLM backend
  - `OLLAMA_ENDPOINT` and `OLLAMA_MODEL` are runtime-configurable via env vars; `ollama-host-mode` Kustomize component switches inference target between in-cluster and native macOS host

### Changed
- Add Prometheus metrics reporter to `env1` ComputePool, consistent with Flink Application defaults and flink-demo-rbac compute pools.
- Replaced s3proxy with MinIO in flink-demo cluster; adds reflector for secret distribution and MinIO console UI
- Consolidated all standalone ingress ArgoCD Applications into `infra-ingresses` and `workload-ingresses` per cluster; updated `new-cluster.sh` to scaffold ingress overlays automatically.

## [0.6.0] - 2026-04-08

### Added
- **flink-demo-rbac cluster with multi-user RBAC** ([#76](https://github.com/osowski/confluent-platform-gitops/issues/76))
  - New cluster variant demonstrating group-based namespace isolation with Keycloak OAuth, MDS authorization, and Kubernetes RBAC across 11 demo users (shapes/colors/admin groups)
  - Keycloak identity provider with pre-configured realm, OAuth clients for CMF/Control Center/Kafka, and OIDC SSO login
  - CMF operator with dedicated PostgreSQL backend, OAuth authentication, and ConfluentRoleBindings for group-scoped Flink resources
  - FlinkEnvironments and FlinkApplications per group with Flink SQL catalogs, Kafka topic RBAC, and S3 checkpointing via MinIO
  - Infrastructure refactors: MinIO as dedicated infrastructure app, mds-keygen as standalone application, KafkaTopics/Schemas moved to application-specific namespaces

### Changed
- **Standardized cluster README.md structure** ([#159](https://github.com/osowski/confluent-platform-gitops/issues/159))
  - Consolidated `flink-demo` and `flink-demo-rbac` READMEs into a common template with consistent sections
  - Updated `templates/new-cluster/README.md.template` with the standardized structure

## [0.5.2] - 2026-03-19

## [0.5.1] - 2026-03-18

## [0.5.0] - 2026-03-06

### Added
- **Automation script: new-application.sh** ([#46](https://github.com/osowski/confluent-platform-gitops/issues/46))
  - Scaffold application structure with single command: `./scripts/new-application.sh <app-name> <type> <cluster>`
  - Creates complete directory structure for workload (Kustomize) or infrastructure (Helm) applications
- **CP Flink SQL Sandbox application for flink-demo cluster** ([#57](https://github.com/osowski/confluent-platform-gitops/issues/57))
  - New `cp-flink-sql-sandbox` application enables running [cp-flink-sql demo](https://github.com/rjmfernandes/cp-flink-sql) out of the box
  - Includes README with endpoints and getting started instructions
- **flink-demo cluster README** ([#57](https://github.com/osowski/confluent-platform-gitops/issues/57))
  - Comprehensive cluster documentation at `clusters/flink-demo/README.md`
- **Automation script: validate-cluster.sh** ([#45](https://github.com/osowski/confluent-platform-gitops/issues/45))
  - Comprehensive validation suite for cluster configuration: `./scripts/validate-cluster.sh <cluster-name> [--verbose]`
- **Automation script: update-repo-urls.sh** ([#44](https://github.com/osowski/confluent-platform-gitops/issues/44))
  - Update all repository URLs after forking with single command: `./scripts/update-repo-urls.sh <new-url> [--dry-run]`
- **Automation script: new-cluster.sh** ([#43](https://github.com/osowski/confluent-platform-gitops/issues/43))
  - Scaffold new cluster directory structure with single command: `./scripts/new-cluster.sh <cluster-name> <domain>`
- **Adoption guide for repository usage and fork customization** ([#15](https://github.com/osowski/confluent-platform-gitops/issues/15))
  - New `docs/adoption-guide.md` provides strategic routing hub for users adopting this repository
  - Five adoption paths: local development, deploy to cluster, customize infrastructure, add/modify workloads, fork customization
  - Cross-references existing detailed guides without content duplication
- **PodMonitor for CFK components in confluent-resources** ([#37](https://github.com/osowski/confluent-platform-gitops/issues/37))
  - Added `PodMonitor` resource to enable Prometheus metrics scraping from all Confluent for Kubernetes (CFK) managed components
  - Metrics exposed by default on port 7778 via Prometheus JMX Exporter
  - Updated `docs/confluent-platform.md` with PodMonitor configuration details, verification steps, and Grafana dashboard integration guidance

### Changed
- **Addressed TODO items for code organization and documentation** ([#65](https://github.com/osowski/confluent-platform-gitops/issues/65))
  - Replaced imperative FlinkEnvironment creation in compute pool Job with declarative FlinkEnvironment CR (`flink-environment-env1.yaml`)
  - Moved Kafka external listener configuration from base to flink-demo overlay for better cluster-specific separation
  - Separated SchemaRegistry IngressRoute into dedicated file (`schema-registry-ingress.yaml`) within confluent-resources with overlay-based hostname patching
  - Added External Access Patterns section to architecture.md documenting Kafka NodePort configuration for flink-demo cluster
- **Updated Confluent Platform and Flink components to latest versions** ([#63](https://github.com/osowski/confluent-platform-gitops/issues/63))
  - Confluent Manager for Apache Flink (CMF): 2.1.0 → 2.2.0
  - Confluent Platform images: 8.1.0 → 8.2.0
  - Confluent init container: 3.1.0 → 3.1.1
  - Control Center next-gen: 2.2.0 → 2.4.0
  - Prometheus/AlertManager enterprise: 2.2.0 → 2.4.0
  - Flink image: 1.19.1-cp1 → 1.20.3-cp1
  - Confluent CLI: latest → 4.53.0 (pinned version)
  - Updated documentation references in `docs/confluent-flink.md`

### Fixed
- **Flink ServiceMonitor job label alignment with jmx-monitoring-stacks dashboards** ([#36](https://github.com/osowski/confluent-platform-gitops/issues/36))
  - Removed `jobLabel: type` from the Flink `ServiceMonitor`; Prometheus was assigning `job="flink-native-kubernetes"` which did not match the `job="flink"` selector hardcoded in upstream Flink Grafana dashboards
  - Added `relabelings` entry to the metrics endpoint to hardcode `job="flink"`, aligning with the [confluentinc/jmx-monitoring-stacks](https://github.com/confluentinc/jmx-monitoring-stacks) dashboard convention
  - Updated embedded Grafana dashboard JSON in `grafana-dashboard.yaml` to use `job="flink"` in all PromQL expressions

## [0.4.0] - 2026-02-23

### Added
- **Kubernetes metrics-server for resource metrics** ([#30](https://github.com/osowski/confluent-platform-gitops/issues/30))
  - Added metrics-server as infrastructure application (sync-wave 5)
  - Provides Metrics API for kubectl top, HPA, and VPA functionality
  - Deployed via official Kubernetes SIGs Helm chart (version 3.12.2)
  - Configured with 2 replicas and PodDisruptionBudget for high availability
  - Deployed to kube-system namespace
  - Cluster-specific overlay includes --kubelet-insecure-tls for local/development environments

### Changed
- **Upgraded HashiCorp Vault to v0.31.0**
  - Updated Vault Helm chart from version 0.28.1 to 0.31.0
  - Includes bug fixes and improvements from upstream HashiCorp releases

## [0.3.0] - 2026-02-20

### Added
- **AppProject resource audit procedure** ([#27](https://github.com/osowski/confluent-platform-gitops/issues/27))
  - New check item in `docs/code_review_checklist.md`: verify all resource kinds created by a new Application are permitted by the target AppProject's `clusterResourceWhitelist` / `namespaceResourceWhitelist`
  - New common pitfall entry (#3): "AppProject resource not whitelisted" with link to the audit procedure
  - New section in `docs/adding-applications.md` — AppProject Resource Audit — covering:
    - Enumerating resources from Kustomize overlays and Helm charts (local, remote Helm registry, GitHub-sourced charts)
    - Cluster-scoped vs namespace-scoped classification reference table
    - Cross-referencing against the project allowlist in `bootstrap/templates/argocd-projects.yaml`
    - Example audit table from the Vault infrastructure review
- **HashiCorp Vault for secrets management** ([#5](https://github.com/osowski/confluent-platform-gitops/issues/5))
  - Added Vault as infrastructure application (sync-wave 40) in dev mode for demo cluster
  - Enables transit secrets engine for Client-Side Field Level Encryption (CSFLE) operations
  - Deployed via Helm chart from HashiCorp repository (version 0.28.1)
  - Includes Traefik IngressRoute for Vault UI access (vault.flink-demo.confluentdemo.local, sync-wave 45)
  - Post-deployment Kubernetes Job (sync-wave 50) configures transit engine and creates CSFLE encryption key
  - Idempotent configuration using ArgoCD PostSync hook with automatic retry logic
  - Deployed to dedicated vault namespace with self-signed TLS certificate
- **trust-manager for CA certificate distribution** ([#16](https://github.com/osowski/confluent-platform-gitops/issues/16))
  - Added cert-manager's trust-manager as infrastructure application (sync-wave 30)
  - Enables automatic distribution of trust bundles (CA certificates) across cluster namespaces
  - Deployed to cert-manager namespace alongside cert-manager
  - Version v0.20.3 via OCI Helm chart from Jetstack (quay.io/jetstack/charts/trust-manager)
  - Deployed after cert-manager (wave 20) to ensure CRDs are available
- **CFK component sync-wave ordering for optimal startup time** ([#3](https://github.com/osowski/confluent-platform-gitops/issues/3))
  - Added ArgoCD sync-wave annotations to CFK resource manifests in `workloads/confluent-resources/base/`
  - Dependency chain: KRaftController (wave 0) → Kafka (wave 10) → SchemaRegistry/Connect (wave 20) → ControlCenter/KafkaTopic (wave 30)
  - Added custom Lua health checks for 5 CFK resource types (KRaftController, Kafka, SchemaRegistry, Connect, ControlCenter) to `argocd-cm` ConfigMap
  - Health checks evaluate `status.state == "RUNNING"` to gate sync-wave progression
  - Eliminates unnecessary retry loops by ensuring components start in correct dependency order
  - ADR-0002 documents the architectural decision

### Changed
- **Disabled automated sync and selfHeal for workload Applications** ([#25](https://github.com/osowski/confluent-platform-gitops/issues/25))
  - Removed automated sync entirely for resource applications: `confluent-resources`, `flink-resources`
    - Requires manual sync via ArgoCD UI or CLI for deployments
    - Provides full control over when resources are deployed
  - Disabled `syncPolicy.automated.selfHeal` for operators: `cfk-operator`, `cmf-operator`, `flink-kubernetes-operator`
    - Operators still auto-sync but won't revert manual changes
  - Disabled `syncPolicy.automated.selfHeal` for supporting applications: `controlcenter-ingress`, `observability-resources`
  - Infrastructure applications retain full automated sync with selfHeal for stability
  - Allows automatic deployment of platform components on cluster bootstrap while permitting manual control of workload resources during development
- **Inlined shared checklist from homelab-docs** ([#18](https://github.com/osowski/confluent-platform-gitops/issues/18))
  - Copied all shared checklist items from homelab-docs code review checklist into this repo's `docs/code_review_checklist.md`
  - Added sections: Secrets and Credentials, Input Validation, Authentication and Authorization, Network Security, Defensive Programming, Dependencies, Code Organization, Git and GitHub (Branch Naming, PR Description, Commits), Validation
  - Merged overlapping items in Idempotency, Documentation, Testing, and Common Pitfalls sections
  - Removed all external references to homelab-docs checklist — document is now fully self-contained

## [0.2.0] - 2026-02-14

### Added
- **Release tagging and version-pinned deployments** ([#7](https://github.com/osowski/confluent-platform-gitops/issues/7))
  - End-to-end release orchestrator (`scripts/release.sh`) automates the full release workflow in a single command
  - Release preparation script (`scripts/prepare-release.sh`) automates version pinning across all Application manifests
  - Script pins `targetRevision` only for sources matching this repository's URL (safe for multi-source Applications with external Helm charts)
  - Two-commit workflow: changelog and version pinning are separate commits; pinning is reverted before merge to keep `main` on `HEAD`
  - `--dry-run` flag on `release.sh` and `--verify` flag on `prepare-release.sh` for safe previewing
  - Confirmation prompt before pushing to remote; all prior steps are local and reversible
  - Error recovery instructions printed on failure
  - Documentation: `docs/release-process.md` with complete release and deployment workflows
  - ADR-0003: Documents the release versioning strategy decision
  - Updated `docs/bootstrap-procedure.md` and `docs/cluster-onboarding.md` with version-pinning guidance

- **Longhorn distributed block storage** (#8)
  - Infrastructure: `longhorn` application (sync-wave 15) deployed via Helm
  - Default StorageClass for persistent volume provisioning
  - Configuration optimized for homelab with 2 replicas per volume
  - Deployed to longhorn-system namespace on flink-demo cluster
  - Longhorn UI accessible at `longhorn.flink-demo.confluentdemo.local` via Traefik IngressRoute
  - TLS certificate via cert-manager with self-signed ClusterIssuer
  - IngressRoute and Certificate defined via Helm `extraObjects` feature
  - Prerequisites (open-iscsi) installed on cluster nodes via [homelab-ansible#43](https://github.com/osowski/homelab-ansible/issues/43)
  - No backup configuration (S3, NFS) - homelab environment has no backup requirements
- **Confluent Platform for Apache Flink** (#26)
  - **flink-kubernetes-operator** (sync-wave 116) - Helm-based Flink Kubernetes Operator deployment
    - Manages Flink deployments and jobs on Kubernetes
    - Resources: 2 CPU, 3 GB RAM
    - Deployed to confluent namespace
    - Watches confluent namespace for Flink resources
  - **cmf-operator** (sync-wave 118) - Confluent Manager for Apache Flink (CMF) deployment
    - Central management interface for Flink applications
    - Resources: 2 CPU, 1 GB RAM, 10 GB storage (PVC)
    - SQLite database for metadata persistence
    - Trial license auto-generated for homelab use
  - **flink-resources** (sync-wave 120) - Flink custom resources for integration
    - CMFRestClass for CFK-CMF communication
    - FlinkEnvironment with default settings and Kafka integration
    - Integrates with existing Kafka broker and Schema Registry
    - Conservative resource defaults for homelab (1 CPU, 1 GB per component)
  - Enhanced workloads project RBAC for Flink CRDs
    - Added flink.apache.org CRDs (FlinkDeployment, FlinkSessionJob)
    - Added flink.confluent.io CRDs (CMFRestClass, FlinkEnvironment, FlinkApplication)
  - Documentation: `docs/confluent-flink.md` with architecture and usage guide
- **ArgoCD configuration management** via GitOps (#22)
  - Infrastructure: `argocd-config` application patches ArgoCD ConfigMap
  - Custom health check for Ingress resources (fixes forever "Progressing" status)
  - Traefik on KIND doesn't populate `status.loadBalancer.ingress`, causing false "Progressing" reports
  - Works with manually installed ArgoCD (pre-self-management)
  - Extensible for future ArgoCD customizations (RBAC, SSO, notifications)
- Control Center external access via Traefik IngressRoute with TLS support (#30)
  - Workload: `controlcenter-ingress` with base and cluster-specific overlays
  - Accessible at `controlcenter.{cluster}.confluentdemo.local` for flink-demo and flink-demo clusters
  - Self-signed TLS certificates via cert-manager
  - Deployed in workloads project alongside confluent-resources

- **Confluent Platform with Confluent for Kubernetes (CFK) operator**
  - **cfk-operator** (sync-wave 105) - Helm-based CFK operator deployment
    - Namespace-scoped mode for security
    - Creates 22 Confluent Platform CRDs and webhooks
    - Deployed to confluent namespace with 1 replica
    - Resource limits: 500m CPU, 512Mi RAM
  - **confluent-resources** (sync-wave 110) - Kustomize-based Confluent Platform resources
    - KRaft controller (1 replica, 1 CPU, 2GB RAM, 10GB storage)
    - Kafka broker (1 replica, 2 CPU, 4GB RAM, 50GB storage)
    - Schema Registry (1 replica, 0.5 CPU, 1GB RAM)
    - KRaft mode (no ZooKeeper) for simplified architecture
    - Total resource requirements: ~4 CPU, 8GB RAM, 60GB storage
  - Enhanced workloads project RBAC to allow CRD and webhook creation
  - Follows cert-manager two-application pattern (operator + resources)
  - Base manifests with flink-demo cluster overlays
  - Documentation: `docs/confluent-platform.md` with usage guide
- **cert-manager** (sync-wave 20)
  - Helm-based deployment using OCI chart from Quay (v1.19.2)
  - Multi-source pattern with Git-based values files
  - Base configuration enables CRDs only for minimal footprint
  - Cluster overlay for flink-demo-specific settings
  - Essential for TLS certificate management across infrastructure
- **cert-manager-resources** (sync-wave 75)
  - Kustomize-based deployment of certificate management resources
  - Self-signed ClusterIssuer for internal certificate generation
  - Deployed after cert-manager to ensure CRDs are available
  - Provides foundation for internal PKI
- **argocd-ingress** (sync-wave 80)
  - Kustomize-based Traefik IngressRoute for ArgoCD UI access
  - Certificate resource for TLS (argocd.flink-demo.confluentdemo.local)
  - ServersTransport for internal HTTPS communication with ArgoCD
  - Base manifests use placeholder patterns (CLUSTER_NAME.DOMAIN)
  - Cluster overlays patch with specific hostnames
  - Enables secure external access to ArgoCD without port-forwarding
- **kube-prometheus-stack-crds** (sync-wave 2)
  - Standalone Helm deployment for Prometheus Operator CRDs
  - Deployed very early (wave 2) to ensure CRDs available before other components
  - Decoupled from main kube-prometheus-stack deployment (wave 20)
  - Helm values configured to enable only CRDs, disabling all other components
  - Addresses CRD timing issues with ServiceMonitor and PrometheusRule resources
- Comprehensive Helm deployment guide (`docs/adding-helm-workloads.md`)
  - Detailed walkthroughs for infrastructure and workload applications
  - Real-world examples with cert-manager and Grafana
  - Advanced patterns: multi-value files, sync waves, secrets management
  - Comprehensive troubleshooting section with 10+ common scenarios
  - Testing and validation procedures
  - Production-ready best practices
- **Traefik ingress controller** (sync-wave 10)
  - OCI Helm chart deployment with multi-source pattern
  - Base and cluster-specific values configuration
  - Deployed to monitoring namespace
- **kube-prometheus-stack monitoring** (sync-wave 20)
  - Complete monitoring stack with Prometheus, Grafana, Alertmanager
  - Base values with conservative resource limits
  - Portcullis cluster overlay with ingress configuration
  - ServiceMonitor and PrometheusRule CRDs enabled (via separate kps-crds app)
  - Persistent storage for Prometheus, Grafana, and Alertmanager
- **Sync wave annotations** for deployment ordering
  - Bootstrap: wave 0
  - Parent applications: waves 1, 100
  - Infrastructure: waves 10-50
  - Workloads: waves 105+
- **Kustomization files** in cluster directories
  - `clusters/<cluster>/infrastructure/kustomization.yaml` lists infrastructure apps
  - `clusters/<cluster>/workloads/kustomization.yaml` lists workload apps
  - Parent Applications monitor these files for discovery

### Changed
- **Refactored `prepare-release.sh` to use `yq` for YAML pinning** ([#7](https://github.com/osowski/confluent-platform-gitops/issues/7))
  - Replaced fragile `sed` patterns with structured `yq` commands for `targetRevision` pinning
  - `yq` approach is structurally aware, doesn't depend on line ordering or adjacency
  - Safely handles both single-source (`spec.source`) and multi-source (`spec.sources[]`) Applications
  - Only pins sources matching this repository's URL (external Helm chart versions unchanged)
  - Removed release branch validation from `prepare-release.sh` (handled by `release.sh` orchestrator)
  - Added `--verify` flag for dry-run validation of pinning targets

- **Repository migration from homelab-argocd**
  - Migrated from [homelab-argocd](https://github.com/osowski/homelab-argocd) to focus on Confluent Platform deployments
  - Removed portcullis and artoo clusters and their overlays
  - Consolidated to single flink-demo cluster as primary deployment target
  - Updated all documentation to reference confluent-platform-gitops repository
  - Removed Longhorn storage component (portcullis-specific)
  - Removed http-echo validation service
  - Repository now focused exclusively on Confluent Platform and Apache Flink workloads
- **Renamed confluent-operator to cfk-operator**
  - Renamed `workloads/confluent-operator` to `workloads/cfk-operator` for clarity
  - Updated Application name from `confluent-operator` to `cfk-operator`
  - Updated all documentation references
  - Internal Helm chart references (image names, labels, service accounts) remain unchanged

- **Documentation consolidation with homelab-docs** ([#27](https://github.com/osowski/confluent-platform-gitops/issues/27))
  - Rewrote `docs/code_review_checklist.md` to replace Ansible-specific content with ArgoCD/Kustomize/Helm-relevant checks
  - Added cross-references to [homelab-docs](https://github.com/osowski/homelab-docs) for shared practices, ADR guidelines, and system architecture
  - Updated `adrs/README.md` to reference canonical ADR template and cross-cutting ADRs in homelab-docs
  - Replaced `adrs/0000-template.md` with pointer to canonical template in homelab-docs
  - Added homelab-docs to Related Repositories in README.md
  - Fixed homelab-ansible URL in README.md Related Repositories
  - Updated CLAUDE.md to remove Ansible-specific language and align with ArgoCD codebase

- **ArgoCD self-management deferred to future state**
  - ArgoCD remains as manual installation for now (not self-managed via GitOps)
  - Self-management documentation consolidated for future reference
  - Decision allows focus on infrastructure components first
  - ArgoCD access now provided via argocd-ingress Application (Traefik IngressRoute)
  - See `docs/argocd-self-management.md` for future migration guidance
- **BREAKING: Bootstrap pattern restructured**
  - Moved from `bootstrap/values-<cluster>.yaml` to `clusters/<cluster>/bootstrap.yaml`
  - Bootstrap now uses inline `valuesObject` for cluster configuration
  - Bootstrap deployed as ArgoCD Application with sync-wave 0
  - Enables per-cluster GitOps management of bootstrap configuration
- **Multi-source Application pattern for Helm charts**
  - Infrastructure applications use `sources` (plural) instead of single `source`
  - First source: upstream Helm chart (OCI or HTTP repository)
  - Second source: values files from Git repository using `ref: values`
  - Values referenced with `$values/infrastructure/<component>/...` pattern
  - Replaced raw GitHub URL pattern with multi-source approach
- **Parent Application naming**
  - Changed from `infrastructure-apps` and `workloads-apps` to `infrastructure` and `workloads`
  - Simplified naming convention for clarity
- **Infrastructure component deployment**
  - Moved from future/placeholder to implemented for traefik and kube-prometheus-stack
  - Added `ServerSideApply=true` sync option for CRDs
  - Added retry policies with exponential backoff
- Updated documentation:
  - `docs/architecture.md` - Bootstrap pattern, multi-source applications, sync waves, current state
  - `docs/adding-applications.md` - Multi-source Helm pattern, sync waves, kustomization updates
  - `docs/bootstrap-procedure.md` - New bootstrap Application deployment procedure
  - `docs/cluster-onboarding.md` - Updated for new bootstrap pattern and kustomization files
  - `README.md` - Reference to new Helm deployment guide

## [0.1.0] - 2025-01-XX

### Added
- Initial GitOps repository structure
- Bootstrap Helm chart implementing App of Apps pattern
- ArgoCD Project definitions (infrastructure, workloads)
- Parent Applications for automatic child Application discovery
- http-echo validation service deployment
- Comprehensive documentation:
  - Architecture overview
  - Application deployment guide
  - Bootstrap procedure
  - Cluster onboarding guide
- Architecture Decision Records (ADRs):
  - ADR-0001: App of Apps pattern selection
- Support for flink-demo cluster
- Kustomize base + overlay pattern for applications
- GitOps automation with automated sync, prune, and self-heal

### Security
- ArgoCD RBAC Projects for permission boundaries
- Infrastructure project: Cluster-scoped resource access
- Workloads project: Namespace-scoped resources only
- Secrets excluded from repository (external management)

[Unreleased]: https://github.com/osowski/confluent-platform-gitops/compare/v0.10.0...HEAD
[0.10.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.8.2...v0.9.0
[0.8.2]: https://github.com/osowski/confluent-platform-gitops/compare/v0.8.1...v0.8.2
[0.8.1]: https://github.com/osowski/confluent-platform-gitops/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.6.1...v0.7.0
[0.6.1]: https://github.com/osowski/confluent-platform-gitops/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.5.2...v0.6.0
[0.5.2]: https://github.com/osowski/confluent-platform-gitops/compare/v0.5.1...v0.5.2
[0.5.1]: https://github.com/osowski/confluent-platform-gitops/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/osowski/confluent-platform-gitops/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/osowski/confluent-platform-gitops/releases/tag/v0.1.0
