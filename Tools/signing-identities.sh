#!/usr/bin/env bash
# Prints the "Apple Development" certificates that can sign a build, one per line: SHA-1 hash and team id.
# `security find-identity -v` also lists certificates that Apple has revoked. macOS kills an app signed with one,
# reports it as malware and moves it to the Trash, so those are left out here. Used by build.sh and ios/build.sh.
set -euo pipefail

work="$(mktemp -d -t ampbench-signing)"
trap 'rm -rf "$work"' EXIT

security find-identity -v -p codesigning | awk '/Apple Development/ { print $2 }' | while IFS= read -r hash; do
    security find-certificate -a -Z -p \
        | awk -v hash="$hash" '/^SHA-1 hash:/ { wanted = ($3 == hash) } wanted && /^-----BEGIN/,/^-----END/' > "$work/cert.pem"
    [[ -s "$work/cert.pem" ]] || continue
    # Only a clear "revoked" counts: without a network the certificate stays usable.
    verdict="$(security verify-cert -c "$work/cert.pem" -p codeSign -R ocsp 2>&1 || true)"
    if [[ "$verdict" == *CERT_REVOKED* ]]; then
        echo "Certificate $hash is revoked, not used." >&2
        continue
    fi
    team="$(openssl x509 -in "$work/cert.pem" -noout -subject -nameopt multiline \
        | awk -F '= ' '/organizationalUnitName/ { print $2; exit }')"
    echo "$hash $team"
done
