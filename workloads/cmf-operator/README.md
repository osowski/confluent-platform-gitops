# CMF (Confluent Manager for Apache Flink)

Each cluster's `cmf-operator` Application (sync wave 118) installs the CMF Helm chart with [`base/values.yaml`](base/values.yaml) plus its `overlays/<cluster>/values.yaml`. Each cluster's `cmf-operator-secrets` Application (wave 117) syncs the Kustomize side of `overlays/<cluster>/`: the Secrets and PostgreSQL that CMF needs on the RBAC clusters, and on every cluster the [`sql-assistant-key`](components/sql-assistant-key/) component.

## SQL Assistant API key

CMF's SQL Assistant is on for every cluster. It uses Gemini, through model entry `gemini-flash` in [`base/values.yaml`](base/values.yaml), except on eks-demo, which uses [Claude Haiku on Amazon Bedrock](#sql-assistant-on-amazon-bedrock-eks-demo) and needs no key. CMF reads the API key once, at startup, from:

| Secret | Key | Namespace | Placeholder value |
|---|---|---|---|
| `cmf-sql-assistant-llm` | `api-key` | `operator` | `not-configured` |

The key is set by hand, so it stays out of Git, Secrets Manager and Terraform state ([ADR-0024](../../adrs/0024-cmf-sql-assistant-placeholder-key-secret.md)). CMF does not start while the Secret or its key is missing. So the `cmf-sql-assistant-key` Job in `cmf-operator-secrets` creates the Secret with the placeholder whenever it is absent, and never touches an existing one. Wave 117 doesn't make CMF wait for that Job: Argo CD applies the wave-118 `cmf-operator` without waiting for `cmf-operator-secrets` to finish. So wherever the Secret is absent (a cluster's first rollout, a fresh bootstrap, a recreated `operator` Namespace), CMF crash-loops for a minute or two until the Job creates it, then starts on its own.

Without a real key, the SQL Assistant tab answers with an invalid-key error, and SQL mode still runs statements. Turning the assistant on or off needs no Git change: replace the value, then restart CMF.

These commands are zsh. With the placeholder, the state check reports 14 bytes; with a real Gemini key, 39.

```zsh
# Pick the cluster's kube context: kind clusters are kind-<cluster>
CTX=kind-flink-demo
# eks-demo instead: start the SOCKS5 tunnel (clusters/eks-demo/README.md), then
#   export HTTPS_PROXY=socks5://localhost:1080; CTX=$(kubectl config get-contexts -o name | grep eks-demo)

# 1. Read the key without echo or history
read -rs 'GEMINI_API_KEY?Gemini API key: '; print

# 2. Check the key and list Flash models (header from stdin, so the key is not in curl's argv)
printf 'x-goog-api-key: %s\n' "$GEMINI_API_KEY" \
  | env -u HTTPS_PROXY -u https_proxy curl -sS -H @- \
      'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000' \
  | jq -r 'if .error then "\(.error.status) \([.error.details[]?.reason // empty] | join(",")): \(.error.message)\n" | halt_error(1)
           else .models[] | select((.name | test("flash"; "i")) and (.supportedGenerationMethods | index("generateContent")))
             | [(.name | ltrimstr("models/")), .displayName, (.inputTokenLimit | tostring)] | @tsv end'

# 3. Turn on, or rotate: replace the Secret in place; never `kubectl apply`
printf '%s' "$GEMINI_API_KEY" \
  | kubectl create secret generic cmf-sql-assistant-llm --namespace operator \
      --from-file=api-key=/dev/stdin --dry-run=client -o yaml \
  | kubectl --context "$CTX" replace -f -
unset GEMINI_API_KEY

# 4. State check without printing the value: 39 bytes = real key, 14 = placeholder
kubectl --context "$CTX" get secret cmf-sql-assistant-llm -n operator -o json \
  | jq '{keys: (.data | keys), bytes: (.data["api-key"] | @base64d | length), created: .metadata.creationTimestamp}'

# 5. After any switch: restart CMF (Recreate strategy: a brief CMF outage) and confirm it loaded the model
kubectl --context "$CTX" rollout restart deployment/confluent-manager-for-apache-flink -n operator
kubectl --context "$CTX" rollout status deployment/confluent-manager-for-apache-flink -n operator --timeout=5m
kubectl --context "$CTX" logs deployment/confluent-manager-for-apache-flink -n operator -c cmf | grep -F 'SQL Assistant'
```

- **Step 2** must list models. `INVALID_ARGUMENT API_KEY_INVALID` means the key is wrong: don't store it, and `unset GEMINI_API_KEY`. If the model in `base/values.yaml` isn't listed, the key's project can't use it.
- **Step 5** logs `SQL Assistant using model 'gemini-3.8-flash' (provider GOOGLE_GENAI, registry entry 'gemini-flash').` with a real key and with the placeholder alike: CMF doesn't check the key until the first request. A key replaced without a restart isn't used until CMF restarts.
- **To turn the assistant off,** put the placeholder back, then run steps 4 and 5:

  ```zsh
  kubectl create secret generic cmf-sql-assistant-llm --namespace operator \
      --from-literal=api-key=not-configured --dry-run=client -o yaml \
    | kubectl --context "$CTX" replace -f -
  ```

- **Never delete the Secret to turn the assistant off.** CMF does not start without it until the next `cmf-operator-secrets` sync re-creates the placeholder.
- **Never create it with `kubectl apply`.** That stores the value in the `last-applied-configuration` annotation.
- **What deletes the Secret:** deleting the `operator` Namespace, the `namespaces` Application or the `bootstrap` Application with cascade, or deleting the cluster. Argo CD never prunes it, because it carries no Argo tracking label or annotation. The next sync of `cmf-operator-secrets` re-creates the placeholder: a fresh bootstrap syncs it, but after a recreated Namespace, sync it by hand (it doesn't self-heal). Then run steps 1-5 to turn the assistant on again.
- **Each cluster has its own Secret.** Set the key on every cluster that should have the assistant on.

### Troubleshooting

- **CMF crash-loops with `Secret 'cmf-sql-assistant-llm' ... not found`:** within a few minutes of a rollout, the Job hasn't created the placeholder yet, and CMF starts once it has. If it keeps crash-looping, the Secret was deleted: sync `cmf-operator-secrets` to re-create the placeholder.
- **The SQL Assistant answers with an invalid API key error:** the placeholder is in place, or the key is wrong. Turn the assistant on with steps 1-5.

## SQL Assistant on Amazon Bedrock (eks-demo)

On eks-demo the SQL Assistant uses Claude Haiku 5.5 on Amazon Bedrock, through the US cross-region inference profile `us.anthropic.claude-haiku-5-5`. It's on as soon as `cmf-operator` syncs, with no key to set ([ADR-0029](../../adrs/0029-eks-demo-sql-assistant-bedrock-bifrost-sidecar.md)). CMF has no Bedrock provider, so the eks-demo overlay adds a [Bifrost](https://github.com/maximhq/bifrost) sidecar to the CMF pod. CMF's model entry `haiku-bedrock` (`openai-compatible`) calls it on `http://127.0.0.1:18080/v1`, and Bifrost calls Bedrock with an IAM role's credentials.

| Piece | Where |
|---|---|
| IAM role `cmf-bedrock-eks-demo`, which can only invoke Haiku 5.5 through the profile | [`terraform/clusters/eks-demo/cmf-sql-assistant.tf`](../../terraform/clusters/eks-demo/cmf-sql-assistant.tf), output `cmf_bedrock_role_arn` |
| Sidecar, its role ARN, the token volume and CMF's model entry | [`overlays/eks-demo/values.yaml`](overlays/eks-demo/values.yaml) |
| Bifrost config and its empty pricing datasheets | ConfigMap `cmf-bifrost-config`, [`overlays/eks-demo/bifrost-config.yaml`](overlays/eks-demo/bifrost-config.yaml) |

Only the sidecar gets AWS credentials. CMF's ServiceAccount isn't annotated with the role. Instead, a ServiceAccount token for `sts.amazonaws.com` is mounted in the sidecar alone, and its `AWS_*` variables are set there alone. The sidecar listens on loopback only. The `cmf-sql-assistant-llm` placeholder Secret is still created, but CMF on eks-demo never reads it.

These commands are zsh. Start the SOCKS5 tunnel first ([eks-demo README](../../clusters/eks-demo/README.md#environment-access)).

```zsh
export HTTPS_PROXY=socks5://localhost:1080; CTX=$(kubectl config get-contexts -o name | grep eks-demo)
POD=$(kubectl --context "$CTX" -n operator get pod -l app.kubernetes.io/name=confluent-manager-for-apache-flink -o jsonpath='{.items[0].metadata.name}')

# 1. Every container ready: bifrost, cmf and compiler-2-3-cmf2-5
kubectl --context "$CTX" -n operator get pod "$POD" -o jsonpath='{range .status.containerStatuses[*]}{.name}={.ready} {end}{"\n"}'

# 2. CMF loaded the Bedrock entry
kubectl --context "$CTX" -n operator logs "$POD" -c cmf | grep -F 'SQL Assistant using model'

# 3. One question straight to the sidecar; prints the SQL
kubectl --context "$CTX" -n operator exec "$POD" -c bifrost -- wget -q -O - --header 'Content-Type: application/json' \
  --post-data '{"model":"bedrock/claude-haiku-5-5","max_tokens":300,"messages":[{"role":"user","content":"Write a Flink SQL SELECT that counts the rows in table orders. Reply with the SQL only."}]}' \
  http://127.0.0.1:18080/v1/chat/completions | jq -r '.choices[0].message.content'

# 4. Requests in the last 10 minutes: one line each, no prompt or answer text
kubectl --context "$CTX" -n operator logs "$POD" -c bifrost --since=10m \
  | jq -R -c 'fromjson? | select(.message == "request completed") | {time, status: .["http.status_code"], ms: .["http.request_duration_ms"]}'
```

- **Step 2** logs `SQL Assistant using model 'bedrock/claude-haiku-5-5' (provider OPENAI_COMPATIBLE, registry entry 'haiku-bedrock').`
- **Step 3** returns an answer in about a second, and the SQL Assistant tab in about 1.5-3.5 s.
- **Never set the sidecar's `LOG_LEVEL` to `debug`:** it can log Bedrock request and response bodies, which include table names and query results.

### Updating the Bifrost image

The image is pinned by the digest of its multi-arch index, and Bifrost publishes no image signature. Each bump restarts CMF (`Recreate` strategy):

1. Read the release's changelog and the repository's [security advisories](https://github.com/maximhq/bifrost/security/advisories).
2. Get the index digest: `docker buildx imagetools inspect maximhq/bifrost:<tag>` (the first `Digest:` line).
3. Scan that digest for CVEs.
4. Live-test it from a branch ([bootstrap procedure](../../docs/bootstrap-procedure.md#live-testing-an-unmerged-branch-on-a-cluster)) with steps 1-4 above, and check that the startup log still says `loading configuration from: /app/data/config.json`.

### Troubleshooting

- **These startup warnings are expected:** `not authorized to perform: bedrock:ListFoundationModels` (the role can only invoke the model), `failed to initialize governance plugin` and `auth middleware requires config store` (there's no config store).
- **The sidecar exits at startup over the pricing datasheet or model parameters:** `/etc/bifrost` isn't mounted, or `config.json` lost its `file://` datasheet URLs. Without them, Bifrost downloads the datasheets at every start and exits if it can't.
- **A question fails and the sidecar logs `AssumeRoleWithWebIdentity` `AccessDenied`:** the role trusts only `system:serviceaccount:operator:confluent-manager-for-apache-flink`. A chart `nameOverride` or a different `serviceAccount` setting needs the same name in `cmf-sql-assistant.tf`. After a rebuild in another AWS account, update `AWS_ROLE_ARN` in the overlay from `terraform -chdir=terraform/clusters/eks-demo output -raw cmf_bedrock_role_arn`.
- **The sidecar returns 401:** `enforce_auth_on_inference` isn't `false` in `config.json`. Bifrost then wants a virtual key, which CMF doesn't send.
- **Bedrock returns an access error for the model:** Anthropic model access isn't enabled in the AWS account. Enable it in the Bedrock console.
