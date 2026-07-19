variable "name" {
  description = "Name prefix for network resources"
  type        = string
}

variable "cidr_block" {
  description = "VPC CIDR block (must be /16 or smaller per networking policy)"
  type        = string
  default     = "10.20.0.0/16"
}

variable "tags" {
  description = "Common tags applied to all network resources"
  type        = map(string)
  default     = {}
}
