#!/usr/bin/env bash
set -euo pipefail

# Resolves Sudo Lift application version metadata from pubspec.yaml, git
# tags/SHA, CI environment, and optional explicit CLI overrides.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

PUBSPEC_PATH="$REPO_ROOT/pubspec.yaml"
VERSION_OVERRIDE="${VERSION_OVERRIDE:-}"
BUILD_NUMBER_OVERRIDE="${BUILD_NUMBER:-}"
GIT_TAG_OVERRIDE="${GIT_TAG:-}"
GIT_SHA_OVERRIDE="${GIT_SHA:-}"
FORMAT="env"
FIELD=""

usage() {
  cat <<'EOF'
Usage: resolve_version.sh [options]

Options:
  --pubspec <path>       Path to pubspec.yaml (default: pubspec.yaml)
  --version <ver>        Explicit semantic version override (e.g. 1.2.0 or v1.2.0)
  --build-number <num>   Explicit integer build number override
  --git-tag <tag>        Explicit git tag override
  --git-sha <sha>        Explicit git short SHA override
  --format <env|github>  Output format (default: env)
  --field <name>         Print a single resolved field (PUBSPEC_VERSION, BUILD_NAME, BUILD_NUMBER, GIT_TAG, GIT_SHA)
  -h, --help             Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --pubspec)
      PUBSPEC_PATH="${2:?Missing value for --pubspec}"
      shift 2
      ;;
    --version)
      VERSION_OVERRIDE="${2:-}"
      shift 2
      ;;
    --build-number)
      BUILD_NUMBER_OVERRIDE="${2:-}"
      shift 2
      ;;
    --git-tag)
      GIT_TAG_OVERRIDE="${2:-}"
      shift 2
      ;;
    --git-sha)
      GIT_SHA_OVERRIDE="${2:-}"
      shift 2
      ;;
    --format)
      FORMAT="${2:?Missing value for --format}"
      shift 2
      ;;
    --field)
      FIELD="${2:?Missing value for --field}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ "$FORMAT" != "env" ] && [ "$FORMAT" != "github" ]; then
  echo "Invalid --format '$FORMAT'. Expected 'env' or 'github'." >&2
  exit 1
fi

if [ ! -f "$PUBSPEC_PATH" ]; then
  echo "pubspec.yaml not found at: $PUBSPEC_PATH" >&2
  exit 1
fi

strip_leading_v() {
  local raw="$1"
  raw="${raw#v}"
  raw="${raw#V}"
  printf '%s' "$raw"
}

SEMVER_REGEX='^[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.+-]+)?$'
TAGGED_SEMVER_REGEX='^[vV]?[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.+-]+)?$'

RAW_PUBSPEC_VERSION="$(sed -nE 's/^version:[[:space:]]*([^[:space:]#]+).*$/\1/p' "$PUBSPEC_PATH" | head -n 1)"
PUBSPEC_VERSION="${RAW_PUBSPEC_VERSION%%+*}"
if [ -z "$PUBSPEC_VERSION" ]; then
  PUBSPEC_VERSION="1.0.0"
fi

if [[ "$RAW_PUBSPEC_VERSION" == *"+"* ]]; then
  PUBSPEC_BUILD_NUMBER="${RAW_PUBSPEC_VERSION#*+}"
else
  PUBSPEC_BUILD_NUMBER="1"
fi

PUBSPEC_MAJOR_MINOR="$(printf '%s' "$PUBSPEC_VERSION" | sed -nE 's/^([0-9]+\.[0-9]+)\..*$/\1/p')"
if [ -z "$PUBSPEC_MAJOR_MINOR" ]; then
  PUBSPEC_MAJOR_MINOR="1.0"
fi

RESOLVED_BUILD_NUMBER="$BUILD_NUMBER_OVERRIDE"
if [ -z "$RESOLVED_BUILD_NUMBER" ]; then
  RESOLVED_BUILD_NUMBER="$(git -C "$REPO_ROOT" rev-list --count HEAD 2>/dev/null || true)"
fi
if [ -z "$RESOLVED_BUILD_NUMBER" ]; then
  RESOLVED_BUILD_NUMBER="$PUBSPEC_BUILD_NUMBER"
fi
if [ -z "$RESOLVED_BUILD_NUMBER" ]; then
  RESOLVED_BUILD_NUMBER="1"
fi
if [[ ! "$RESOLVED_BUILD_NUMBER" =~ ^[0-9]+$ ]] || [ "$RESOLVED_BUILD_NUMBER" -lt 1 ]; then
  echo "Invalid build number '$RESOLVED_BUILD_NUMBER'. Expected a positive integer." >&2
  exit 1
fi

RESOLVED_GIT_TAG="$GIT_TAG_OVERRIDE"
if [ -z "$RESOLVED_GIT_TAG" ] && [ "${GITHUB_REF_TYPE:-}" = "tag" ] && [ -n "${GITHUB_REF_NAME:-}" ]; then
  RESOLVED_GIT_TAG="$GITHUB_REF_NAME"
fi
if [ -z "$RESOLVED_GIT_TAG" ]; then
  RESOLVED_GIT_TAG="$(git -C "$REPO_ROOT" describe --tags --exact-match 2>/dev/null || true)"
fi

RESOLVED_GIT_SHA="$GIT_SHA_OVERRIDE"
if [ -z "$RESOLVED_GIT_SHA" ]; then
  RESOLVED_GIT_SHA="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || true)"
fi

RESOLVED_BUILD_NAME=""
if [ -n "$VERSION_OVERRIDE" ]; then
  CANDIDATE_VERSION="$(strip_leading_v "$VERSION_OVERRIDE")"
  if [[ ! "$CANDIDATE_VERSION" =~ $SEMVER_REGEX ]]; then
    echo "Invalid semantic version '$VERSION_OVERRIDE'. Expected format like 1.2.0 or v1.2.0." >&2
    exit 1
  fi
  RESOLVED_BUILD_NAME="$CANDIDATE_VERSION"
elif [ -n "$RESOLVED_GIT_TAG" ] && [[ "$RESOLVED_GIT_TAG" =~ $TAGGED_SEMVER_REGEX ]]; then
  RESOLVED_BUILD_NAME="$(strip_leading_v "$RESOLVED_GIT_TAG")"
else
  RESOLVED_BUILD_NAME="${PUBSPEC_MAJOR_MINOR}.${RESOLVED_BUILD_NUMBER}"
fi

if [ -n "$FIELD" ]; then
  case "$FIELD" in
    PUBSPEC_VERSION|pubspec_version)
      printf '%s\n' "$PUBSPEC_VERSION"
      ;;
    BUILD_NAME|build_name)
      printf '%s\n' "$RESOLVED_BUILD_NAME"
      ;;
    BUILD_NUMBER|build_number)
      printf '%s\n' "$RESOLVED_BUILD_NUMBER"
      ;;
    GIT_TAG|git_tag)
      printf '%s\n' "$RESOLVED_GIT_TAG"
      ;;
    GIT_SHA|git_sha)
      printf '%s\n' "$RESOLVED_GIT_SHA"
      ;;
    *)
      echo "Unknown field: $FIELD" >&2
      exit 1
      ;;
  esac
  exit 0
fi

if [ "$FORMAT" = "github" ]; then
  printf 'pubspec_version=%s\n' "$PUBSPEC_VERSION"
  printf 'build_name=%s\n' "$RESOLVED_BUILD_NAME"
  printf 'build_number=%s\n' "$RESOLVED_BUILD_NUMBER"
  printf 'git_tag=%s\n' "$RESOLVED_GIT_TAG"
  printf 'git_sha=%s\n' "$RESOLVED_GIT_SHA"
else
  printf 'PUBSPEC_VERSION=%s\n' "$PUBSPEC_VERSION"
  printf 'BUILD_NAME=%s\n' "$RESOLVED_BUILD_NAME"
  printf 'BUILD_NUMBER=%s\n' "$RESOLVED_BUILD_NUMBER"
  printf 'GIT_TAG=%s\n' "$RESOLVED_GIT_TAG"
  printf 'GIT_SHA=%s\n' "$RESOLVED_GIT_SHA"
fi
