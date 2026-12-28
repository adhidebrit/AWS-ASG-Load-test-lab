variable "name_prefix" {
  description = "Prefix for all resource names (keep it short: ALB names max out at 32 characters)"
  type        = string
  default     = "asg-lab-tf"

  validation {
    condition     = length(var.name_prefix) <= 28
    error_message = "name_prefix must be 28 characters or fewer."
  }
}

variable "allowed_cidrs" {
  description = "IPs allowed to reach the ALB, each as x.x.x.x/32"
  type        = list(string)

  validation {
    condition = (length(var.allowed_cidrs) > 0 &&
      !contains(var.allowed_cidrs, "0.0.0.0/0") &&
    alltrue([for c in var.allowed_cidrs : can(cidrhost(c, 0))]))
    error_message = "Give at least one valid CIDR and do not use 0.0.0.0/0."
  }
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "min_size" {
  type    = number
  default = 1
}

variable "max_size" {
  type    = number
  default = 4
}

variable "cpu_target" {
  description = "Average CPU percent the group tries to hold"
  type        = number
  default     = 50
}

variable "request_count_target" {
  description = "Requests per target per minute for a second policy. 0 = off"
  type        = number
  default     = 0
}

variable "budget_email" {
  description = "Email for a monthly cost alert. Empty = no budget"
  type        = string
  default     = ""
}

variable "budget_limit_usd" {
  type    = number
  default = 5
}

variable "app_title" {
  description = "Heading on the web page (plain text, no quotes)"
  type        = string
  default     = "Auto Scaling lab"
}

variable "cpu_burn_seconds" {
  description = "CPU time used by each /load request"
  type        = number
  default     = 0.1
}
