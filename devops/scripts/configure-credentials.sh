#!/bin/bash
# Source this script to configure authentication credentials for
# pushing to the pantheon-upstreams/drupal-composer-managed repository (& etc.)
#
# API_TOKEN_GITHUB must hold a GitHub App installation token, minted by
# pantheon-systems/action-generate-github-app-token in the calling workflow.
# Installation tokens expire after one hour.

# The gh cli reads GITHUB_TOKEN, but GitHub disallows that as a secret name, so
# the token arrives as API_TOKEN_GITHUB.
unset GITHUB_TOKEN
export GITHUB_TOKEN=$API_TOKEN_GITHUB

# Exported so the credential helper subshell below can read it.
export API_TOKEN_GITHUB

# Supply credentials to git from the environment rather than writing them to
# ~/.git-credentials or embedding them in remote URLs, both flagged in the
# APPSEC-1218 review.
#
# x-access-token is the documented git-over-HTTPS username for an installation
# token, which has no associated user.
git config --global --unset-all credential.helper || true
# Single quotes are deliberate: git stores the helper body verbatim and expands
# it at request time, not when this script runs.
# shellcheck disable=SC2016
git config --global credential.helper \
  '!f() { test "$1" = get && printf "username=x-access-token\npassword=%s\n" "${API_TOKEN_GITHUB}"; }; f'

echo "Authenticating as the drupal-composer-managed GitHub App installation."

# Drop the credentials actions/checkout configured for this repository: they
# authenticate as GITHUB_TOKEN, which cannot reach pantheon-upstreams, and they
# take precedence over the helper above. See:
# https://github.com/pantheon-systems/drupal-composer-managed/pull/44
#
# actions/checkout may store credentials in either location. Clear both;
# a missing one just exits 5, which won't abort this under `set -e`.
echo "Unsetting Git http headers"
git config --unset-all http.https://github.com/.extraheader || true

echo "Removing checkout credential includes"
git config --local --name-only --get-regexp '^includeif\.gitdir:.*\.path$' 2>/dev/null \
  | while read -r key; do
      git config --local --unset-all "$key" || true
    done
