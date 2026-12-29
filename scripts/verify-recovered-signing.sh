#!/usr/bin/env bash
# Functional key recovery check. Private key bytes stay in an anonymous pipe.
set -euo pipefail
test "$#" -eq 2
kit=$(realpath "$1")
expected=$2
work=$(mktemp -d)
chmod 700 "$work"
printf 'NULL public signing recovery verification\n' > "$work/marker.txt"
openssl pkcs12 -in "$kit" -passin env:NULL_RECOVERY_PASSWORD -clcerts -nokeys 2>/dev/null |
  openssl x509 -outform DER > "$work/certificate.der"
actual=$(sha256sum "$work/certificate.der" | cut -d ' ' -f1)
test "$actual" = "$expected"
openssl x509 -inform DER -in "$work/certificate.der" -pubkey -noout > "$work/public.pem"
openssl pkcs12 -in "$kit" -passin env:NULL_RECOVERY_PASSWORD -nocerts -nodes 2>/dev/null |
  openssl dgst -sha256 -sign /dev/stdin -out "$work/signature.bin" "$work/marker.txt" 2>/dev/null
openssl dgst -sha256 -verify "$work/public.pem" -signature "$work/signature.bin" "$work/marker.txt"
echo 'Portable signing key recovered and signature verified in Linux without Windows DPAPI.'
