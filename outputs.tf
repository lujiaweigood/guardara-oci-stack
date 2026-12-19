output "user" {
  description = "Guardara's scanner user, a service user with an API key and read-only access."
  value       = oci_identity_domains_user.scanner.user_name
}

output "policy" {
  description = "The read-only policy for the scanner user's group, in the root compartment."
  value       = oci_identity_policy.guardara.name
}

output "tenancy_ocid" {
  description = "This tenancy's OCID."
  value       = var.tenancy_ocid
}

output "guardara" {
  description = "What Guardara AI answered."
  value = (
    length(data.http.guardara) == 0
    ? "No setup token, so nothing was sent to Guardara AI: connect the tenancy from Guardara AI's Add account page, which fills one in."
    : try(
      jsondecode(data.http.guardara[0].response_body).message,
      jsondecode(data.http.guardara[0].response_body).error,
      "Guardara AI answered ${data.http.guardara[0].status_code}: connect the tenancy again from the Add account page.",
    )
  )
}
