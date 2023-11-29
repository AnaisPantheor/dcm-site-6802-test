#!/bin/bash

set -euo pipefail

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