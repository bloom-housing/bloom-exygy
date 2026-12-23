# Values kept out of this repository. Copy to env.sh (gitignored), fill in, and `source` it before
# running tofu in ../bloomberg_shared or ./jurisdiction, or scripts/bloomberg-config.sh.
# In CI, set the same variables as secrets.
export TF_VAR_aws_account_number="000000000000"
export TF_VAR_tofu_state_bucket="example-tofu-state-bucket"
