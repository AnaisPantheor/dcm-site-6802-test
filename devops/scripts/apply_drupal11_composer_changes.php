<?php

/**
 * @file
 * Update pantheon.upstream.yml.
 */

$pantheonYmlContents = file_get_contents("pantheon.upstream.yml");


print "Update pantheon.upstream.yml php_version to 8.3\n";
$pantheonYmlContents = preg_replace('#^\s*php_version:.*#m', 'php_version: 8.3', $pantheonYmlContents);
print "Update pantheon.upstream.yml database version to 10.6\n";
$pantheonYmlContents = preg_replace('#^\s*  version:.*#m', '  version: 10.6', $pantheonYmlContents);

file_put_contents("pantheon.upstream.yml", $pantheonYmlContents);


// Update composer.json
$composerJsonContents = file_get_contents("composer.json");
$composerJson = json_decode($composerJsonContents, TRUE);
$originalComposerJson = $composerJson;

// composer/installers 2.4.0 fixes GHSA-cq4x-wmwc-7frq.
if ($composerJson["require"]["composer/installers"] != "^2.4") {
  print "Update composer/installers to ^2.4\n";
  $composerJson["require"]["composer/installers"] = "^2.4";
}

// D11 versions
if ($composerJson["require"]["drupal/core-composer-scaffold"] != "^11") {
  print "Update drupal/core-composer-scaffold to ^11\n";
  $composerJson["require"]["drupal/core-composer-scaffold"] = "^11";
}

if ($composerJson["require"]["drupal/core-recommended"] != "^11") {
  print "Update drupal/core-recommended to ^11\n";
  $composerJson["require"]["drupal/core-recommended"] = "^11";
}

if ($composerJson["require"]["pantheon-systems/drupal-integrations"] != "^11") {
  print "Update pantheon-systems/drupal-integrations to ^11\n";
  $composerJson["require"]["pantheon-systems/drupal-integrations"] = "^11";
}

if ($composerJson["require"]["drush/drush"] != "^13") {
  print "Update drush/drush to ^13\n";
  $composerJson["require"]["drush/drush"] = "^13";
}

if ($composerJson["require-dev"]["drupal/core-dev"] != "^11") {
  print "Update drupal/core-dev to ^11\n";
  $composerJson["require-dev"]["drupal/core-dev"] = "^11";
}

if ($composerJson["config"]["platform"]["php"] != "8.3.11") {
  print "Update php to 8.3.11\n";
  $composerJson["config"]["platform"]["php"] = "8.3.11";
}


// leave $composerJson['name'] and description alone - site will switch to drupal-composer-managed

// Write the updated composer.json file
$prettyJson = json_encode($composerJson, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
file_put_contents("composer.json", $prettyJson . PHP_EOL);
