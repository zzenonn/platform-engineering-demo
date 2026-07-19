variable "repository_name" {
  description = "Name of the ECR repository for the Backstage image"
  type        = string
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
