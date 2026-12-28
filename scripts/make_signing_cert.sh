#!/usr/bin/env zsh
# Creates the self-signed certificate that release builds are signed with.
# Every release signed with the same certificate has the same identity to macOS, so updates can keep
# the Input Monitoring grant. It does not replace notarization: Gatekeeper still warns on first open.
# Run this once and keep the files: a new certificate means everyone has to grant the permission again.
set -euo pipefail

OUT="${1:?Usage: $0 <empty folder outside the repository>}"
mkdir -p "${OUT}"
OUT="$(cd "${OUT}" && pwd)"
if [[ -e "${OUT}/gemimi-signing.p12" ]]; then
    echo "❌ ${OUT}/gemimi-signing.p12 already exists; keep using it." >&2
    exit 1
fi
umask 077
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

cat > "${WORK}/config" << EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Gemimi Release
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
PASSWORD="$(/usr/bin/openssl rand -hex 16)"
# The system openssl writes a .p12 that the macOS keychain can read; OpenSSL 3 doesn't by default.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "${WORK}/config" \
    -keyout "${WORK}/key.pem" -out "${WORK}/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "${WORK}/key.pem" -in "${WORK}/cert.pem" -name "Gemimi Release" \
    -out "${OUT}/gemimi-signing.p12" -passout "pass:${PASSWORD}"
base64 -i "${OUT}/gemimi-signing.p12" -o "${OUT}/SIGNING_P12_BASE64.txt"
print -n "${PASSWORD}" > "${OUT}/SIGNING_P12_PASSWORD.txt"

echo "✨ Created in ${OUT}. Add the contents of these files as repository secrets with the same names"
echo "   (GitHub → Settings → Secrets and variables → Actions), then keep a private backup:"
echo "   SIGNING_P12_BASE64.txt, SIGNING_P12_PASSWORD.txt"
