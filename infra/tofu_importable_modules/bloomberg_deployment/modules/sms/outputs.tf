output "sms_phone_number" {
  value       = one(aws_pinpointsmsvoicev2_phone_number.api_sms[*].phone_number)
  description = "Phone number provisioned for sending SMS (E.164 format). Null if SMS is not configured."
}

output "sms_phone_number_arn" {
  value       = one(aws_pinpointsmsvoicev2_phone_number.api_sms[*].arn)
  description = "ARN of the phone number provisioned for sending SMS. Null if SMS is not configured."
}
