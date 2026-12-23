terraform {
  required_version = ">= 1.6"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.0"
    }
  }

  # Remote state lives in a dedicated Cloudflare R2 bucket (`tfstate`), kept
  # separate from the PostgreSQL backup bucket (`r2_backup_bucket_name`).
  # R2 is S3-compatible. Export credentials in your shell, never in git:
  #   export AWS_ACCESS_KEY_ID=<R2 access key id>
  #   export AWS_SECRET_ACCESS_KEY=<R2 secret access key>
  # Create the bucket once (see README.md), then uncomment and fill in the
  # account id:
  #
  # backend "s3" {
  #   bucket = "tfstate"
  #   key    = "k3s-gitops-aiops/terraform.tfstate"
  #   region = "auto"
  #
  #   endpoints                   = { s3 = "https://<cloudflare_account_id>.r2.cloudflarestorage.com" }
  #   use_path_style              = true
  #   skip_credentials_validation = true
  #   skip_region_validation      = true
  #   skip_requesting_account_id  = true
  #   skip_s3_checksum            = true
  # }
}

provider "cloudflare" {
  # Authentication comes from the CLOUDFLARE_API_TOKEN environment variable
  # (Zone:DNS:Edit + Account:R2:Edit). Never commit a token.
}
