variable "cloudflare_account_id" {
  description = "Cloudflare account id owning the zone and both R2 buckets (state + PostgreSQL backups)."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_account_id))
    error_message = "cloudflare_account_id must be the 32-character lowercase hex Cloudflare account id."
  }
}

variable "cloudflare_zone_id" {
  description = "Cloudflare zone id of the domain that hosts the public portfolio site."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_zone_id))
    error_message = "cloudflare_zone_id must be the 32-character lowercase hex Cloudflare zone id."
  }
}

variable "portfolio_domain" {
  description = "Public hostname of the portfolio site. This is the ONLY public DNS record created."
  type        = string
  default     = "portfolio.example.com"

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.portfolio_domain))
    error_message = "portfolio_domain must be a lowercase fully qualified domain name."
  }
}

variable "vps_ipv4" {
  description = "Public IPv4 address of the OVHcloud vps3 host (target of the portfolio A record)."
  type        = string

  validation {
    condition     = can(regex("^((25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])$", var.vps_ipv4))
    error_message = "vps_ipv4 must be a dotted-quad IPv4 address."
  }
}

variable "r2_backup_bucket_name" {
  description = "R2 bucket that stores compressed pg_dumpall backups from the in-cluster CronJob."
  type        = string
  default     = "k3s-postgres-backups"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.r2_backup_bucket_name))
    error_message = "r2_backup_bucket_name must be 3-63 characters of lowercase letters, digits and dashes."
  }
}

variable "backup_retention_days" {
  description = "How many days pg_dumpall objects are kept in R2 before the lifecycle rule expires them."
  type        = number
  default     = 30

  validation {
    condition     = var.backup_retention_days >= 1 && var.backup_retention_days <= 365
    error_message = "backup_retention_days must be between 1 and 365."
  }
}
