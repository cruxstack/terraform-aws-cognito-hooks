output "presignup_hook_lambda_fn_arn" {
  description = "ARN of the PreSignUp Lambda, or an empty string when disabled."
  value       = local.presignup_hook_enabled ? aws_lambda_function.presignup_hook[0].arn : ""
}

output "postconfirmation_hook_lambda_fn_arn" {
  description = "ARN of the PostConfirmation Lambda, or an empty string when disabled."
  value       = local.postconfirmation_hook_enabled ? aws_lambda_function.postconfirmation_hook[0].arn : ""
}

output "preauthentication_hook_lambda_fn_arn" {
  description = "ARN of the PreAuthentication Lambda, or an empty string when disabled."
  value       = local.preauthentication_hook_enabled ? aws_lambda_function.preauthentication_hook[0].arn : ""
}

output "preauthentication_hook_rotation_table_name" {
  description = "Name of the password rotation table, or an empty string without password rotation."
  value       = local.rotation_table_name
}
