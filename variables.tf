# Filled in by Resource Manager; `terraform apply` run by hand asks for them.
variable "tenancy_ocid" {
  type        = string
  description = "The OCID of the tenancy to scan (Oracle Cloud console: Tenancy details)."
}

variable "region" {
  type        = string
  description = "A region the tenancy subscribes to, such as its home region (for example us-ashburn-1)."
}

# Asked of whoever creates the stack, on Resource Manager's form or by `terraform apply`.
variable "scanner_email" {
  type        = string
  description = "An email address for the scanner user, such as your security team's. Oracle needs one for every user in most identity domains; the stack asks Oracle not to send it a welcome email."
  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.scanner_email))
    error_message = "The scanner user's email is an email address, such as security@example.com."
  }
}

# Filled in by Guardara AI: by the Create stack link, or in the stack Guardara AI lets you download
# (the "# guardara:" defaults below are where it writes them).
variable "external_id" {
  type        = string
  description = "The Guardara AI account's External ID, tagged on the policy."
  default     = "" # guardara:external_id
  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,128}$", var.external_id))
    error_message = "The External ID is the one Guardara AI shows for this account (letters, digits, - and _)."
  }
}

variable "setup_token" {
  type        = string
  description = "One-time token that lets the stack connect the tenancy to Guardara AI."
  default     = "" # guardara:setup_token
  sensitive   = true
  validation {
    condition     = var.setup_token == "" || can(regex("^gso_[A-Za-z0-9_-]{43}$", var.setup_token))
    error_message = "The setup token is the one on Guardara AI's setup page (it starts gso_), or empty."
  }
}

variable "guardara_url" {
  type        = string
  description = "Guardara AI's address."
  default     = "https://www.guardara.ai" # guardara:guardara_url
  validation {
    condition     = can(regex("^https://[a-z0-9.-]+(:[0-9]+)?$", var.guardara_url))
    error_message = "Guardara AI's address is an https:// origin, such as https://www.guardara.ai."
  }
}

variable "identity_domain" {
  type        = string
  description = "The identity domain the scanner user and its group are made in."
  default     = "Default"
}
