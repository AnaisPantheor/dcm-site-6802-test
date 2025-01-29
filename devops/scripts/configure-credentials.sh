#!/bin/bash
# Source this script to configure authentication credentials for
# pushing to the pantheon-upstreams/drupal-composer-managed repository (& etc.)

# The GITHUB_TOKEN is required for gh cli to work. In this case, we're just setting it to the previously set API_TOKEN_GITHUB secret, since GitHub won't actually let us use GITHUB_TOKEN as a secret.
unset GITHUB_TOKEN
export GITHUB_TOKEN=$API_TOKEN_GITHUB

# Fetch user information using the GitHub API
user_info=$(gh api -H "Authorization: token $API_TOKEN_GITHUB" /user)

# Extract name and login
export user_login
export user_info
user_name=$(echo "$user_info" | jq -r '.name')
user_login=$(echo "$user_info" | jq -r '.login')

echo "Logged in as $user_name ($user_login) using the credentials from the \"API_TOKEN_GITHUB\" environment variable."

# Explicitly log in as the Pantheon Upstream user, rather than using the github-actions[bot].
echo "Storing credentials for $user_login in ~/.git-credentials"
git config --global credential.helper store
echo "https://${user_login}:${API_TOKEN_GITHUB}@github.com" > ~/.git-credentials

# Explicitly unset the Git http headers. Pushing without unsetting the default headers causes authentication to fail. See: https://github.com/pantheon-systems/drupal-composer-managed/pull/44
echo "Unsetting Git http headers"
git config --unset-all http.https://github.com/.extraheader
