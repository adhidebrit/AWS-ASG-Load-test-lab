module "asg_lab" {
  source = "./modules/asg_lab"

  name_prefix          = var.name_prefix
  allowed_cidrs        = var.allowed_cidrs
  instance_type        = var.instance_type
  min_size             = var.min_size
  max_size             = var.max_size
  cpu_target           = var.cpu_target
  request_count_target = var.request_count_target
  budget_email         = var.budget_email
  budget_limit_usd     = var.budget_limit_usd
}
