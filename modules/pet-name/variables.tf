variable "prefix" {
  description = "Prefix for the generated name."
  type        = string
  default     = "pet"
}

variable "length" {
  description = "Number of words in the generated name (excluding the prefix)."
  type        = number
  default     = 2
}
