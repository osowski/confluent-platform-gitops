# 27. eks-demo SQL Assistant on In-Cluster Ollama (Interim)

Date: 2026-12-07

## Status

Accepted, **interim**. This decision covers eks-demo until [#589](https://github.com/osowski/confluent-platform-gitops/issues/589) settles the keyless Vertex AI path: Gemini on Vertex AI through a loopback sidecar, using Workload Identity Federation. When that spike lands, this ADR is superseded, and eks-demo either moves to that path or keeps Ollama with the follow-ups below.

## Context

[ADR-0024](0024-cmf-sql-assistant-placeholder-key-secret.md) gives every cluster a SQL Assistant backed by Gemini, through the `google-genai` provider and a hand-set Google API key. eks-demo needs the SQL Assistant for demos without that key. The keyless Gemini path is still being researched in #589.

eks-demo already runs Ollama on its GPU node, a `g4dn.xlarge` with one 16 GB NVIDIA T4, for the Device Trust Mesh agents. CMF supports Ollama as a provider, and only the entry that `cmf.sql.assistant.model` names is used ([CMF SQL Assistant docs](https://docs.confluent.io/cp-flink/current/jobs/sql-statements/sql-assistant.html), "Model providers").

Three facts shape the choice of model and settings:

- **CMF can't turn off thinking.**
  - CMF passes only `options.temperature` and ignores other keys under `options` (CMF docs, "Configuration reference").
  - Spring AI's Ollama client leaves `think` out of the request when it isn't set ([`OllamaApi.java`](https://github.com/spring-projects/spring-ai/blob/v2.0.1/models/spring-ai-ollama/src/main/java/org/springframework/ai/ollama/api/OllamaApi.java), `ChatRequest`, `@JsonInclude(NON_NULL)`).
  - Ollama 0.20.6 then turns thinking on for any model that supports it ([`server/routes.go:2276-2281`](https://github.com/ollama/ollama/blob/v0.20.6/server/routes.go#L2276-L2281)).
  - The agents' `qwen3:4b` lists the `thinking` capability, so every SQL Assistant call would think first. One question can take several model calls.
- **CMF can't set the context length.**
  - Without `num_ctx`, Ollama uses `OLLAMA_CONTEXT_LENGTH` or, if that's unset, a VRAM-based default, which is 4096 on a 16 GB GPU ([`server/routes.go:1851-1858`](https://github.com/ollama/ollama/blob/v0.20.6/server/routes.go#L1851-L1858)).
  - CMF's system prompt alone is several thousand tokens, before the catalog, any loaded docs and the conversation.
- **The agents and the SQL Assistant can't share one model.**
  - Ollama keys a loaded model by its weights file, and reloads it when `num_ctx` differs from the loaded copy ([`server/sched.go:87-104`](https://github.com/ollama/ollama/blob/v0.20.6/server/sched.go#L87-L104), [`:701-703`](https://github.com/ollama/ollama/blob/v0.20.6/server/sched.go#L701-L703)).
  - The agents send `num_ctx: 4096`, so the SQL Assistant sharing `qwen3:4b` at a larger context would reload it on every switch.

Measured on eks-demo on 2026-12-07, with Ollama 0.20.6 and `OLLAMA_NUM_PARALLEL=4`:

| Model | Context | Loaded size | Load time | Prompt | Output |
|---|---|---|---|---|---|
| `qwen3:4b` (agents) | 4096 | 5.4 GB | n/a | n/a | n/a |
| `qwen2.5-coder:7b` | 16384 | 12 GB, 100% GPU | 27 s | 1207 tokens/s (4587-token prompt) | 43 tokens/s |

With both models requested, Ollama evicted one to load the other, ignoring `OLLAMA_KEEP_ALIVE` ([`server/sched.go:234-258`](https://github.com/ollama/ollama/blob/v0.20.6/server/sched.go#L234-L258)).

## Decision

- **eks-demo's SQL Assistant uses model entry `ollama-sql`:**
  - provider `ollama`, model `qwen2.5-coder:7b`, endpoint `http://ollama.ollama.svc.cluster.local:11434`;
  - `maxInputTokens: 12000`, `timeout: 3m`, `options.temperature: "0"`.

  It's set in `workloads/cmf-operator/overlays/eks-demo/values.yaml`. The other clusters keep `gemini-flash`.
- **`qwen2.5-coder:7b` has no thinking capability**, so CMF's missing `think` setting doesn't matter.
- **The eks-demo Ollama Deployment sets `OLLAMA_CONTEXT_LENGTH=16384`**, so requests without `num_ctx` get a 16k context. The agents still send `num_ctx: 4096` and are unaffected, because a value in the request overrides the server default.
- **The `ollama-model-pull` Job pulls `qwen2.5-coder:7b`** alongside `qwen3:4b`.
- **The base `gemini-flash` entry and the `sql-assistant-key` component stay on eks-demo**, unused. CMF builds only the named entry, so the placeholder key Secret is never read. Pointing `cmf.sql.assistant.model` back at `gemini-flash` restores Gemini.
- **The Device Trust Mesh agents and the SQL Assistant don't run at the same time on eks-demo.** To use the SQL Assistant, stop the agents' RayService. The runbook is in the [CMF README](../workloads/cmf-operator/README.md#eks-demo-sql-assistant-on-ollama-interim).

## Consequences

**Positive:**

- The SQL Assistant on eks-demo needs no Google API key and makes no call outside the cluster.
- At the measured rates, one model call with a CMF-sized prompt takes about 8 to 11 seconds once the model is loaded.
- CMF starts whether or not Ollama is up. Spring AI's default model-pull strategy is `NEVER` ([`ModelManagementOptions.java:42-43`](https://github.com/spring-projects/spring-ai/blob/v2.0.1/models/spring-ai-ollama/src/main/java/org/springframework/ai/ollama/management/ModelManagementOptions.java#L42-L43)), so CMF doesn't contact Ollama until the first question.

**Negative / constraints:**

- **The GPU can't hold both models.** If an agent and the SQL Assistant both call Ollama, each swap unloads one model and takes about 27 seconds to load the other. The agents' LLM timeout is 30 seconds, so agent decisions can fail during a swap.
- **The first question after an Ollama restart, or after a swap, waits for the load.**
- **SQL quality is lower than Gemini's.** A 7B model can return SQL that doesn't parse or doesn't answer the question. CMF asks the model to correct SQL that doesn't parse, which adds more calls.
- **Changing `OLLAMA_CONTEXT_LENGTH` or the model list restarts Ollama** (Recreate strategy), and `ollama` is manual-sync, so those changes need a manual sync.
- **This is a stopgap.** Running the agents and the SQL Assistant together needs one of the follow-ups below, or the Vertex AI path in #589.

## Follow-ups (if Ollama stays after #589)

- Fit both models on the T4, through one of:
  - a smaller SQL model, such as `qwen2.5-coder:3b`;
  - a smaller context for the SQL model;
  - `OLLAMA_KV_CACHE_TYPE=q8_0` with `OLLAMA_FLASH_ATTENTION=1`. Unverified on the T4, and it changes the agents' runner too;
  - a lower `OLLAMA_NUM_PARALLEL`. It's global, so it also limits agent concurrency.
- A larger GPU instance for the eks-demo GPU node group.

## Alternatives considered

- **`qwen3:4b`, the agents' model.** Rejected: it thinks on every call, and at a larger context it would reload against the agents on every switch.
- **A Modelfile tag built `FROM qwen3:4b` with a larger `num_ctx`.** Rejected: it shares the weights file, so the scheduler treats it as the same model and reloads on every switch. It still thinks.
- **Upgrading Ollama to 0.40.21.** Not needed for this, and it changes the runtime under the agents. The thinking default, the VRAM-based context default and the reload rule are the same there ([`server/model_thinking.go:79-82`](https://github.com/ollama/ollama/blob/v0.40.21/server/model_thinking.go#L79-L82), [`server/routes.go:2614-2622`](https://github.com/ollama/ollama/blob/v0.40.21/server/routes.go#L2614-L2622), [`server/sched.go:1472`](https://github.com/ollama/ollama/blob/v0.40.21/server/sched.go#L1472)).
- **Gemini with the existing API key (ADR-0024).** It still works, but it needs a hand-set Google API key.
- **Gemini on Vertex AI without a key.** CMF 2.5's `google-genai` provider needs an API key, so this needs a proxy sidecar. It's the research in #589.
