#!/bin/bash

# This script ensures that we can modify the repository that
# this project is stored in (pantheon-systems/drupal-composer-managed).
# We only need to modify our own repository to update the release
# pointer. We check to ensure this is possible on every PR so that
# we know in advance of doing a deploy that our credentials are valid.

if [ -z "${GITHUB_REF:-}" ]; then
	echo "This script is only intended for use in a Github workflow"
	exit 1
fi

git config --global user.email "bot@getpantheon.com"
git config --global user.name "Pantheon Automation"

set -euo pipefail

# We must un-shallow the repository first. TODO: Probably we do not?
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
