# State lives in a Cloudflare R2 bucket (created once by hand, see README.md).
# The endpoint carries the account ID, so it comes from -backend-config:
#   terraform init -backend-config="endpoints={s3=\"https://<account id>.r2.cloudflarestorage.com\"}"
# and the R2 access keys from AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY.
terraform {
  backend "s3" {
    bucket = "lab-tfstate"
    key    = "lab.tfstate"
    region = "auto"

    use_path_style              = true
    use_lockfile                = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}
