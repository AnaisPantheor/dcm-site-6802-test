#!/bin/bash
# This script is pretty tailored to assuming it's running in a fresh git clone.
# It mirrors most commits from `pantheon-systems/drupal-composer-managed:release` to `pantheon-upstreams/drupal-composer-managed`.

ORIGINAL_GITHUB_TOKEN="$GITHUB_TOKEN"
ORIGINAL_HEADERS="$(git config http.https://github.com/.extraheader)"

# The GITHUB_TOKEN is required for gh cli to work. In this case, we're just setting it to the previously set API_TOKEN_GITHUB secret, since GitHub won't actually let us use GITHUB_TOKEN as a secret.
unset GITHUB_TOKEN
export GITHUB_TOKEN=$API_TOKEN_GITHUB

# Check github authentication; ignore status code 1 returned from this command
ssh -T git@github.com

# Set DEPLOY_TARGET to "production" if we are deploying to the default target; otherwise it is empty.
DEPLOY_TARGET=""
if [ -z "$1" ] ; then
  DEPLOY_TARGET="production"
fi

# Fetch user information using the GitHub API
user_info=$(gh api -H "Authorization: token $API_TOKEN_GITHUB" /user)

# Extract name and login
user_name=$(echo "$user_info" | jq -r '.name')
user_login=$(echo "$user_info" | jq -r '.login')

echo "Logged in as $user_name ($user_login) using the credentials from the \"API_TOKEN_GITHUB\" environment variable."

# Use the login in the URL
export UPSTREAM_REPO_REMOTE_URL="${1:-https://${user_login}:${API_TOKEN_GITHUB}@github.com/pantheon-upstreams/drupal-composer-managed.git}"

if [ "${DEPLOY_TARGET:-}" = "production" ]; then
  # Explicitly log in as the Pantheon Upstream user, rather than using the github-actions[bot].
  echo "Storing credentials for $user_login in ~/.git-credentials"
  git config --global credential.helper store
  echo "https://${user_login}:${API_TOKEN_GITHUB}@github.com" > ~/.git-credentials

  # Explicitly unset the Git http headers. Pushing without unsetting the default headers causes authentication to fail. See: https://github.com/pantheon-systems/drupal-composer-managed/pull/44
  echo "Unsetting Git http headers"
  git config --unset-all http.https://github.com/.extraheader
fi

# Remove "public" remote if it exists; ignore errors if it does not.
git remote remove public 2>/dev/null

# Fail fast on any future errors.
set -euo pipefail

. devops/scripts/commit-type.sh

# This script operates by pushing to the 'public' remote.
git remote add public "$UPSTREAM_REPO_REMOTE_URL"
git fetch public

echo
echo "-----------------------------------------------------------------------"
echo "Preparing to release to upstream org"
echo "-----------------------------------------------------------------------"
echo

# We must un-shallow the repository before checking the commit history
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

# List commits between release-pointer and HEAD, in reverse
newcommits=$(git log release-pointer..HEAD --reverse --pretty=format:"%h")
commits=()

# Identify commits that should be released
for commit in $newcommits; do
  commit_type=$(identify_commit_type "$commit")
  if [[ $commit_type == "normal" ]] ; then
    commits+=("$commit")
  fi

  if [[ $commit_type == "mixed" ]] ; then
    2>&1 echo "Commit ${commit} contains both release and nonrelease changes. Cannot proceed."
    exit 1
  fi
done

# If nothing found to release, bail without doing anything.
if [[ ${#commits[@]} -eq 0 ]] ; then
  echo "No new commits found to release"
  echo "https://i.kym-cdn.com/photos/images/newsfeed/001/240/075/90f.png"
  exit 0
fi

# Cherry-pick commits not modifying config/devops files onto the release branch
git checkout -B public --track public/main
git pull

if [ -n "${GITHUB_REF:-}" ]; then
  git config --global user.email "bot@getpantheon.com"
  git config --global user.name "Pantheon Automation"
fi

for commit in "${commits[@]}"; do
  if [[ -z "$commit" ]] ; then
    continue
  fi
  echo "Adding $commit:"
  git --no-pager log --format=%B -n 1 "$commit"
  git cherry-pick -rn "$commit" 2>&1
  # Product request - single commit per release
  # The commit message from the last commit will be used.
  git log --format=%B -n 1 "$commit" > /tmp/commit_message
  # git commit --amend --no-edit --author='Pantheon Automation <bot@getpantheon.com>'
done

echo "Committing changes"
git commit -F /tmp/commit_message --author='Pantheon Automation <bot@getpantheon.com>'

echo
echo "Releasing to upstream org"
echo

# Push to the public (pantheon-upstreams/drupal-composer-managed) repository
git push public public:main || echo "Up to date"

git checkout -

# release-pointer needs to be moved to the end of the branch we started on,
# but only if we're deploying to the production public upstream.
if [ "${DEPLOY_TARGET:-}" = "production" ]; then

  # Delete the credentials file.
  rm ~/.git-credentials

  # Restore config
  unset GITHUB_TOKEN
  export GITHUB_TOKEN="$ORIGINAL_GITHUB_TOKEN"
  git config http.https://github.com/.extraheader "$ORIGINAL_HEADERS"
  git config --global --unset-all credential.helper

  # update the release-pointer
  git tag -f -m 'Last commit set on upstream repo' release-pointer HEAD

  # Push release-pointer
  git push -f origin release-pointer

  git config --unset user.email
  git config --unset user.name
fi

git remote remove public

