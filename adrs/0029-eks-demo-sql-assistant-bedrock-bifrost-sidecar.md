# 29. eks-demo SQL Assistant on Bedrock Through a Bifrost Sidecar

Date: 2026-12-09

## Status

Accepted.

## Context

The base CMF values give every cluster's SQL Assistant the `gemini-flash` model entry, which needs a hand-set Gemini API key ([ADR-0024](0024-cmf-sql-assistant-placeholder-key-secret.md)). eks-demo has no such key, so its assistant answered every question with an invalid-key error. Gemini through Vertex AI is blocked for now by a network-access policy on the GCP project ([#596](https://github.com/osowski/confluent-platform-gitops/issues/596)).

Amazon Bedrock runs in eks-demo's own AWS account, so the cluster can reach it with an IAM role for a ServiceAccount (IRSA), with no API key to store. CMF 2.5 can't call Bedrock by itself. Its SQL Assistant providers are `google-genai`, `ollama`, `openai` and `openai-compatible`. The `openai-compatible` provider takes any endpoint and sends no `Authorization` header when it has no `apiKey`.

Standard IRSA annotates the ServiceAccount, and the EKS pod identity webhook then injects the role's credentials into every container in the pod. In the CMF pod that means the `cmf` container and the shared SQL compiler too.

## Decision

- **Model:** Claude Sonnet 5.5 through the US cross-region inference profile `us.anthropic.claude-sonnet-5-5`, selected by `sql.assistant.model: sonnet-bedrock` ([#603](https://github.com/osowski/confluent-platform-gitops/issues/603)). In a hands-on test on eks-demo, Sonnet answered direct reasoning requests over the Flink data much better than Haiku, and the experience is much closer to the `gemini-3.8-flash` the other clusters use. Claude Haiku 5.5 (`us.anthropic.claude-haiku-5-5`) stays defined in Bifrost, the IAM role and CMF as `haiku-bedrock`; switching is the one `sql.assistant.model` value. CMF 2.5.0's SQL Assistant system prompt, sent through Bifrost, returned the JSON shape CMF expects in 30 of 30 Haiku probe replies; Sonnet has not been probed the same way.
- **Proxy:** the open-source [Bifrost](https://github.com/maximhq/bifrost) gateway, pinned by digest, runs as an `extraContainers` sidecar in the CMF pod. It turns CMF's OpenAI-compatible calls into Bedrock Converse calls signed with the AWS SDK's web-identity credentials. It binds to `127.0.0.1:18080` only, because eks-demo enforces no NetworkPolicy.
- **Credentials reach the sidecar only:**
  - The CMF ServiceAccount isn't annotated.
  - A projected ServiceAccount token (audience `sts.amazonaws.com`, one hour) is mounted only in the sidecar. `AWS_ROLE_ARN` and `AWS_WEB_IDENTITY_TOKEN_FILE` are set only in its `env`.
  - The sidecar volumes go in the overlay's `mountedVolumes.volumes` list. Their mounts go only in the sidecar's own `volumeMounts`, because the `cmf` container and the shared compiler inherit `mountedVolumes.volumeMounts` and `extraEnv`.
- **IAM** (`terraform/clusters/eks-demo/cmf-sql-assistant.tf`):
  - The role `cmf-bedrock-<cluster>` trusts only `system:serviceaccount:operator:confluent-manager-for-apache-flink`. The chart names the ServiceAccount after itself while `serviceAccount.create` is true.
  - Its inline policy allows only `bedrock:InvokeModel` and `bedrock:InvokeModelWithResponseStream`, on the inference profile and on the foundation model in any region when it's called through that profile.
- **Bifrost runs from one file, with no database.**
  - The config store and logs store are off, so persistent configuration changes through its API are refused.
  - Inference auth is off; the loopback bind is the access control.
  - The pricing and model-parameters datasheets are empty local files, and the live model and MCP library syncs are off, so Bifrost makes no outbound call except to AWS.
  - Logging is `info`, which writes one line per request with no bodies.
- **Hardening:**
  - The sidecar runs non-root with a read-only root filesystem, no privilege escalation, all capabilities dropped, `RuntimeDefault` seccomp and CPU and memory limits.
  - `AWS_EC2_METADATA_DISABLED=true`, so a broken token fails instead of falling back to the node role.
  - The pod's Kubernetes API token is masked with an empty volume.

The base `gemini-flash` entry and the `sql-assistant-key` component stay on eks-demo. CMF loads only the selected entry's key at startup, so the placeholder Secret is created but never read there.

## Consequences

**Positive:**

- eks-demo's SQL Assistant works without an API key in the cluster, Git or Secrets Manager. The only credential is a role session refreshed from a one-hour token.
- Only the sidecar holds AWS credentials. The IAM grant can do nothing but invoke the two models.
- Bifrost can add Vertex AI as a second provider later without a new sidecar ([#596](https://github.com/osowski/confluent-platform-gitops/issues/596)).
- Measured on eks-demo with Haiku:
  - questions answered in about 0.7-3.4 s;
  - the sidecar used 5m CPU and 33 Mi of memory at rest, and 8m and 49 Mi during a burst of questions;
  - it still worked 17 hours after the pod started.

**Negative / constraints:**

- **Sonnet 5.5 is billed at $2.20 input and $11.00 output per 1M tokens, and `maxInputTokens` is its 1M-token window.** A long conversation sends a large prompt on every question. Lower `maxInputTokens` on `sonnet-bedrock` to cap it.
- **The trust policy is tied to the chart's ServiceAccount name.** A `nameOverride`, or `serviceAccount.create: false` with another name, must be matched in `cmf-sql-assistant.tf`, or the sidecar's `AssumeRoleWithWebIdentity` is refused.
- **Anyone who can create a token for that ServiceAccount** with audience `sts.amazonaws.com` can invoke the model. Keep `serviceaccounts/token` create rights in `operator` limited.
- **Every container in the CMF pod can reach the sidecar on loopback,** including the shared compiler. Bifrost's management API has no auth without a config store, so those containers can make in-memory changes that last until the next restart.
- **The `us.` profile can serve a request from any US region** that it routes to.
- **The role's ARN is a literal in the overlay** (`AWS_ROLE_ARN`). A rebuild in another account needs it updated from `terraform output cmf_bedrock_role_arn`.
- **Each image bump restarts CMF** (`Recreate` strategy) and needs a review: the image is unsigned, and its provenance is attached only to the per-architecture tags.
- **eks-demo's SQL Assistant model differs from the other clusters'.** A change to the base model entry doesn't reach it.

## Alternatives considered

- **Annotating the CMF ServiceAccount (standard IRSA).** The credentials would reach every container in the pod.
- **Gemini on Vertex AI.** Blocked by the GCP project's network-access policy; tracked as #596 on the same sidecar.
- **Our own proxy sidecar.** Code, an image and dependency updates we'd own.
- **LiteLLM.** A compromised PyPI release in 2026, many security advisories, and a footprint of about 1 vCPU and 4 Gi per worker.
- **An in-cluster model on Ollama** ([#588](https://github.com/osowski/confluent-platform-gitops/issues/588)). The model tried didn't keep to CMF's reply format.
