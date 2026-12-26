# Security Policy

## Supported releases

Security fixes are applied to the active development branch and then included in a reviewed release. Do not assume an unsigned installer is trusted merely because it was produced by CI.

## Reporting a vulnerability

Please do not publish exploitable details in public issues or pull requests. Use GitHub's private vulnerability reporting / Security Advisories for this repository when available. Include:
- affected CODEX version and platform;
- concise reproduction steps;
- impact and any relevant logs, with secrets and personal data removed.

Do not attach passwords, API keys, private keys, customer records, or production credentials.

## Release integrity

Windows releases publish SHA-256 hashes and a signing-status report. Verify the hash against the release manifest before installation. An unsigned status means Authenticode trust has not been established. Hash verification is integrity checking, not a malware verdict.

## Scope and limitations

CI build success is not a security certification. CODEX does not claim to be virus-free, independently penetration-tested, Microsoft-certified, or backed by a registered legal entity unless a separate, verifiable assessment or registration exists. Trusted Authenticode signing is enabled only when a valid Code Signing certificate is configured securely in GitHub Actions.
