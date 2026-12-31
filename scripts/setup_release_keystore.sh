#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# setup_release_keystore.sh
# Generates an Android release upload keystore, writes android/key.properties,
# and optionally configures GitHub Actions repository secrets.
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
ANDROID_DIR="$REPO_ROOT/android"
APP_DIR="$ANDROID_DIR/app"
KEYSTORE_PATH="$APP_DIR/upload-keystore.jks"
KEY_PROPERTIES_PATH="$ANDROID_DIR/key.properties"
ALIAS="upload"

echo "=== Sudo Lift Android Release Keystore Generator ==="
echo "Target keystore path: $KEYSTORE_PATH"
echo "Target properties:    $KEY_PROPERTIES_PATH"
echo ""

if [ -f "$KEYSTORE_PATH" ]; then
  echo "Keystore already exists at: $KEYSTORE_PATH"
  read -rp "Do you want to overwrite it? (y/N): " OVERWRITE
  if [[ ! "$OVERWRITE" =~ ^[Yy]$ ]]; then
    echo "Aborted without overwriting existing keystore."
    exit 0
  fi
  rm -f "$KEYSTORE_PATH"
fi

# Generate strong random password if not provided
read -rsp "Enter keystore password (press enter to auto-generate a secure password): " INPUT_PASSWORD
echo ""

if [ -z "$INPUT_PASSWORD" ]; then
  STORE_PASSWORD=$(openssl rand -base64 18 | tr -dc 'a-zA-Z0-9' | head -c 20)
  echo "Generated secure password: $STORE_PASSWORD"
else
  STORE_PASSWORD="$INPUT_PASSWORD"
fi

KEY_PASSWORD="$STORE_PASSWORD"

echo "Generating keystore with keytool..."
keytool -genkeypair \
  -v \
  -keystore "$KEYSTORE_PATH" \
  -alias "$ALIAS" \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000 \
  -storepass "$STORE_PASSWORD" \
  -keypass "$KEY_PASSWORD" \
  -dname "CN=Sudo Lift Upload, OU=Mobile, O=Sudo Lift, L=Unknown, ST=Unknown, C=US"

echo "Keystore created successfully at: $KEYSTORE_PATH"

printf 'storePassword=%s\nkeyPassword=%s\nkeyAlias=%s\nstoreFile=upload-keystore.jks\n' \
  "$STORE_PASSWORD" "$KEY_PASSWORD" "$ALIAS" > "$KEY_PROPERTIES_PATH"
chmod 600 "$KEY_PROPERTIES_PATH"
echo "Wrote signing configuration to: $KEY_PROPERTIES_PATH"

KEYSTORE_BASE64=$(base64 -i "$KEYSTORE_PATH" | tr -d '\r\n ')

echo ""
echo "=== GitHub Repository Secrets Configuration ==="
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  REPO_NAME=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null || echo "seanr89/sudo-lift")
  echo "GitHub CLI detected and authenticated."
  read -rp "Automatically set secrets for $REPO_NAME? (Y/n): " SET_GH_SECRETS
  if [[ ! "$SET_GH_SECRETS" =~ ^[Nn]$ ]]; then
    echo "Setting repository secrets via gh CLI..."
    echo "$KEYSTORE_BASE64" | gh secret set ANDROID_KEYSTORE_BASE64 -R "$REPO_NAME"
    echo "$ALIAS" | gh secret set ANDROID_KEY_ALIAS -R "$REPO_NAME"
    echo "$STORE_PASSWORD" | gh secret set ANDROID_KEYSTORE_PASSWORD -R "$REPO_NAME"
    echo "$KEY_PASSWORD" | gh secret set ANDROID_KEY_PASSWORD -R "$REPO_NAME"
    echo "All four Android release keystore secrets configured in $REPO_NAME!"
  fi
else
  echo "GitHub CLI not found or not authenticated. Configure these secrets manually in:"
  echo "GitHub > Settings > Secrets and variables > Actions:"
  echo ""
  echo "  ANDROID_KEY_ALIAS: $ALIAS"
  echo "  ANDROID_KEYSTORE_PASSWORD: $STORE_PASSWORD"
  echo "  ANDROID_KEY_PASSWORD: $KEY_PASSWORD"
  echo "  ANDROID_KEYSTORE_BASE64: [$(echo "$KEYSTORE_BASE64" | cut -c 1-20)...]"
fi

echo ""
echo "=== IMPORTANT BACKUP NOTICE ==="
echo "Keep an offline backup of '$KEYSTORE_PATH' and the password in a password manager."
echo "Google Play requires all future updates to be signed with this upload key."
echo "=============================================="
