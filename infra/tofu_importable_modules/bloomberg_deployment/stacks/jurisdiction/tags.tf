# Every AWS resource in this stack is tagged with the jurisdiction through the AWS provider's
# default_tags. Providers are configured by the calling root module (a reusable module must not
# configure its own), so this check fails the plan if the root forgot to set the tag, or set it to
# a different jurisdiction than the one this stack is deploying.
#
# Root module example:
#
#   provider "aws" {
#     default_tags {
#       tags = { Jurisdiction = var.jurisdiction }
#     }
#   }
data "aws_default_tags" "current" {
  lifecycle {
    postcondition {
      condition     = lookup(self.tags, "Jurisdiction", null) == var.jurisdiction_name
      error_message = "The AWS provider passed to the jurisdiction stack must set default_tags { tags = { Jurisdiction = \"${var.jurisdiction_name}\" } } so every resource is tagged with its jurisdiction."
    }
  }
}
