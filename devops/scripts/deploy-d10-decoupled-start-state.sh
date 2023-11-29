#!/bin/bash

# This script is pretty tailored to assuming it's running a fresh git clone.

# The GITHUB_TOKEN is required for gh cli to work. In this case, we're just setting it to the previously set API_TOKEN_GITHUB secret, since GitHub won't actually let us use GITHUB_TOKEN as a secret.
export GITHUB_TOKEN=$API_TOKEN_GITHUB

# Check github authentication; ignore status code 1 returned from this command
ssh -T git@github.com

token_expiration="2024-11-18" # This is an arbitrary date in the future that corresponds to the API_TOKEN_GITHUB expiration date.
current_date=$(date +%Y-%m-%d)

# Calculate the time to token expiration so we can display a message.
if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS
    days_until_expiry=$(echo $(($(date -jf "%Y-%m-%d" "$token_expiration" +%s) - $(date +%s))) | awk '{print int($1/86400)}')
else
    # Linux and others
    days_until_expiry=$(( ( $(date -d "$token_expiration" +%s) - $(date -d "$current_date" +%s) ) / 86400 ))
fi

# Check whoami.
user=$(gh api /user | jq -r '"\(.name) (\(.login))"')
echo "Logged in as $user using the \"Drupal Composer Managed\" fine-grained personal access token."

if [[ $days_until_expiry -ge 30 ]]; then
    # Display a notice that says how many days are left on the token.
    echo "This token will expire in $days_until_expiry days."
elif [[ $days_until_expiry -le 0 ]]; then
    # Display an error if the token has already expired.
    echo "ERROR: This token has expired."
    exit 1
else
    # Display a notice that the token is going to expire within the month.
    echo "WARNING: This token will expire in $days_until_expiry days."
fi

# Display a reminder to add token rotation to the upcoming sprint.
if [[ $days_until_expiry -le 16 ]]; then
    echo "Please make a plan to rotate the token in the next sprint."
fi

export UPSTREAM_REPO_REMOTE_URL="https://pantheon-upstreams:$API_TOKEN_GITHUB@github.com/pantheon-upstreams/drupal-composer-managed.git"
export DRUPAL_10_REPO_REMOTE_URL="https://pantheon-upstreams:$API_TOKEN_GITHUB@github.com/pantheon-upstreams/decoupled-drupal-10-composer-managed.git"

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
. /tmp/decoupledpatch.sh "^2.0"

echo "Copying README to docroot."
cp /tmp/decoupledREADME.md ./README.md

git config user.email "bot@getpantheon.com"
git config user.name "Pantheon Automation"

# commit the changes
git commit -am "Create new sites with Drupal 10"

# We need to rewrite history on the D10 upstream to keep the commit SHAs the same,
# so that newly created sites don't see the diverged commits from the D9 upstream as
# updates it needs to apply
git push --force drupal-10-start drupal-10:main

git config --unset user.email
git config --unset user.name
