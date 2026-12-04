# Security Policy

## Supported releases

Security fixes are provided for the latest published Pairo release. Upgrade only from a release whose SHA-512 digest verifies against its accompanying `SHA512SUMS`.

## Reporting a vulnerability

Please report suspected vulnerabilities privately through GitHub Security Advisories:

https://github.com/redabelyazid21-rgb/pairo/security/advisories/new

Do not publish exploit details, credentials, private workspace data, or personal information in a public issue.

Include the affected Pairo version, operating system, Node.js version, and concise reproduction steps. Remove secrets and personal data from logs before attaching them.

## Distribution integrity

Pairo release archives are SHA-512 verified before extraction. A digest mismatch, unsafe archive path, missing release metadata, or failed readiness handshake must prevent activation or restore the previous active release.

The public distribution repository is separate from the private UACP source repository. Do not request or disclose private source files in a public security report.
