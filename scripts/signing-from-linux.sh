#!/usr/bin/env bash
# Create Apple signing assets on Linux with openssl, then store them as GitHub secrets.
#
#   ./scripts/signing-from-linux.sh csr                 # step 1: make key + CSR to upload to Apple
#   ./scripts/signing-from-linux.sh p12 distribution.cer  # step 2: turn Apple's .cer into a .p12
#   ./scripts/signing-from-linux.sh secrets             # step 3: push everything to GitHub (needs gh)
#
# Files are kept in ./signing (git-ignored). Never commit them.
set -euo pipefail
DIR="signing"
mkdir -p "$DIR"

case "${1:-}" in
  csr)
    read -rp "Your email (for the certificate request): " EMAIL
    openssl genrsa -out "$DIR/dist.key" 2048
    openssl req -new -key "$DIR/dist.key" -out "$DIR/dist.certSigningRequest" \
      -subj "/emailAddress=${EMAIL}/CN=Arqam Distribution/C=OM"
    echo "Upload $DIR/dist.certSigningRequest at developer.apple.com > Certificates > + > Apple Distribution"
    ;;

  p12)
    CER="${2:?path to the .cer you downloaded from Apple}"
    openssl x509 -inform DER -in "$CER" -out "$DIR/dist.pem"
    read -rsp "Choose a password for the .p12: " PW; echo
    # -legacy: macOS Keychain cannot import OpenSSL 3's default (AES) p12 encryption.
    openssl pkcs12 -export -legacy -inkey "$DIR/dist.key" -in "$DIR/dist.pem" \
      -out "$DIR/dist.p12" -passout "pass:${PW}"
    printf '%s' "$PW" > "$DIR/p12-password.txt"
    echo "Created $DIR/dist.p12"
    ;;

  secrets)
    command -v gh >/dev/null || { echo "Install the GitHub CLI (gh) first"; exit 1; }
    read -rp  "Apple Team ID (10 chars): " TEAM
    read -rp  "Path to App profile (.mobileprovision): " APP_PROF
    read -rp  "Path to Keyboard profile (.mobileprovision): " KB_PROF
    read -rp  "App Store Connect API Key ID: " KEY_ID
    read -rp  "App Store Connect Issuer ID: " ISSUER
    read -rp  "Path to AuthKey_XXXX.p8: " P8
    gh secret set APPLE_TEAM_ID           --body "$TEAM"
    gh secret set DIST_CERT_P12_BASE64    --body "$(base64 -w0 "$DIR/dist.p12")"
    gh secret set DIST_CERT_PASSWORD      --body "$(cat "$DIR/p12-password.txt")"
    gh secret set APP_PROFILE_BASE64      --body "$(base64 -w0 "$APP_PROF")"
    gh secret set KEYBOARD_PROFILE_BASE64 --body "$(base64 -w0 "$KB_PROF")"
    gh secret set ASC_KEY_ID              --body "$KEY_ID"
    gh secret set ASC_ISSUER_ID           --body "$ISSUER"
    gh secret set ASC_KEY_P8_BASE64       --body "$(base64 -w0 "$P8")"
    echo "All 8 secrets set."
    ;;

  *)
    sed -n '2,8p' "$0"; exit 1 ;;
esac
