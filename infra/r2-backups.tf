# Cloudflare R2 bucket for the in-cluster `pg_dumpall` backup CronJob.
# Separate from the `tfstate` bucket used by the Terraform backend.

resource "cloudflare_r2_bucket" "postgres_backups" {
  account_id = var.cloudflare_account_id
  name       = var.r2_backup_bucket_name
  location   = "WEUR" # R2 location hint (West Europe); see README for other regions.
}

# Retention: objects written under `pg_dumpall/` are expired by R2 itself once
# they are older than `backup_retention_days`, so the cluster never needs delete
# credentials for pruning and the bucket cannot grow without bound.
resource "cloudflare_r2_bucket_lifecycle" "postgres_backups" {
  account_id  = var.cloudflare_account_id
  bucket_name = cloudflare_r2_bucket.postgres_backups.name

  rules = {
    "expire-pg-dumpall" = {
      enabled = true
      conditions = {
        prefix = "pg_dumpall/"
      }
      delete_objects_transition = {
        condition = {
          type    = "Age"
          max_age = var.backup_retention_days * 86400
        }
      }
    }
  }
}
