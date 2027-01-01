variable "consumer_cidr_block" {
  description = "IPv4 range of the consumer's VPC."
  type        = string
  default     = "10.1.0.0/16"
}

# The standard CI-context forward: the terraform-aws action exports TF_VAR_deployed_branch /
# TF_VAR_deployed_repo, which populate these root variables, and main.tf forwards them to the tags
# module so the DeployedBranch / DeployedRepo tags are set in CI. Empty (and omitted) when run locally.
variable "deployed_branch" {
  description = "Git branch the deployment came from. Auto-filled in CI from TF_VAR_deployed_branch."
  type        = string
  default     = ""
}

variable "deployed_repo" {
  description = "Repository URL the deployment came from. Auto-filled in CI from TF_VAR_deployed_repo."
  type        = string
  default     = ""
}

variable "loc" {
  description = "Outfix: short AWS region code used in resource names (for example euw2)."
  type        = string
  default     = "euw2"
}

variable "provider_cidr_block" {
  description = "IPv4 range of the VPC that the service is in."
  type        = string
  default     = "10.0.0.0/16"
}

variable "regions" {
  description = "Map of short region codes to AWS region names."
  type        = map(string)
  default = {
    euw1 = "eu-west-1"
    euw2 = "eu-west-2"
    eun1 = "eu-north-1"
    use1 = "us-east-1"
  }
}

variable "short" {
  description = "Infix: short product code used in resource names."
  type        = string
  default     = "ldo"
}
