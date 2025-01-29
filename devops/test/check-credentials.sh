#!/bin/bash

# This script ensures that we can modify the target repository
# and also tests to see whether we can update tags (e.g. the
# release pointer) in the source repository

if [ -z "${GITHUB_REF:-}" ]; then
	echo "This script is only intended for use in a Github workflow"
	exit 1
fi

git config --global user.email "bot@getpantheon.com"
git config --global user.name "Pantheon Automation"

set -euo pipefail

# We must un-shallow the repository first
if ! git show-ref --verify refs/heads/default 2>/dev/null; then
  (
    git fetch origin default:refs/remotes/origin/default
    git checkout -b default origin/default
    git checkout -
  )
fi
if [[ -s .git/shallow ]]; then
  git fetch --unshallow
fi

echo 'Testing to see if we can update a tag on this repository.'
git tag -f -m 'Test tag to confirm repository access' test-pointer HEAD
git push -f origin test-pointer
git push --delete origin test-pointer

ORIGINAL_GITHUB_TOKEN="$GITHUB_TOKEN"
ORIGINAL_HEADERS="$(git config --global http.https://github.com/.extraheader)"
ORIGINAL_HELPER="$(git config --global credential.helper)"

unset GITHUB_TOKEN
export GITHUB_TOKEN="$API_TOKEN_GITHUB"

# Fetch user information using the GitHub API
user_info=$(gh api -H "Authorization: token $API_TOKEN_GITHUB" /user)

# Extract name and login
user_name=$(echo "$user_info" | jq -r '.name')
user_login=$(echo "$user_info" | jq -r '.login')

echo "Logged in as $user_name ($user_login) using the credentials from the \"API_TOKEN_GITHUB\" environment variable."

# Use the login in the URL
export UPSTREAM_REPO_REMOTE_URL="https://${user_login}:${API_TOKEN_GITHUB}@github.com/pantheon-upstreams/drupal-composer-managed.git"

# Explicitly log in as the Pantheon Upstream user, rather than using the github-actions[bot].
echo "Storing credentials for $user_login in ~/.git-credentials"
git config --global credential.helper store
echo "https://${user_login}:${API_TOKEN_GITHUB}@github.com" > ~/.git-credentials

# Explicitly unset the Git http headers. Pushing without unsetting the default headers causes authentication to fail. See: https://github.com/pantheon-systems/drupal-composer-managed/pull/44
echo "Git http headers config:"
git config http.https://github.com/.extraheader

echo "Unsetting Git http headers"
git config --unset-all http.https://github.com/.extraheader

if git remote | grep -q public; then
  git remote remove public;
fi
git remote add public "$UPSTREAM_REPO_REMOTE_URL"

(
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

# Restore config
unset GITHUB_TOKEN
export GITHUB_TOKEN="$ORIGINAL_GITHUB_TOKEN"
git config http.https://github.com/.extraheader "$ORIGINAL_HEADERS"
git config credential.helper "$ORIGINAL_HELPER"

echo 'Testing to see if we can STILL update a tag on this repository.'
git tag -f -m 'Test tag to confirm repository access' test-pointer HEAD
git push -f origin test-pointer
git push --delete origin test-pointer

git config --global --unset user.email
git config --global --unset user.name
git remote remove public
