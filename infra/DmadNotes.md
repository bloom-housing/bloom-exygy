# Setting up Github OIDC

Make sure you've run the deployer permission set policy, as this will create the required OIDC role in AWS with the required deployer permission set.

You will also need to add the arn of the bloom-terraform-cicd-actions iam role to the list of deployer policies. this is done in the exygy.amazon account in identity center.
Idenity Center -> Permission Sets -> bloom-prod-iam-admin -> scroll down to the inline policy, add the arn of the OIDC account at the bottom of the list

Also need to modify the bucket permissions to make sure the OIDC role can access the tofu state buckets