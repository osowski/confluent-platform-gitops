# CMF SQL Assistant on Amazon Bedrock for eks-demo.
#
# The Bifrost sidecar in the CMF pod (workloads/cmf-operator/overlays/eks-demo)
# assumes this role with a ServiceAccount token projected into that container
# only. The CMF ServiceAccount is deliberately NOT annotated with the role ARN:
# the EKS pod identity webhook would then inject the credentials into every
# container in the pod. The CMF chart creates the ServiceAccount and names it
# after the chart (confluent-manager-for-apache-flink); serviceAccount.name in
# workloads/cmf-operator/base/values.yaml applies only with
# serviceAccount.create: false. A rename there or a nameOverride must be
# matched here, or the sidecar's AssumeRoleWithWebIdentity is refused.
#
# Each model is reached only through its US cross-region inference profile.
# Bedrock authorizes the profile in this region and the foundation model in
# whichever destination region serves the request; each foundation-model grant
# is limited by condition to calls routed through that model's own profile.

locals {
  cmf_bedrock_model_ids = {
    Haiku  = "anthropic.claude-haiku-5-5"
    Sonnet = "anthropic.claude-sonnet-5-5"
  }
  cmf_bedrock_inference_profile_arns = {
    for name, model_id in local.cmf_bedrock_model_ids : name => join(":", [
      "arn:aws:bedrock",
      var.aws_region,
      data.aws_caller_identity.current.account_id,
      "inference-profile/us.${model_id}",
    ])
  }
}

resource "aws_iam_role" "cmf_bedrock" {
  name        = "cmf-bedrock-${var.cluster_name}"
  description = "IRSA role for the CMF SQL Assistant Bedrock sidecar (operator/confluent-manager-for-apache-flink)"

  assume_role_policy = templatefile("${path.module}/../../modules/eks-cluster/trust-policy.tpl", {
    oidc_provider_arn = module.eks_cluster.oidc_provider_arn
    oidc_provider     = replace(module.eks_cluster.cluster_oidc_issuer_url, "https://", "")
    namespace         = "operator"
    sa_name           = "confluent-manager-for-apache-flink"
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy" "cmf_bedrock" {
  name = "bedrock-invoke-claude"
  role = aws_iam_role.cmf_bedrock.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "InferenceProfiles"
          Effect   = "Allow"
          Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
          Resource = values(local.cmf_bedrock_inference_profile_arns)
        },
      ],
      [
        for name, model_id in local.cmf_bedrock_model_ids : {
          Sid      = "FoundationModelThroughProfile${name}"
          Effect   = "Allow"
          Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
          Resource = ["arn:aws:bedrock:*::foundation-model/${model_id}"]
          Condition = {
            StringEquals = {
              "bedrock:InferenceProfileArn" = local.cmf_bedrock_inference_profile_arns[name]
            }
          }
        }
      ],
    )
  })
}
