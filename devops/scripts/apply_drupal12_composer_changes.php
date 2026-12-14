<?php

/**
 * @file
 * Update pantheon.upstream.yml and composer.json for Drupal 12.
 */

$pantheonYmlContents = file_get_contents("pantheon.upstream.yml");

print "Update pantheon.upstream.yml php_version to 8.5\n";
$pantheonYmlContents = preg_replace('#^\s*php_version:.*#m', 'php_version: 8.5', $pantheonYmlContents);

print "Update pantheon.upstream.yml database to MySQL 8.4\n";
$pantheonYmlContents = preg_replace('#^database:\s*\n\s*version:.*#m', "database:\n  type: mysql\n  version: 8.4", $pantheonYmlContents);

file_put_contents("pantheon.upstream.yml", $pantheonYmlContents);


// Update composer.json
$composerJsonContents = file_get_contents("composer.json");
$composerJson = json_decode($composerJsonContents, TRUE);
$originalComposerJson = $composerJson;

if ($composerJson["description"] != "Install Drupal 12 with Composer on Pantheon.") {
  print "Update description to Drupal 12\n";
  $composerJson["description"] = "Install Drupal 12 with Composer on Pantheon.";
}

if ($composerJson["require"]["drupal/core-composer-scaffold"] != "^12") {
  print "Update drupal/core-composer-scaffold to ^12\n";
  $composerJson["require"]["drupal/core-composer-scaffold"] = "^12";
}

if ($composerJson["require"]["drupal/core-recommended"] != "^12") {
  print "Update drupal/core-recommended to ^12\n";
  $composerJson["require"]["drupal/core-recommended"] = "^12";
}

if ($composerJson["require"]["pantheon-systems/drupal-integrations"] != "^12") {
  print "Update pantheon-systems/drupal-integrations to ^12\n";
  $composerJson["require"]["pantheon-systems/drupal-integrations"] = "^12";
}

// The Drush 14.x branch is unsupported and will never be released. Drupal 12
// sites use it until the platform supports Drush 15 and "dr". Its own
// dependencies grasmash/yaml-cli and chi-teck/drupal-code-generator only have
// dev versions, so they must be requested here too.
// TODO: Replace with Drush 15 once the platform supports "dr".
if ($composerJson["require"]["drush/drush"] != "14.x-dev") {
  print "Update drush/drush to 14.x-dev\n";
  $composerJson["require"]["drush/drush"] = "14.x-dev";
}

if (!isset($composerJson["require"]["grasmash/yaml-cli"]) || $composerJson["require"]["grasmash/yaml-cli"] != "4.x-dev") {
  print "Require grasmash/yaml-cli 4.x-dev (needed by drush/drush 14.x-dev)\n";
  $composerJson["require"]["grasmash/yaml-cli"] = "4.x-dev";
}

if (!isset($composerJson["require"]["chi-teck/drupal-code-generator"]) || $composerJson["require"]["chi-teck/drupal-code-generator"] != "4.x-dev") {
  print "Require chi-teck/drupal-code-generator 4.x-dev (needed by drush/drush 14.x-dev)\n";
  $composerJson["require"]["chi-teck/drupal-code-generator"] = "4.x-dev";
}

// composer/installers 2.4.0 fixes GHSA-cq4x-wmwc-7frq; Drupal 12 project templates require ^2.3.
if ($composerJson["require"]["composer/installers"] != "^2.4") {
  print "Update composer/installers to ^2.4\n";
  $composerJson["require"]["composer/installers"] = "^2.4";
}

if ($composerJson["require-dev"]["drupal/core-dev"] != "^12") {
  print "Update drupal/core-dev to ^12\n";
  $composerJson["require-dev"]["drupal/core-dev"] = "^12";
}

if ($composerJson["config"]["platform"]["php"] != "8.5.9") {
  print "Update php to 8.5.9\n";
  $composerJson["config"]["platform"]["php"] = "8.5.9";
}

// Allow symfony/runtime plugin (required by Drupal 11.4+)
if (!isset($composerJson["config"]["allow-plugins"]["symfony/runtime"])) {
  print "Allow symfony/runtime plugin\n";
  $composerJson["config"]["allow-plugins"]["symfony/runtime"] = TRUE;
}

// Write the updated composer.json file
$prettyJson = json_encode($composerJson, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
file_put_contents("composer.json", $prettyJson . PHP_EOL);
