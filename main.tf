# Guardara read-only access for an Oracle Cloud tenancy: the Resource Manager stack behind Guardara
# AI's Quick setup (Add account → Oracle Cloud). It makes Guardara's scanner an identity of its own
# in the customer's tenancy, so Guardara needs no tenancy of its own and no cross-tenancy policy:
#
#   - a user, guardara-scanner, in the tenancy's identity domain ("Default" unless the form says
#     otherwise), that can use API keys and nothing else: no console password, so it can't sign in to
#     the console, and no other kind of credential;
#   - a group, guardara-scanner, with that user in it;
#   - an API key for the user, made here (RSA 2048);
#   - one policy in the root compartment that lets the group read the tenancy's configuration,
#     read-only, tagged with the Guardara AI account's External ID.
#
# With a setup token (pasted from Guardara AI's setup page, or filled in by it in a downloaded stack),
# the stack then sends Guardara AI the tenancy's OCID, the user's OCID, the key's fingerprint and the
# private key, and the home region, so the Add account page connects the tenancy by itself. Guardara AI keeps the private key encrypted and
# Guardara's scanner uses it only to read the tenancy. The token works for a day and can connect only
# one tenancy. The private key is also in the stack's state, as every key Terraform makes is:
# destroying the stack deletes the user, its key, the group and the policy.
#
# The permissions match shared/ociSetup.ts (server/ociStackFiles.test.ts checks it).

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 5.0.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = ">= 4.0.0"
    }
    http = {
      source  = "hashicorp/http"
      version = ">= 3.4.0"
    }
  }
}

provider "oci" {
  region = var.region
}

# Identities and policies can only be changed in the tenancy's home region, whichever region the
# stack is in.
data "oci_identity_region_subscriptions" "home" {
  tenancy_id = var.tenancy_ocid
  filter {
    name   = "is_home_region"
    values = [true]
  }
}

provider "oci" {
  alias  = "home"
  region = data.oci_identity_region_subscriptions.home.region_subscriptions[0].region_name
}

# The identity domain the scanner user is made in.
data "oci_identity_domains" "scanner" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  display_name   = var.identity_domain
  state          = "ACTIVE"
}

locals {
  home_region = data.oci_identity_region_subscriptions.home.region_subscriptions[0].region_name
  domain_url  = data.oci_identity_domains.scanner.domains[0].url

  # What Guardara's scanner may do in the tenancy, read-only. None of it reads secrets, object
  # contents or key material.
  permissions = [
    "inspect all-resources",
    "read users",
    "read authentication-policies",
    "read domains",
    "read cloudevents-rules",
    "read ons-topics",
    "read ons-subscriptions",
    "read cloud-guard-family",
    "read virtual-network-family",
    "read instance-family",
    "read buckets",
    "read objectstorage-namespaces",
    "read log-groups",
    "read vaults",
    "read keys",
  ]
}

resource "oci_identity_domains_user" "scanner" {
  provider      = oci.home
  idcs_endpoint = local.domain_url
  schemas = [
    "urn:ietf:params:scim:schemas:core:2.0:User",
    "urn:ietf:params:scim:schemas:oracle:idcs:extension:user:User",
    "urn:ietf:params:scim:schemas:oracle:idcs:extension:capabilities:User",
  ]
  user_name   = "guardara-scanner"
  description = "Guardara's scanner: reads this tenancy's configuration, read-only, with an API key"
  name {
    family_name = "Guardara scanner"
  }
  # Most identity domains need a primary email for every user (CreateUser answers 400 without one).
  # The recovery one keeps later plans from wanting to add it.
  emails {
    value   = var.scanner_email
    type    = "work"
    primary = true
  }
  emails {
    value = var.scanner_email
    type  = "recovery"
  }
  # No welcome email: the user never signs in to the console.
  urnietfparamsscimschemasoracleidcsextensionuser_user {
    bypass_notification = true
  }
  # API keys and nothing else. Not a service user: Oracle refuses CreateUser if a service user's
  # capabilities are set, and an API key for a service user without them ("You can not create ApiKey
  # for this user"); both seen in a real tenancy.
  urnietfparamsscimschemasoracleidcsextensioncapabilities_user {
    can_use_api_keys                 = true
    can_use_auth_tokens              = false
    can_use_console_password         = false
    can_use_customer_secret_keys     = false
    can_use_db_credentials           = false
    can_use_oauth2client_credentials = false
    can_use_smtp_credentials         = false
  }
}

resource "oci_identity_domains_group" "scanner" {
  provider      = oci.home
  idcs_endpoint = local.domain_url
  schemas       = ["urn:ietf:params:scim:schemas:core:2.0:Group"]
  display_name  = "guardara-scanner"
  members {
    type  = "User"
    value = oci_identity_domains_user.scanner.id
  }
}

# The user's API key. Only Guardara AI gets the private key (below), and the stack's state.
resource "tls_private_key" "scanner" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "oci_identity_domains_api_key" "scanner" {
  provider      = oci.home
  idcs_endpoint = local.domain_url
  schemas       = ["urn:ietf:params:scim:schemas:oracle:idcs:apikey"]
  description   = "Guardara's scanner"
  key           = tls_private_key.scanner.public_key_pem
  user {
    value = oci_identity_domains_user.scanner.id
    ocid  = oci_identity_domains_user.scanner.ocid
  }
}

resource "oci_identity_policy" "guardara" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "guardara-scanner-access"
  description    = "Lets Guardara's scanner user read this tenancy's configuration (read-only)"
  statements     = [for p in local.permissions : "Allow group id ${oci_identity_domains_group.scanner.ocid} to ${p} in tenancy"]
  # Ties the tenancy to the Guardara AI account it was set up for.
  freeform_tags = { "guardara-external-id" = var.external_id }
}

# Tells Guardara AI how to reach this tenancy, once the key and the policy exist. It sends only the
# token, the tenancy's, the policy's and the user's OCIDs, the key's fingerprint, the private key and
# the home region. Guardara's answer, whatever it is, never fails the stack.
data "http" "guardara" {
  count  = nonsensitive(var.setup_token == "") ? 0 : 1
  url    = "${var.guardara_url}/api/cloud/oci/stack-report"
  method = "POST"
  request_headers = {
    Accept         = "application/json"
    "Content-Type" = "application/json"
  }
  request_body = jsonencode({
    token       = var.setup_token
    tenancyId   = var.tenancy_ocid
    policyId    = oci_identity_policy.guardara.id
    userId      = oci_identity_domains_user.scanner.ocid
    fingerprint = oci_identity_domains_api_key.scanner.fingerprint
    privateKey  = tls_private_key.scanner.private_key_pem
    region      = local.home_region
  })
  retry {
    attempts     = 3
    min_delay_ms = 2000
  }
}
