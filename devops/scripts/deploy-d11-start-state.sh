#!/bin/bash

# This script is pretty tailored to assuming it's running a fresh git clone.

# Configure GitHub App credentials for the pushes below.
. devops/scripts/configure-credentials.sh

export UPSTREAM_REPO_REMOTE_URL="${2:-https://github.com/pantheon-upstreams/drupal-composer-managed.git}"
export DRUPAL_11_REPO_REMOTE_URL="${1:-https://github.com/pantheon-upstreams/drupal-11-composer-managed.git}"

# Fail fast on any future errors.
set -euo pipefail

## I don't think we need to check out $CIRCLE_BRANCH ?
# git checkout "${CIRCLE_BRANCH}"

# copy our script so it's available to run after we change branches
cp devops/scripts/apply_drupal11_composer_changes.php /tmp

# add the upstream repos as remotes, deleting first if they already exist to ensure up-to-date URLs - we need the 'public' upstream because d11 is based on it
if git remote | grep -q public; then
  git remote remove public;
fi
git remote add public "$UPSTREAM_REPO_REMOTE_URL"
git fetch public

if git remote | grep -q drupal-11-start; then
  git remote remove drupal-11-start;
fi
git remote add drupal-11-start "$DRUPAL_11_REPO_REMOTE_URL"
git fetch drupal-11-start

# Dry run the git push before we do it for real.
echo "Attempting a dry run of git push to drupal-11-start to make sure we have access..."
git config push.default current
git push drupal-11-start --dry-run 

# the D11 'start state' upstream uses pantheon-upstreams/drupal-composer-managed as a starting point
# delete branch if it exists already to ensure branch is clean
if git branch | grep -q public; then
  git branch -D public;
fi
git checkout -b public --track public/main

# but let's create a new branch to work on
if git branch | grep -q drupal-11; then
  git branch -D drupal-11;
fi
git checkout -b drupal-11

# run a php script to update to the drupal 11 start state
# put ^11 in the relevant places in composer.json
php /tmp/apply_drupal11_composer_changes.php

# apply transformations coded into our pre-update-cmd script
composer run-script pre-update-cmd

git config user.email "bot@getpantheon.com"
git config user.name "Pantheon Automation"

# commit changes to any tracked file that changed,
# and any untracked file or files we explicitly add.
git add recipes
git commit -am "Create new sites with Drupal 11" --author='Pantheon Automation <bot@getpantheon.com>'

# We need to rewrite history on the D11 upstream to keep the commit SHAs the same,
# so that newly created sites don't see the diverged commits from the D9 upstream as
# updates it needs to apply
git push --force drupal-11-start drupal-11:main

git config --unset user.email
git config --unset user.name
