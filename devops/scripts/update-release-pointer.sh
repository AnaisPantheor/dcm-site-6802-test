#!/bin/bash

# This script runs after deploy-public-upstream.sh deploys all
# deployable commits between the release-pointer and HEAD to
# pantheon-upstreams/drupal-composer-managed. It is the
# responsibility of this script to update the release-pointer
# to the current HEAD commit, so that the next deploy will
# consider only the new incremental commits that happen after
# this deploy.

if [ -z "${GITHUB_REF:-}" ]; then
	echo "This script is only intended for use in a Github workflow"
	exit 1
fi

git config --global user.email "bot@getpantheon.com"
git config --global user.name "Pantheon Automation"

# Authenticate as the GitHub App rather than the GITHUB_TOKEN actions/checkout
# configured; the tag push below goes through the credential helper this sets up.
. devops/scripts/configure-credentials.sh

set -euo pipefail

# update the release-pointer
git tag -f -m 'Last commit set on upstream repo' release-pointer HEAD

# Push release-pointer
git push -f origin release-pointer
