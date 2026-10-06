# Pantheon release process documentation

There are some atypical development and release procedures in use with this repository:
 1. The currently released version of this repository lives in parallel in the `main` branch of
    [pantheon-upstreams/drupal-composer-managed](https://github.com/pantheon-upstreams/drupal-composer-managed).  
    `pantheon-upstreams/drupal-composer-managed` closely mirrors the development repository at [pantheon-systems/drupal-composer-managed](https://github.com/pantheon-systems/drupal-composer-managed)
    and is automatically updated by a GitHub Actions workflow (`.github/workflows/deploy.yml`).
 1. Changes are made by submitting a PR against the `default` branch of `pantheon-systems/drupal-composer-managed`.
 1. Merging a PR to `default` _does not_ create a new release of `pantheon-upstreams/drupal-composer-managed`. This allows us to
    batch more than one relatively small change into a single new "release" such that the number of separate update
    events appearing on customer dashboards is more controlled.

## Differences between `pantheon-upstreams` and `pantheon-systems` repos:
 1. Commits modifying the `.circleci` directory, `devops` directory or this file are omitted from `pantheon-upstreams`.
    This prevents downstream Pantheon sites from being littered with our internal CI configuration, and allows us to
    enhance CI without generating irrelevant site updates.
    However, it means **you must not create commits that modify both .circleci and other files** in the same commit.
 2. Commit authors are rewritten to `Pantheon Automation <bot@getpantheon.com>` as a request from Product. The author
    names appear on the dashboard and this creates a more professional presentation.

## Cutting a new release
 1. Update CHANGELOG.md. In the past, the copy has been created in consultation with the product owner.
 1. Ensure the commit message for the last commit in this release says what we want to have appearing on the
    dashboard as an available update. See [CORE-2258](https://getpantheon.atlassian.net/browse/CORE-2258) for
    the inaugural example of such a commit message. All changes are committed to `pantheon-upstreams` as a single
    commit, and the message that is used for it is the one from the last commit.
    * Typically the CHANGELOG.md commit is the last one and so is the one whose commit message should be wordsmithed.
 1. Open a PR from `default` into `release` and get it approved. `release` is a protected branch (at least 1
    approval required); direct pushes are rejected. See "Branch protections and their rationale" below.
    * Merge using **"Rebase and merge"** — not squash or a merge commit, both of which corrupt the per-commit
      classification and release-note message that `deploy-public-upstream.sh` depends on.
    * If `release` ever requires signed commits (it doesn't today), don't use the rebase-merge button — it
      produces unsigned commits. Land via a local `--ff-only` merge + push instead.
    * Merging triggers `deploy.yml`, which does the actual release to `pantheon-upstreams`.

## Branch protections and their rationale

### In pantheon-systems
 1. The `default` branch does not accept merge commits. This is because this branch serves as the staging area for
    commits queued to be released to site upstreams, and the commit messages appear on customer dashboards as
    available updates. Preventing `Merged "[CORE-1234] Added widget to branch default [#62]"`-style commit messages
    enhances the user experience.
 2. The `release` branch requires at least 1 approval via PR before merging and blocks force-pushes. The only
    exceptions are the standard bypasses github-terraform adds to every repo ruleset: engineering managers and
    org admins can merge a PR without approval, and the github-terraform App can bypass all rules. This prevents
    any engineer with write access from triggering a deployment to all 5 downstream upstream repos without review.

### In pantheon-upstreams
 1. All branches do not accept pushes, except by GitHub user `pantheon-circleci` and owners of the `pantheon-upstreams`
    organization, because GitHub hardcodes those users as able to push. This is just to avoid accidental direct pushes,
    because commits to the upstreams repo are supposed to be made only from CircleCI as part of an intentional release
    with the commit authors rewritten.
