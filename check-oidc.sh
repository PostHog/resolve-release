#!/usr/bin/env bash
# Runs before hog is installed, so a job that can't log in or read the release downloads nothing.
set -euo pipefail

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

if ! command -v jq >/dev/null 2>&1; then
    echo "::error title=jq not found::This action needs jq to read the release. Install jq on the runner. GitHub-hosted runners include it."
    exit 1
fi

echo "available=true" >>"$GITHUB_OUTPUT"
