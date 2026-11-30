#!/usr/bin/env bash
set -euo pipefail

# `resolve.sh check-oidc` runs before hog is installed, so a job that can't log in downloads nothing.
if [ "${1:-}" = check-oidc ]; then
    # hog trades the job's OIDC token for a PostHog token, which needs `permissions: id-token: write`.
    # Pull requests from forks never get one, so they pass with empty outputs. Any other job without a
    # token is missing the permission, and fails so the missing release doesn't go unnoticed.
    if [ -z "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ] || [ -z "${ACTIONS_ID_TOKEN_REQUEST_TOKEN:-}" ]; then
        if [ "${FORK_PULL_REQUEST:-}" = true ]; then
            echo "::warning title=No PostHog release::Pull requests from forks get no OIDC token, so no release was resolved and every output is empty."
            exit 0
        fi
        echo "::error title=No OIDC token::The job has no OIDC token. Add \`permissions: id-token: write\` to the job, and run \`hog ci setup\` once so PostHog trusts this repository."
        exit 1
    fi
    echo "available=true" >>"$GITHUB_OUTPUT"
    exit 0
fi

if ! command -v jq >/dev/null 2>&1; then
    echo "::error title=jq not found::This action needs jq to read the release. Install jq on the runner. GitHub-hosted runners include it."
    exit 1
fi

if [ -n "${INPUT_PROJECT_ID:-}" ]; then
    export HOG_PROJECT_ID="$INPUT_PROJECT_ID"
fi
if [ -n "${INPUT_HOST:-}" ]; then
    export HOG_HOST="$INPUT_HOST"
fi

args=(error-tracking release -o json)
if [ -n "${INPUT_RELEASE_NAME:-}" ]; then
    args+=(--release-name "$INPUT_RELEASE_NAME")
fi
if [ -n "${INPUT_RELEASE_VERSION:-}" ]; then
    args+=(--release-version "$INPUT_RELEASE_VERSION")
fi
if [ -n "${INPUT_BUILD:-}" ]; then
    args+=(--build "$INPUT_BUILD")
fi

release="$("$HOG" "${args[@]}")"

# hog prints null when neither the inputs nor the git metadata name a release.
if [ -z "$release" ] || [ "$release" = null ]; then
    echo "::warning title=No PostHog release::hog could not name a release. Set the release-name and release-version inputs."
    exit 0
fi

# Multiline syntax, so a newline in a release name or version can't add an output of its own.
output() {
    local delimiter
    delimiter="EOF_$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
    printf '%s<<%s\n%s\n%s\n' "$1" "$delimiter" "$2" "$delimiter" >>"$GITHUB_OUTPUT"
}
output release-id "$(jq -r '.id' <<<"$release")"
output release-name "$(jq -r '.project' <<<"$release")"
output release-version "$(jq -r '.version' <<<"$release")"
output release "$(jq -c '.' <<<"$release")"

echo "Resolved release $(jq -r '"\(.project)@\(.version) with id \(.id)"' <<<"$release")"
