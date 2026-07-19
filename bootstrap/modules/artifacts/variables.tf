variable "bucket_name" {
  description = "Name of the CI/CD artifact bucket"
  type        = string
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
