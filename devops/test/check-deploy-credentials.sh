#!/bin/bash

# This script ensures that we can modify the repository that
# is the target of the deploy-public-upstream job, which is
# to say, pantheon-upstreams/drupal-composer-managed. This
# test is done on every PR, so that we know in advance of doing
# a deploy that our credentials are valid.

if [ -z "${GITHUB_REF:-}" ]; then
	echo "This script is only intended for use in a Github workflow"
	exit 1
fi

git config --global user.email "bot@getpantheon.com"
git config --global user.name "Pantheon Automation"

set -euo pipefail

. devops/scripts/configure-credentials.sh

# Use the login in the URL
export UPSTREAM_REPO_REMOTE_URL="https://${user_login}:${API_TOKEN_GITHUB}@github.com/pantheon-upstreams/drupal-composer-managed.git"

if git remote | grep -q public; then
  git remote remove public;
fi
git remote add public "$UPSTREAM_REPO_REMOTE_URL"

(
	# We clone a copy of the pantheon-upstreams/drupal-composer-managed 
	# because we need to push a branch that does not have any of the 
	# .github/workflows from pantheon-systems/drupal-composer-managed,
	# because we don't have (or need) permissions to affect workflows
	# with these credentials.
	git clone "$UPSTREAM_REPO_REMOTE_URL" /tmp/upstreams-drupal-composer-managed
	cd /tmp/upstreams-drupal-composer-managed

	echo 'Creating a test branch to check our credentials access'
	git checkout -B test-branch

	echo 'Creating a test tag to check our credentials access'
	git tag -f -m 'Test tag to confirm repository access' test-pointer HEAD

	echo 'Testing to see if we can update a tag on pantheon-upstreams/drupal-composer-managed'
	git push -f origin test-branch
	git push -f origin test-pointer
	git push --delete origin test-pointer
	git push --delete origin test-branch
)

# Delete the credentials file.
rm ~/.git-credentials

git config --global --unset user.email
git config --global --unset user.name
git remote remove public
