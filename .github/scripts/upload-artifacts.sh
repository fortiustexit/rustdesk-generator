#!/bin/bash
set -euo pipefail

# Upload build artifacts to the console backend.
# Usage: upload-artifacts.sh <backend-url> <build-token> <artifact-dir>
# Arguments:
#   backend-url:  Backend URL (base path for upload endpoint)
#   build-token: Token authenticating the upload request
#   artifact-dir: Directory containing build artifacts to upload

BACKEND_URL="${1:?backend-url required}"
BUILD_TOKEN="${2:?build-token required}"
ARTIFACT_DIR="${3:?artifact-dir required}"

# Name the files after the custom client's app-name, when one is set.
# The config is base64(64-byte signature + JSON).
APP_NAME=""
for cfg in ./custom-config/custom.txt ./custom-config/databk.txt; do
  [ -f "$cfg" ] || continue
  APP_NAME=$(python3 -c "import base64,json,re,sys; n=json.loads(base64.b64decode(sys.stdin.read())[64:]).get('app-name') or ''; sys.stdout.write(re.sub(r'[^A-Za-z0-9_-]', '', n))" < "$cfg") || APP_NAME=""
  break
done

# The Android signing action works inside the artifact directory: it leaves its
# keystore (the private key!) and the unsigned copies next to the signed APK.
# Never upload the keystore, and ship only the signed APK under the usual name.
rm -f "$ARTIFACT_DIR"/*.jks "$ARTIFACT_DIR"/*.idsig
for signed in "$ARTIFACT_DIR"/*-signed.apk; do
  [ -f "$signed" ] || continue
  base="${signed%-signed.apk}"
  rm -f "${base}-aligned.apk"
  mv -f "$signed" "${base}.apk"
done

FILES_ARGS=()
for f in "$ARTIFACT_DIR"/*; do
  [ -f "$f" ] || continue
  name=$(basename "$f")
  if [ -n "$APP_NAME" ]; then
    name="${name/#rustdesk-/${APP_NAME}-}"
  fi
  echo "Uploading $(basename "$f") as ${name}"
  FILES_ARGS+=(-F "files=@$f;filename=${name}")
done

if [ "${#FILES_ARGS[@]}" -eq 0 ]; then
  echo "No artifact files found in $ARTIFACT_DIR"
  exit 0
fi

curl -fsS -X POST "${BACKEND_URL}/upload" \
  -H "X-Build-Token: ${BUILD_TOKEN}" \
  "${FILES_ARGS[@]}"