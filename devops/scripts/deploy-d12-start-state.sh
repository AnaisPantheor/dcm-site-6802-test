#!/bin/bash

# This script is pretty tailored to assuming it's running a fresh git clone.

# Configure GitHub App credentials for the pushes below.
. devops/scripts/configure-credentials.sh

export UPSTREAM_REPO_REMOTE_URL="${2:-https://github.com/pantheon-upstreams/drupal-composer-managed.git}"
export DRUPAL_12_REPO_REMOTE_URL="${1:-https://github.com/pantheon-upstreams/drupal-12-composer-managed.git}"

# Fail fast on any future errors.
set -euo pipefail

# copy our script so it's available to run after we change branches
cp devops/scripts/apply_drupal12_composer_changes.php /tmp

# add the upstream repos as remotes, deleting first if they already exist to ensure up-to-date URLs - we need the 'public' upstream because d12 is based on it
if git remote | grep -q public; then
  git remote remove public;
fi
git remote add public "$UPSTREAM_REPO_REMOTE_URL"
git fetch public

if git remote | grep -q drupal-12-start; then
  git remote remove drupal-12-start;
fi
git remote add drupal-12-start "$DRUPAL_12_REPO_REMOTE_URL"
git fetch drupal-12-start

# Dry run the git push before we do it for real.
echo "Attempting a dry run of git push to drupal-12-start to make sure we have access..."
git config push.default current
git push drupal-12-start --dry-run

# the D12 'start state' upstream uses pantheon-upstreams/drupal-composer-managed as a starting point
# delete branch if it exists already to ensure branch is clean
if git branch | grep -q public; then
  git branch -D public;
fi
git checkout -b public --track public/main

# but let's create a new branch to work on
if git branch | grep -q drupal-12; then
  git branch -D drupal-12;
fi
git checkout -b drupal-12

# run a php script to update to the drupal 12 start state
# put ^12 in the relevant places in composer.json
php /tmp/apply_drupal12_composer_changes.php

# apply transformations coded into our pre-update-cmd script
composer run-script pre-update-cmd

# Run a full 'composer update' so the Pantheon integrations are installed and
# can be loaded, then stop scaffolding their files and include the Pantheon
# settings from vendor/ instead. Exit if settings.php was not changed, so that
# a start state without the Pantheon settings is never pushed.
composer update
php -r 'include "vendor/autoload.php"; if (!\Pantheon\Integrations\Utils::useSettingsFromVendor("web/sites/default")) { fwrite(STDERR, "web/sites/default/settings.php was not changed\n"); exit(1); } \Pantheon\Integrations\Utils::removePantheonScaffolding("composer.json");'

git config user.email "bot@getpantheon.com"
git config user.name "Pantheon Automation"

# commit changes to any tracked file that changed,
# and any untracked file or files we explicitly add.
git add recipes
git commit -am "Create new sites with Drupal 12" --author='Pantheon Automation <bot@getpantheon.com>'

# We need to rewrite history on the D12 upstream to keep the commit SHAs the same,
# so that newly created sites don't see the diverged commits from the D9 upstream as
# updates it needs to apply
git push --force drupal-12-start drupal-12:main

git config --unset user.email
git config --unset user.name
