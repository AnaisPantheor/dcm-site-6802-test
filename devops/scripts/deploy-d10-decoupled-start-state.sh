#!/bin/bash

# This script is pretty tailored to assuming it's running a fresh git clone.

# The GITHUB_TOKEN is required for gh cli to work. In this case, we're just setting it to the previously set API_TOKEN_GITHUB secret, since GitHub won't actually let us use GITHUB_TOKEN as a secret.
unset GITHUB_TOKEN
export GITHUB_TOKEN=$API_TOKEN_GITHUB

# Check github authentication; ignore status code 1 returned from this command
ssh -T git@github.com

# Fetch user information using the GitHub API
user_info=$(gh api /user)

# Extract name and login
user_name=$(echo "$user_info" | jq -r '.name')
user_login=$(echo "$user_info" | jq -r '.login')

echo "Logged in as $user_name ($user_login) using the \"Drupal Composer Managed\" legacy, non-expiring token."

# Use the login in the URL
export UPSTREAM_REPO_REMOTE_URL="${2:-https://${user_login}:${API_TOKEN_GITHUB}@github.com/pantheon-upstreams/drupal-composer-managed.git}"
export DRUPAL_10_REPO_REMOTE_URL="${1:-https://${user_login}:${API_TOKEN_GITHUB}@github.com/pantheon-upstreams/decoupled-drupal-10-composer-managed.git}"

# Explicitly log in as the Pantheon Upstream user, rather than using the github-actions[bot].
echo "Storing credentials for $user_login in ~/.git-credentials"
git config --global credential.helper store
echo "https://${user_login}:${API_TOKEN_GITHUB}@github.com" > ~/.git-credentials

# Explicitly unset the Git http headers. Pushing without unsetting the default headers causes authentication to fail. See: https://github.com/pantheon-systems/drupal-composer-managed/pull/44
echo "Unsetting Git http headers"
git config --unset-all http.https://github.com/.extraheader

# Fail fast on any future errors.
set -euo pipefail

## I don't think we need to check out $CIRCLE_BRANCH ?
# git checkout "${CIRCLE_BRANCH}"

# copy our script, so it's available to run after we change branches
cp devops/scripts/apply_drupal10_composer_changes.php /tmp
cp devops/scripts/decoupledpatch.sh /tmp/decoupledpatch.sh
cp devops/files/decoupledREADME.md /tmp/decoupledREADME.md

# add the upstream repos as remotes, deleting first if they already exist to ensure up-to-date URLs - we need the 'public' upstream because d10 is based on it
if git remote | grep -q public; then
  git remote remove public;
fi
git remote add public "$UPSTREAM_REPO_REMOTE_URL"
git fetch public

if git remote | grep -q drupal-10-start; then
  git remote remove drupal-10-start;
fi
git remote add drupal-10-start "$DRUPAL_10_REPO_REMOTE_URL"
git fetch drupal-10-start

# Dry run the git push before we do it for real.
echo "Attempting a dry run of git push to drupal-10-start to make sure we have access..."
git config push.default current
git push drupal-10-start --dry-run 

# the D10 'start state' upstream uses pantheon-upstreams/drupal-composer-managed as a starting point
# delete branch if it exists already to ensure branch is clean
if git branch | grep -q public; then
  git branch -D public;
fi
git checkout -b public --track public/main

# but let's create a new branch to work on
if git branch | grep -q drupal-10; then
  git branch -D drupal-10;
fi
git checkout -b drupal-10

# run a php script to update to the drupal 10 start state
# put ^10 in the relevant places in composer.json
php /tmp/apply_drupal10_composer_changes.php

# apply transformations coded into our pre-update-cmd script
composer run-script pre-update-cmd

echo "Executing decoupledpatch.sh"
# shellcheck disable=SC1091
. /tmp/decoupledpatch.sh "^2.0"

echo "Copying README to docroot."
cp /tmp/decoupledREADME.md ./README.md

git config user.email "bot@getpantheon.com"
git config user.name "Pantheon Automation"

# commit changes to any tracked file that changed,
# and any untracked file or files we explicitly add.
git add recipes
git commit -am "Create new sites with Drupal 10" --author='Pantheon Automation <bot@getpantheon.com>'

# We need to rewrite history on the D10 upstream to keep the commit SHAs the same,
# so that newly created sites don't see the diverged commits from the D9 upstream as
# updates it needs to apply
git push --force drupal-10-start drupal-10:main

# Delete the credentials file.
rm ~/.git-credentials
git config --unset user.email
git config --unset user.name
