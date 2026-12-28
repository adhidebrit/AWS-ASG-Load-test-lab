output "alb_dns_name" {
  value = module.asg_lab.alb_dns_name
}

output "alb_url" {
  description = "Open in your browser"
  value       = "http://${module.asg_lab.alb_dns_name}"
}

output "load_url" {
  description = "Target for load tests"
  value       = "http://${module.asg_lab.alb_dns_name}/load"
}

output "loadtest_env_line" {
  description = "Paste into loadtest/.env"
  value       = "ALB_URL=http://${module.asg_lab.alb_dns_name}"
}

output "asg_name" {
  value = module.asg_lab.asg_name
}

output "target_group_arn" {
  value = module.asg_lab.target_group_arn
}

output "check_scaling_command" {
  description = "Recent scaling activity"
  value       = "aws autoscaling describe-scaling-activities --region ${var.region} --auto-scaling-group-name ${module.asg_lab.asg_name} --max-items 5"
}

output "check_health_command" {
  description = "Target health"
  value       = "aws elbv2 describe-target-health --region ${var.region} --target-group-arn ${module.asg_lab.target_group_arn}"
}
