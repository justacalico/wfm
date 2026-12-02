#!/usr/bin/env bash
set -euo pipefail

# Load per-project CI config (APP_NAME, APP_ID, GITHUB_REPO, GITLAB_PROJECT)
_CI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
[ -f "$_CI_DIR/ci.env" ] && . "$_CI_DIR/ci.env"

export PATH="$HOME/.local/bin:$PATH"

RELEASE_TAG="${RELEASE_TAG:-}"
GITHUB_RUN_ID="${GITHUB_RUN_ID:-}"
PROJECT_DIR="${CI_PROJECT_DIR:-$PWD}"

GITHUB_REPO="${GITHUB_REPO:?set GITHUB_REPO in scripts/ci.env}"

cd "$PROJECT_DIR"

# Determine which GitHub release to sync.
if [ -z "$RELEASE_TAG" ]; then
  RELEASE_TAG=$(gh release view -R "$GITHUB_REPO" --json tagName -q .tagName)
fi

echo "Syncing GitHub release: $RELEASE_TAG"

# Resolve the commit that the release tag points to on GitHub.
# The GitLab pipeline may run on main, but the actual release tag may be a
# different commit (e.g. a version bump), so we use the tag's target commit.
RELEASE_COMMIT=$(gh api "repos/$GITHUB_REPO/commits?sha=$RELEASE_TAG&per_page=1" -q '.[0].sha' 2>/dev/null || true)
if [ -z "$RELEASE_COMMIT" ]; then
  echo "Warning: could not resolve tag $RELEASE_TAG on GitHub, falling back to $CI_COMMIT_SHA" >&2
  RELEASE_COMMIT="$CI_COMMIT_SHA"
fi

# Download assets from the GitHub release.
rm -rf release-assets SHA256SUMS.txt
mkdir -p release-assets
sh "$_CI_DIR/retry.sh" 5 gh release download "$RELEASE_TAG" -R "$GITHUB_REPO" --dir release-assets --clobber

# Signed Android artifacts come from the android-build job in this same
# pipeline; `needs` downloads them into ./mobile automatically.
if [ -d mobile ]; then
  cp mobile/wfm-* release-assets/
fi
if [ -n "$RELEASE_TAG" ] && ! ls release-assets/wfm-*-android.apk >/dev/null 2>&1; then
  echo "Warning: no signed Android artifacts for $RELEASE_TAG" >&2
fi

# Fetch GitHub Actions job logs if a run ID was provided.
if [ -n "$GITHUB_RUN_ID" ]; then
  gh run view "$GITHUB_RUN_ID" -R "$GITHUB_REPO" --log > github-logs.txt 2>/dev/null || true
  if [ -s github-logs.txt ]; then
    cp github-logs.txt release-assets/
  fi
fi

# Generate checksums.
cd release-assets
sha256sum * > "$PROJECT_DIR/SHA256SUMS.txt"
cd "$PROJECT_DIR"
cp SHA256SUMS.txt release-assets/

ls -la release-assets/

# Remove any stale GitLab release, tag and generic package so the
# package-registry upload does not collide with existing assets and the release
# is recreated at the current commit.
glab release delete "$RELEASE_TAG" -R "$CI_PROJECT_PATH" -y 2>/dev/null || true
PKG_ID=$(glab api "projects/$CI_PROJECT_ID/packages?package_name=release-assets&package_version=$RELEASE_TAG" 2>/dev/null | jq -r '.[0].id // empty')
if [ -n "$PKG_ID" ] && [ "$PKG_ID" != "null" ]; then
  glab api --method DELETE "projects/$CI_PROJECT_ID/packages/$PKG_ID" 2>/dev/null || true
  LEFT="$PKG_ID"
  for _ in 1 2 3 4 5; do
    LEFT=$(glab api "projects/$CI_PROJECT_ID/packages?package_name=release-assets&package_version=$RELEASE_TAG" 2>/dev/null | jq -r '.[0].id // empty')
    if [ -z "$LEFT" ] || [ "$LEFT" = "null" ]; then
      break
    fi
    sleep 2
  done
  if [ -n "$LEFT" ] && [ "$LEFT" != "null" ]; then
    echo "Could not remove existing package $LEFT for $RELEASE_TAG" >&2
    exit 1
  fi
fi

# Move the release tag to the same commit as GitHub using an SSH deploy key.
# The CI job token cannot modify tags, but a deploy key with write access can.
if [ -n "${GITLAB_RELEASE_SSH_KEY:-}" ]; then
  git remote add gitlab-ssh "git@gitlab.com:${CI_PROJECT_PATH}.git" 2>/dev/null || true
  git tag -f "$RELEASE_TAG" "$RELEASE_COMMIT"
  sh "$_CI_DIR/retry.sh" 5 git push -f gitlab-ssh "$RELEASE_TAG"
fi

# Mirror to a GitLab release. The tag is kept the same as GitHub.
# glab in CI will use CI_JOB_TOKEN when GLAB_ENABLE_CI_AUTOLOGIN is set.
glab release create "$RELEASE_TAG" \
  --name "${APP_NAME:-$RELEASE_TAG} $RELEASE_TAG" \
  --notes "Mirrored from the GitHub release." \
  --ref "$RELEASE_COMMIT" \
  --use-package-registry \
  "$PROJECT_DIR/release-assets"/*

RELEASE_JSON=$(glab api "projects/$CI_PROJECT_ID/releases/$RELEASE_TAG")
RELEASE_NAME=$(printf '%s' "$RELEASE_JSON" | jq -r '.tag_name // empty')
RELEASE_LINKS=$(printf '%s' "$RELEASE_JSON" | jq -r '(.assets.links // []) | length')
if [ "$RELEASE_NAME" != "$RELEASE_TAG" ] || [ "${RELEASE_LINKS:-0}" -lt 1 ]; then
  echo "GitLab release $RELEASE_TAG is missing or has no assets" >&2
  exit 1
fi
echo "GitLab release $RELEASE_TAG confirmed ($RELEASE_LINKS assets)"

# Regenerate the AltStore source with the freshly released unsigned iOS IPA
# and commit it back to main so the source URL always serves current data.
IPA_FILE=$(ls release-assets/wfm-*-ios-unsigned.ipa 2>/dev/null | head -n1 || true)
if [ -n "$IPA_FILE" ] && [ -n "${GITLAB_TOKEN:-}" ]; then
  IPA_URL=$(glab api "projects/$CI_PROJECT_ID/releases/$RELEASE_TAG" \
    | jq -r '.assets.links[] | select(.name | test("ios-unsigned\\.ipa$")) | .direct_asset_url // .url' \
    | head -n1)
  IPA_SIZE=$(stat -c%s "$IPA_FILE")
  IPA_SHA=$(sha256sum "$IPA_FILE" | cut -d' ' -f1)
  IPA_VERSION="${RELEASE_TAG#v}"
  git remote set-url origin "https://oauth2:${GITLAB_TOKEN}@${CI_SERVER_HOST}/${CI_PROJECT_PATH}.git"
  sh "$_CI_DIR/retry.sh" 5 git fetch origin main
  git checkout -B main origin/main
  mkdir -p repos
  python3 - "$IPA_URL" "$IPA_SIZE" "$IPA_SHA" "$IPA_VERSION" <<'PY'
import json
import sys
from datetime import date

url, size, sha, version = sys.argv[1:5]
path = 'repos/altstore.json'
try:
    with open(path) as f:
        source = json.load(f)
except (OSError, json.JSONDecodeError):
    source = {'name': 'WFM', 'identifier': 'gitlab.httpanimations.wfm', 'apps': []}

apps = source.setdefault('apps', [])
app = next((a for a in apps if a.get('bundleIdentifier') == 'gitlab.httpanimations.wfm'), None)
if app is None:
    app = {
        'name': 'WFM',
        'bundleIdentifier': 'gitlab.httpanimations.wfm',
        'developerName': 'HttpAnimations',
        'iconURL': 'https://gitlab.com/HttpAnimations/wfm/-/raw/main/assets/icon_1024.png',
        'tintColor': '5468E8',
        'category': 'utilities',
        'appPermissions': {},
        'versions': [],
    }
    apps.append(app)

versions = [v for v in app.setdefault('versions', []) if v.get('version') != version]
versions.insert(0, {
    'version': version,
    'date': date.today().isoformat(),
    'downloadURL': url,
    'size': int(size),
    'sha256': sha,
})
app['versions'] = versions[:20]

with open(path, 'w') as f:
    json.dump(source, f, indent=2, ensure_ascii=False)
    f.write('\n')
PY
  git config user.name "GitLab CI"
  git config user.email "ci@gitlab.com"
  git add repos/altstore.json
  if ! git diff --cached --quiet; then
    git commit -m "chore(altstore): 更新 $RELEASE_TAG 应用源"
    git push -o ci.skip origin HEAD:main
  fi
fi
