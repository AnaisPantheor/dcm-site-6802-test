#!/bin/bash

if [ -z "$API_TOKEN_GITHUB" ] ; then
	echo "Before running this script, export API_TOKEN_GITHUB. For example:"
  # shellcheck disable=SC2016
	echo 'export API_TOKEN_GITHUB="$GITHUB_TOKEN"'
	exit 1
fi

ARGZERO="$(dirname -- "$0")"
# shellcheck disable=SC2155
readonly BASE_DIR="$(cd -P -- "${ARGZERO}" && pwd -P)"

SCRIPTS_DIR="$(dirname "$BASE_DIR")/scripts"
PROJECT_ROOT="$(dirname "$(dirname "$SCRIPTS_DIR")")"
cd "$PROJECT_ROOT"

# Create a working directory that will be cleaned up as soon as the script exits
WORK_DIR="$(mktemp -d)"
# shellcheck disable=SC2064
trap "rm -rf '$WORK_DIR'" EXIT

if [ -n "$GITHUB_REF" ]; then
  git config --global user.email "bot@getpantheon.com"
  git config --global user.name "Pantheon Automation"
fi

echo "WORK_DIR is $WORK_DIR"

echo "Creating fixture for pantheon-upstreams/drupal-composer-managed"

UPSTREAM_REPO_REMOTE_URL="https://github.com/pantheon-upstreams/drupal-composer-managed.git"
UPSTREAM_REPO_TEST_TARGET="$WORK_DIR/pantheon-upstreams-drupal-composer-managed"
UPSTREAM_REPO_BARE="$WORK_DIR/pantheon-upstreams-drupal-composer-managed-bare"
( mkdir -p "$UPSTREAM_REPO_BARE" && cd "$UPSTREAM_REPO_BARE" && git init --bare ) || exit 1
git clone "$UPSTREAM_REPO_REMOTE_URL" "$UPSTREAM_REPO_TEST_TARGET"
( cd "$UPSTREAM_REPO_TEST_TARGET" && git remote add upstream-remote "$UPSTREAM_REPO_BARE" && git push -u upstream-remote main ) || exit 1

# Update the release pointer from origin
if [ -z "$CI" ]; then
  git tag -d release-pointer
  git fetch origin tag release-pointer
fi

# We must un-shallow the repository before cloning it
git show-ref --verify refs/heads/default 2>/dev/null || (git fetch origin default:refs/remotes/origin/default && git checkout -b default origin/default && git checkout -)
if [[ -s .git/shallow ]]; then
  git fetch --unshallow
fi

echo "Cloning local working copy to run tests"
cp -R "$PROJECT_ROOT" "$WORK_DIR/drupal-composer-managed-sut"
cd "$WORK_DIR/drupal-composer-managed-sut"

if [ -z "$CI" ]; then
	echo "Saving any work in progress. If you have made changes to both release and non-release files, you will need to commit one set or the other."
	git add .
	git commit -m "Commit work-in-progress"
fi

INITIAL_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
INITIAL_COMMIT="$(git rev-parse HEAD)"

# This is both a test, and to set up to run the tests that follow
set -eou pipefail

# Add any extra commits from the current branch to our upstream fixture

echo
echo "###"
echo "### Run deploy-public-upstream to prepare for deployment tests"
echo "###"
echo

# Run the test script, instructing it to deploy over the local test target
bash "${SCRIPTS_DIR}/deploy-public-upstream.sh" "$UPSTREAM_REPO_BARE"

echo
echo "###"
echo "### Test run of deploy-public-upstream complete"
echo "###"
echo

function run_tests {

	fixtures=(
		"deploy-d10-start-state.sh https://github.com/pantheon-upstreams/drupal-10-composer-managed.git drupal_10_assertions"
		"deploy-d11-start-state.sh https://github.com/pantheon-upstreams/drupal-11-composer-managed.git drupal_11_assertions"
		"deploy-d12-start-state.sh https://github.com/pantheon-upstreams/drupal-12-composer-managed.git drupal_12_assertions"
		"deploy-drupal-cms-start-state.sh https://github.com/pantheon-upstreams/drupal-cms-composer-managed.git drupal_cms_assertions"
	)

	for test_values in "${fixtures[@]}"; do

		# Set up for test
		cd "$WORK_DIR/drupal-composer-managed-sut"
		git checkout "$INITIAL_BRANCH"
		git reset --hard "$INITIAL_COMMIT"
		# "composer update" in an earlier script leaves untracked files (such as recipes/README.txt).
		# Remove them so the next script starts clean.
		git clean -fdxq

		# Identify the System Under Test from the current fixture
		read -r TEST_SCRIPT DRUPAL_UPSTREAM_REPO_RO_REMOTE_URL TEST_ASSERTIONS_FOR_UPSTREAM <<< "$test_values"

		# Make a copy of the target directory to overwrite
		DRUPAL_UPSTREAM_TEST_TARGET="${WORK_DIR}/$(basename "${DRUPAL_UPSTREAM_REPO_RO_REMOTE_URL}" .git)"
		git clone "${DRUPAL_UPSTREAM_REPO_RO_REMOTE_URL}" "$DRUPAL_UPSTREAM_TEST_TARGET"

		# Commit a "taint" file; our test script is expected to force-push over the test target, which should remove this file
		touch "$DRUPAL_UPSTREAM_TEST_TARGET/tainted.txt"
		( cd "$DRUPAL_UPSTREAM_TEST_TARGET" && git add tainted.txt && git commit -m "Add taint file" ) || exit 1

		# Make a bare repo to serve as our SUT
		DRUPAL_UPSTREAM_SUT_REPO="${DRUPAL_UPSTREAM_TEST_TARGET}-bare"
		( mkdir -p "$DRUPAL_UPSTREAM_SUT_REPO" && cd "$DRUPAL_UPSTREAM_SUT_REPO" && git init --bare ) || exit 1
		( cd "$DRUPAL_UPSTREAM_TEST_TARGET" && git remote add sut-remote "$DRUPAL_UPSTREAM_SUT_REPO" && git push -u sut-remote main ) || exit 1

		echo "###"
		echo "### Run test script, ${TEST_SCRIPT}"
		echo "###"
		echo

		# Run the test script, instructing it to deploy over the local test target (first parameter)
		# after updating from a local test upstream (second parameter).
		bash "${SCRIPTS_DIR}/${TEST_SCRIPT}" "$DRUPAL_UPSTREAM_SUT_REPO" "$UPSTREAM_REPO_BARE"

		echo
		echo "###"
		echo "### Test script (${TEST_SCRIPT}) complete"
		echo "###"

		# Clone a new fresh copy of our target upstream
		DRUPAL_UPSTREAM_ALTERED_TEST_TARGET="${DRUPAL_UPSTREAM_TEST_TARGET}-deployed"

		git clone --branch main "${DRUPAL_UPSTREAM_SUT_REPO}" "$DRUPAL_UPSTREAM_ALTERED_TEST_TARGET"

		# Run some tests in the altered location
		cd "$DRUPAL_UPSTREAM_ALTERED_TEST_TARGET"

		echo "Run $TEST_ASSERTIONS_FOR_UPSTREAM"

		"$TEST_ASSERTIONS_FOR_UPSTREAM"

		echo "All tests passed for $TEST_ASSERTIONS_FOR_UPSTREAM. SUT directory is $DRUPAL_UPSTREAM_ALTERED_TEST_TARGET"

	done
}

function common_assertions {
	# Make sure that something was created in the "altered" location; there should always be a composer.json
	test -f composer.json

	# Ensure that the 'tainted.txt' file has been removed
	test \! -f tainted.txt

	# We expect a 'recipes' directory should have been created, and it should have a .gitignore file
	test -f recipes/.gitignore

	# Should have set enable patching
	grep '"enable-patching": true' composer.json

	# Should have a post-update command
	grep '"post-update-cmd":' composer.json
}

function drupal_cms_assertions {
	echo "drupal_cms_assertions"

	common_assertions

	# Should require Drupal ^11
	grep '"drupal/core-recommended": "^11' composer.json

	# SHOULD have a settings.php file that calls Assets::dir, should NOT include settings.php from within the same directory
	grep 'include \\Pantheon\\Integrations\\Assets::dir() . "/settings.pantheon.php";' web/sites/default/settings.php
	grep -v 'include __DIR__ . "/settings.pantheon.php"' web/sites/default/settings.php

	# SHOULD have a reference to services.pantheon.production.yml in settings.php
	grep 'services.pantheon.production.yml' web/sites/default/settings.php

	# Should include Pantheon Advanced Page Cache
	grep 'pantheon_advanced_page_cache' composer.json

	# Should have a drupal_cms_installer profile
	test -f web/profiles/contrib/drupal_cms_installer/drupal_cms_installer.info.yml
}

function drupal_11_assertions {
	echo "drupal_11_assertions"

	common_assertions

	# Should require Drupal ^11
	grep '"drupal/core-recommended": "^11' composer.json

	# Should NOT have a settings.php file that calls Assets::dir, SHOULD include settings.php from within the same directory
	grep -v 'include \\Pantheon\\Integrations\\Assets::dir() . "/settings.pantheon.php";' web/sites/default/settings.php
	grep 'include __DIR__ . "/settings.pantheon.php"' web/sites/default/settings.php

	# Should NOT have a reference to services.pantheon.production.yml in settings.php
	grep -v 'services.pantheon.production.yml' web/sites/default/settings.php
}

function drupal_12_assertions {
	echo "drupal_12_assertions"

	common_assertions

	# Should require Drupal ^12
	grep '"drupal/core-recommended": "^12' composer.json

	# Should include settings.pantheon.php from vendor/ and not from the site directory
	grep 'include \\Pantheon\\Integrations\\Assets::dir() . "/settings.pantheon.php";' web/sites/default/settings.php
	if grep -q 'include __DIR__ . "/settings.pantheon.php"' web/sites/default/settings.php; then
		echo "settings.php still includes the scaffolded settings.pantheon.php"
		exit 1
	fi

	# Should load services.pantheon.production.yml in settings.php
	grep 'services.pantheon.production.yml' web/sites/default/settings.php

	# Should NOT let drupal-integrations scaffold files
	if grep -q '"allowed-packages"' composer.json; then
		echo "composer.json still allows drupal-integrations to scaffold files"
		exit 1
	fi
}

function drupal_10_assertions {
	echo "drupal_10_assertions"

	common_assertions

	# Should require Drupal ^10
	grep '"drupal/core-recommended": "^10' composer.json

	# Should NOT have a settings.php file that calls Assets::dir, SHOULD include settings.php from within the same directory
	grep -v 'include \\Pantheon\\Integrations\\Assets::dir() . "/settings.pantheon.php";' web/sites/default/settings.php
	grep 'include __DIR__ . "/settings.pantheon.php"' web/sites/default/settings.php

	# Should NOT have a reference to services.pantheon.production.yml in settings.php
	grep -v 'services.pantheon.production.yml' web/sites/default/settings.php
}

run_tests
