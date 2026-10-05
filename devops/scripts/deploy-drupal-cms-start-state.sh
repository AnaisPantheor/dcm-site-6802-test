#!/bin/bash

# This script is pretty tailored to assuming it's running a fresh git clone.

# Configure GitHub App credentials for the pushes below.
. devops/scripts/configure-credentials.sh

export UPSTREAM_REPO_REMOTE_URL="${2:-https://github.com/pantheon-upstreams/drupal-composer-managed.git}"
export DRUPAL_CMS_REPO_REMOTE_URL="${1:-https://github.com/pantheon-upstreams/drupal-cms-composer-managed.git}"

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

# Commit the installer profile with the start state. web/profiles/contrib/ is
# gitignored like other Composer-managed contrib code, so force past that rule
# for this one directory only.
git add -f web/profiles/contrib/drupal_cms_installer

echo "Apply pre-update changes"

# First, apply transformations coded into our pre-update-cmd script,
# which also adds the post-update-cmd script.
composer run-script pre-update-cmd

# Next, we run a full 'composer update', so that the post-update
# command can run with all dependencies loaded.
composer update

# TEMPORARY: Eventually, this step will be part of the post-update-cmd script. 
# TODO: This line may and should be removed once that happens, although it won't
# cause a problem if it is retained.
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

if [ -n "${CI+x}" ] ; then
  git config --unset user.email
  git config --unset user.name
fi
