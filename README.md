# Guardara read-only access for Oracle Cloud

The Oracle Cloud Resource Manager stack that connects an Oracle Cloud tenancy to
[Guardara AI](https://www.guardara.ai). It gives Guardara's scanner a read-only identity of its own in
your tenancy, so Guardara can read the tenancy's configuration and nothing else.

Start from Guardara AI: **Add cloud account → Oracle Cloud → Quick setup**. The page shows a one-time
setup token to copy, and its **Create stack in Oracle Cloud** button opens this stack in Resource
Manager with your Guardara account's values filled in. There you paste the token, enter an email for
the scanner user, tick **Run apply** and choose **Create**.

## What it creates

Applied as an administrator of the tenancy (someone who can create users and groups in its identity
domain and policies in its root compartment), the stack makes:

- a user, `guardara-scanner`, in the identity domain (`Default` unless you choose another). It can
  use API keys and nothing else: no console password, so it can't sign in to the console, and no
  auth tokens, customer secret keys, or database, OAuth client or SMTP credentials. It isn't a
  service user, because Oracle won't give a service user an API key. Oracle needs an email for
  every user; the stack uses the one you enter and asks Oracle not to send it a welcome email;
- a group, `guardara-scanner`, with the user in it;
- an API key for the user, from an RSA key pair the stack generates;
- one policy, `guardara-scanner-access`, in the root compartment, tagged with your Guardara account's
  External ID. It lets the group `inspect all-resources` and `read` users, authentication policies,
  domains, events rules, notification topics and subscriptions, Cloud Guard, networking, instances,
  buckets, the Object Storage namespace, log groups, vaults and keys. The exact statements are in
  [`main.tf`](main.tf) (`local.permissions`).

## What it sends to Guardara AI

With a setup token, the stack POSTs the tenancy's OCID, the user's OCID, the key's fingerprint, the
private key and the home region to Guardara AI (`/api/cloud/oci/stack-report`), and the setup page
connects the tenancy by itself. Guardara AI keeps the key encrypted and uses it only to read the
tenancy's configuration. A token works for a day and connects one tenancy; without one, the stack
sends nothing.

As with any Terraform that makes a key, the private key is also in the stack's Terraform state, which
Resource Manager keeps encrypted in your tenancy. No output contains it.

## Variables

| Variable | Filled in by | What it is |
|---|---|---|
| `scanner_email` | you | An email for the scanner user, such as your security team's. |
| `setup_token` | you (pasted from Guardara AI) | The one-time token that lets the stack report back. |
| `external_id` | the Create stack link | Your Guardara account's External ID, tagged on the policy. |
| `guardara_url` | default | Where the stack sends the key: `https://www.guardara.ai`. |
| `identity_domain` | default | The identity domain for the user and group: `Default`. |
| `tenancy_ocid`, `region` | Resource Manager | The tenancy and region the stack runs in. |

## With the Terraform CLI

Guardara AI's **Oracle Cloud → Terraform** tab downloads the same stack with your values written in.
With Terraform 1.5 or later and the OCI provider signed in as a tenancy administrator:

```
unzip guardara-oci-stack.zip -d guardara-oci-stack
cd guardara-oci-stack
terraform init
terraform apply
```

Terraform asks for `tenancy_ocid`, `region` and `scanner_email`.

## Removing access

Destroy the stack (in Resource Manager, **Destroy**; with the CLI, `terraform destroy`). That deletes
the user, its key, the group and the policy, and with them Guardara's access.

## Releases

Each release has `guardara-oci-stack.zip`, these four files at the zip's root. Guardara AI's link
opens the latest release:
`https://github.com/lujiaweigood/guardara-oci-stack/releases/latest/download/guardara-oci-stack.zip`.

Releases are published by the `Release` workflow ([`.github/workflows/release.yml`](.github/workflows/release.yml)).
On every push to `main` it checks the stack (`terraform fmt` and `validate`, and the form
description within Resource Manager's 400 characters), builds the zip, and compares it with the
latest release. If any of the four files changed, it publishes the next patch version (v1.0.1,
v1.0.2, …) with the zip, then checks that the link above serves it. To publish a minor or major
version, run the workflow from the Actions tab with a version such as `v1.1.0`.
