# CODEX Windows Release Security and Ownership

## Product identity

- Product name: CODEX System
- Publisher label shown in installer and Windows version metadata: CODEX
- Product version currently configured by the Windows workflow: 2.0.0
- Copyright metadata is a product notice. It is not a government registration, trademark registration, proof of company incorporation, or proof of ownership by itself.

Use the CODEX name consistently in the application, installer, executable version resources, release manifest, and future signing certificate subject. Do not claim a legal entity name, registration number, trademark, or certification unless supporting documents exist.

## Authenticode signing

The Windows workflow supports optional Authenticode signing when both GitHub Actions repository secrets are configured:

- `CODEX_SIGNING_CERT_BASE64`: Base64-encoded PFX containing a trusted Code Signing certificate and private key.
- `CODEX_SIGNING_CERT_PASSWORD`: Password for that PFX.

Certificate requirements:
- The certificate must be issued by a certificate authority trusted by Windows for the intended distribution channel.
- It must include the Code Signing EKU (1.3.6.1.5.5.7.3.3), be valid at signing time, and contain a private key.
- The certificate subject must identify CODEX.
- The workflow signs Windows EXE/DLL files and the installer with SHA-256 and an RFC 3161 timestamp, then verifies signatures with SignTool.
- The temporary PFX and imported certificate are removed from the runner after signing.

Never commit a PFX, private key, certificate password, or signing token to the repository. Configure secrets in GitHub repository settings only after obtaining a legitimate certificate. Do not send secrets through chat, issues, pull requests, or logs.

If the secrets are absent, the workflow deliberately produces an unsigned installer and an explicit `UNSIGNED` report. This is expected and must not be described as trusted, certified, or Smart App Control approved.

## Self-signed development certificates

A self-signed certificate can be used for controlled development experiments only. It is not a publicly trusted publisher identity, does not establish legal ownership, and does not guarantee acceptance by SmartScreen or Smart App Control. Do not use a self-signed certificate to imply Microsoft or CA verification.

## Release integrity

Each Windows build produces:
- SHA-256 hashes for the installer and portable ZIP.
- A release manifest containing product/version, commit, build timestamp, and hashes.
- A signing report stating whether Authenticode signing was performed and verified.

A matching SHA-256 proves that a downloaded file matches the published hash; it does not prove that the file is harmless or that the publisher is legally registered. Distribute the manifest and hashes alongside the exact release artifact.

## Security verification scope

Build success, checksum generation, and Authenticode verification are separate checks. They do not replace malware scanning, dependency vulnerability review, penetration testing, or an independent security assessment. Do not label CODEX as "virus-free", "certified secure", or "Microsoft approved" based only on CI results.

Before public distribution:
1. Review Flutter and native dependency advisories.
2. Scan release artifacts with reputable endpoint security products.
3. Test installation, upgrade, repair, and uninstall on clean supported Windows versions.
4. Verify publisher identity and signatures on every executable and DLL.
5. Keep the signing key protected and rotate/revoke it if compromise is suspected.
6. Publish release notes, checksums, and a clear support contact.

## Current limitation

CODEX does not currently have a trusted Code Signing certificate configured. Until one is legitimately obtained and added as GitHub Actions secrets, Windows artifacts remain unsigned and may still be blocked by Smart App Control. No workflow change can truthfully guarantee otherwise.
