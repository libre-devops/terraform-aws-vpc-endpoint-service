variable "cidr_block" {
  description = "IPv4 range of the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "loc" {
  description = "Outfix: short AWS region code used in resource names (for example euw2)."
  type        = string
  default     = "euw2"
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
