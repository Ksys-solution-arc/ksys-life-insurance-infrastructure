#!/usr/bin/env bash
# Partner certificates for the partner API (https://partners.<domain>).
#
# KSYS runs a small private CA per environment. CloudFront trusts it (trust store built from
# environments/<env>/partner-ca/ca-bundle.pem); every partner gets a client certificate signed by
# it. Kong then maps each certificate's SHA-256 fingerprint to one partner (platform-addon
# repository, konnect/environments/<env>/terraform.tfvars, partners = {...}).
#
# Private keys stay in ~/secure (chmod 600) and never go to Git:
#   ~/secure/ksys-partner-ca/<env>/ca.key                       CA private key
#   ~/secure/ksys-partners/<env>/<partner>/<date-time>/         partner key, CSR, certificate
# Only ca.crt (public) is copied into the repository as partner-ca/ca-bundle.pem.
#
# Usage (run from the repository root):
#   scripts/partner-pki.sh init-ca     <env>                     create the CA (once per environment)
#   scripts/partner-pki.sh issue       <env> <partner> [days]   new key + certificate (tests, or a
#                                                                partner who cannot make a CSR)
#   scripts/partner-pki.sh sign        <env> <partner> <csr> [days]
#                                                                sign a CSR the partner sent (normal
#                                                                case: their key never leaves them)
#   scripts/partner-pki.sh fingerprint <certificate>            SHA-256 fingerprint as Kong wants it
#   scripts/partner-pki.sh unknown-ca  <env>                    certificate from a CA nobody trusts
#                                                                (negative test)
set -euo pipefail

SECURE="${KSYS_SECURE_DIR:-$HOME/secure}"
CA_DAYS=1825         # CA: 5 years
DEFAULT_DAYS=90      # partner certificates: 90 days, then rotate
ORG="KSYS Life Insurance"

die() { echo "ERROR: $*" >&2; exit 1; }
need_env() { [[ "${1:-}" =~ ^(dev|prod)$ ]] || die "environment must be dev or prod"; }
need_partner() { [[ "${1:-}" =~ ^[a-z0-9][a-z0-9-]{1,40}$ ]] || die "partner name: lower-case letters, digits and - (for example acme-insurance)"; }

fingerprint() {
  openssl x509 -in "$1" -noout -fingerprint -sha256 | cut -d= -f2 | tr -d ':' | tr 'A-F' 'a-f'
}

ca_dir() { echo "$SECURE/ksys-partner-ca/$1"; }

client_ext() {
  cat <<'EOF'
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature
extendedKeyUsage = clientAuth
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF
}

sign_csr() { # env partner csr days outdir
  local env="$1" partner="$2" csr="$3" days="$4" out="$5" ca
  ca="$(ca_dir "$env")"
  [ -f "$ca/ca.key" ] || die "no CA for $env yet: run init-ca $env first"
  openssl req -in "$csr" -noout -verify >/dev/null 2>&1 || die "$csr is not a valid CSR"
  # The certificate's CN is always the partner name, whatever the CSR asked for
  openssl x509 -req -in "$csr" -CA "$ca/ca.crt" -CAkey "$ca/ca.key" -CAcreateserial \
    -CAserial "$ca/ca.srl" -days "$days" -sha256 \
    -subj "/O=$ORG partners/OU=$env/CN=$partner" \
    -extfile <(client_ext) -out "$out/$partner.crt" 2>/dev/null
  openssl verify -CAfile "$ca/ca.crt" "$out/$partner.crt" >/dev/null
  cat <<EOF

Certificate : $out/$partner.crt   (send this file to the partner)
Valid until : $(openssl x509 -in "$out/$partner.crt" -noout -enddate | cut -d= -f2)
Fingerprint : $(fingerprint "$out/$partner.crt")

Next: add the fingerprint to partners.$partner.cert_sha256 in the platform-addon repository
      (konnect/environments/$env/terraform.tfvars) and open a pull request.
EOF
}

cmd="${1:-}"; shift || true
case "$cmd" in
  init-ca)
    env="${1:-}"; need_env "$env"
    ca="$(ca_dir "$env")"
    [ -f "$ca/ca.key" ] && die "CA for $env already exists in $ca (delete it only if you really want a new CA)"
    [ -d "environments/$env" ] || die "run this from the infrastructure repository root"
    mkdir -p "$ca" && chmod 700 "$SECURE" "$SECURE/ksys-partner-ca" "$ca"
    openssl ecparam -name secp384r1 -genkey -noout -out "$ca/ca.key"
    chmod 600 "$ca/ca.key"
    openssl req -x509 -new -key "$ca/ca.key" -sha384 -days "$CA_DAYS" \
      -subj "/O=$ORG/OU=$env/CN=KSYS Life $env partner CA" \
      -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
      -addext "keyUsage=critical,keyCertSign,cRLSign" \
      -addext "subjectKeyIdentifier=hash" \
      -out "$ca/ca.crt"
    mkdir -p "environments/$env/partner-ca"
    cp "$ca/ca.crt" "environments/$env/partner-ca/ca-bundle.pem"
    cat <<EOF
CA private key : $ca/ca.key   (never share, never commit; back it up somewhere safe)
CA certificate : environments/$env/partner-ca/ca-bundle.pem   (public; commit it)
Valid until    : $(openssl x509 -in "$ca/ca.crt" -noout -enddate | cut -d= -f2)
EOF
    ;;

  issue)
    env="${1:-}"; partner="${2:-}"; days="${3:-$DEFAULT_DAYS}"
    need_env "$env"; need_partner "$partner"
    out="$SECURE/ksys-partners/$env/$partner/$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$out" && chmod 700 "$SECURE/ksys-partners" "$out"
    openssl ecparam -name prime256v1 -genkey -noout -out "$out/$partner.key"
    chmod 600 "$out/$partner.key"
    openssl req -new -key "$out/$partner.key" -subj "/CN=$partner" -out "$out/$partner.csr"
    sign_csr "$env" "$partner" "$out/$partner.csr" "$days" "$out"
    echo "Private key : $out/$partner.key"
    ;;

  sign)
    env="${1:-}"; partner="${2:-}"; csr="${3:-}"; days="${4:-$DEFAULT_DAYS}"
    need_env "$env"; need_partner "$partner"; [ -f "$csr" ] || die "CSR file not found: $csr"
    out="$SECURE/ksys-partners/$env/$partner/$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$out" && chmod 700 "$SECURE/ksys-partners" "$out"
    sign_csr "$env" "$partner" "$csr" "$days" "$out"
    ;;

  fingerprint)
    [ -f "${1:-}" ] || die "usage: fingerprint <certificate>"
    fingerprint "$1"
    ;;

  unknown-ca)
    env="${1:-}"; need_env "$env"
    out="$SECURE/ksys-partners/$env/unknown-ca"
    rm -rf "$out"; mkdir -p "$out" && chmod 700 "$out"
    openssl ecparam -name prime256v1 -genkey -noout -out "$out/ca.key"
    openssl req -x509 -new -key "$out/ca.key" -sha256 -days 30 -subj "/CN=Not a KSYS CA" \
      -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" -out "$out/ca.crt"
    openssl ecparam -name prime256v1 -genkey -noout -out "$out/client.key"
    openssl req -new -key "$out/client.key" -subj "/CN=intruder" -out "$out/client.csr"
    openssl x509 -req -in "$out/client.csr" -CA "$out/ca.crt" -CAkey "$out/ca.key" -CAcreateserial \
      -CAserial "$out/ca.srl" -days 30 -sha256 -extfile <(client_ext) -out "$out/client.crt" 2>/dev/null
    chmod 600 "$out"/*.key
    echo "Untrusted test certificate: $out/client.crt  key: $out/client.key"
    ;;

  *)
    sed -n '2,24p' "$0"; exit 1
    ;;
esac
