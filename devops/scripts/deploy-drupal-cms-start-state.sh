#!/bin/bash

# This script is pretty tailored to assuming it's running a fresh git clone.

# The GITHUB_TOKEN is required for gh cli to work. In this case, we're just setting it to the previously set API_TOKEN_GITHUB secret, since GitHub won't actually let us use GITHUB_TOKEN as a secret.
unset GITHUB_TOKEN
export GITHUB_TOKEN=$API_TOKEN_GITHUB

# Check github authentication; ignore status code 1 returned from this command
ssh -T git@github.com

# Fetch user information using the GitHub API
user_info=$(gh api -H "Authorization: token $API_TOKEN_GITHUB" /user)

# Extract name and login
user_name=$(echo "$user_info" | jq -r '.name')
user_login=$(echo "$user_info" | jq -r '.login')

echo "Logged in as $user_name ($user_login) using the credentials from the \"API_TOKEN_GITHUB\" environment variable."

# Use the login in the URL
export UPSTREAM_REPO_REMOTE_URL="${2:-https://${user_login}:${API_TOKEN_GITHUB}@github.com/pantheon-upstreams/drupal-composer-managed.git}"
export DRUPAL_CMS_REPO_REMOTE_URL="${1:-https://${user_login}:${API_TOKEN_GITHUB}@github.com/pantheon-upstreams/drupal-cms-composer-managed.git}"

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

# copy our two scripts so they are available to run after we change branches
cp devops/scripts/overlay_drupal_cms.php devops/scripts/apply_drupal11_composer_changes.php /tmp

# add the upstream repos as remotes, deleting first if they already exist to ensure up-to-date URLs - we need the 'public' upstream because d11 is based on it
if git remote | grep -q public; then
  git remote remove public;
fi
git remote add public "$UPSTREAM_REPO_REMOTE_URL"
git fetch public

if git remote | grep -q drupal-cms-start; then
  git remote remove drupal-cms-start;
fi
git remote add drupal-cms-start "$DRUPAL_CMS_REPO_REMOTE_URL"
git fetch drupal-cms-start

# Dry run the git push before we do it for real.
echo "Attempting a dry run of git push to drupal-cms-start to make sure we have access..."
git config push.default current
git push drupal-cms-start --force --dry-run

echo "Returned from access check"

# the Drupal CMS 'start state' upstream uses pantheon-upstreams/drupal-11-composer-managed as a starting point
git checkout -B public --track public/main

# but let's create a new branch to work on
git checkout -B drupal-cms

echo "Apply Drupal 11 composer changes"

# run a php script to update to the drupal 11 start state
# put ^11 in the relevant places in composer.json
php /tmp/apply_drupal11_composer_changes.php

echo "Overlay Drupal CMS"

# run a php script to update to the Drupal CMS start state
php /tmp/overlay_drupal_cms.php

# add profiles directory, which did not exist before
git add web/profiles

echo "Apply pre-update changes"

# First, apply transformations coded into our pre-update-cmd script,
# which also adds the post-update-cmd script.
composer run-script pre-update-cmd

# Next, we run a full 'composer update', so that the post-update
# command can run with all dependencies loaded.
composer update

# TEMPORARY: Eventually, this step will be part of the post-update-cmd script. 
# Doing it twice is innocuous, though, so removing the line below once it is
# no longer necessary is nice, but will not cause problems if omitted.
php -r 'include "vendor/autoload.php"; \Pantheon\Integrations\Utils::useSettingsFromVendor("web/sites/default"); 
Pantheon\Integrations\Utils::removePantheonScaffolding("composer.json");'

# Set up user name and email if running under automation
if [ -n "${CI+x}" ] ; then
  git config user.email "bot@getpantheon.com"
  git config user.name "Pantheon Automation"
fi

# commit changes to any tracked file that changed,
# and any untracked file or files we explicitly add.
git add recipes
git commit -am "Create new sites with Drupal CMS" --author='Pantheon Automation <bot@getpantheon.com>'

# We need to rewrite history on the Drupal CMS upstream to keep the commit SHAs the same,
# so that newly created sites don't see the diverged commits from the D9 upstream as
# updates it needs to apply
git push --force drupal-cms-start drupal-cms:main

# Delete the credentials file.
if [ -n "${CI+x}" ] ; then
  rm ~/.git-credentials
  git config --unset user.email
  git config --unset user.name
fi
