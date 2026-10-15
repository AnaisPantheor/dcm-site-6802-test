<?php

/**
 * @file
 */

function downloadStarshotStarterFiles() {
  // Since drupal/cms 2.1.0, the installer profile ships as a real Composer
  // package (drupal/drupal_cms_installer), placed under profiles/contrib by
  // the installer-paths mechanism.
  $cmsInstallerPath = "web/profiles/contrib/drupal_cms_installer";
  $starshotTmp = "/tmp/starshot-" . uniqid('', TRUE);

  // Put Starshot files in place.
  passthru('composer create-project drupal/cms:^2 --no-cache --no-install ' . $starshotTmp);
  // Install in a separate step from create-project. create-project's own
  // install unpacks any bundled site templates (drupal/core-recipe-unpack),
  // which removes them from composer.json. This step also installs
  // drupal/drupal_cms_installer, which is committed below.
  passthru('composer --working-dir=' . escapeshellarg($starshotTmp) . ' install --no-cache');
  // Since web/profiles does not exist, create the full path.
  if (!is_dir(dirname($cmsInstallerPath))) {
    mkdir(dirname($cmsInstallerPath), recursive: TRUE);
  }
  rename("$starshotTmp/$cmsInstallerPath", $cmsInstallerPath);
  unlink('composer.json');
  rename("$starshotTmp/composer.json", "composer.json");
}

function modifyStarshotComposerJsonFile() {
  // Restore Pantheon customizations
  passthru('composer config repositories.upstream-configuration path upstream-configuration');
  passthru('composer require --no-install --no-update pantheon-upstreams/upstream-configuration:dev-main pantheon-systems/drupal-integrations:^11.1 drupal/pantheon_advanced_page_cache:^2.3.1');
  passthru('composer config extra.installer-paths --json --merge \'{"web/private/scripts/quicksilver/{$name}/": ["type:quicksilver-script"]}\'');
  passthru('composer config extra.drupal-scaffold --json --merge \'{"allowed-packages": ["pantheon-systems/drupal-integrations"],"file-mapping": {"[project-root]/.editorconfig": false, "[project-root]/pantheon.upstream.yml": false, "[project-root]/.gitattributes": false}}\'');
  passthru('composer config allow-plugins.dealerdirect/phpcodesniffer-composer-installer true');
  passthru('composer config allow-plugins.tbachert/spi true');
  passthru('composer config allow-plugins.phpstan/extension-installer true');

  // We got almost all the way through the needed changes, but 'composer config'
  // does not support changing the autoload section. Maybe we should convert all
  // of the above to array manipulations, for consistency?
  $composerJsonContents = file_get_contents("composer.json");
  $composerJson = json_decode($composerJsonContents, TRUE);

  // Add ComposerScripts.php to the autoload classmap
  if (!isset($composerJson['autoload']['classmap'])) {
    $composerJson['autoload']['classmap'] = [];
  }
  $composerJson['autoload']['classmap'][] = 'upstream-configuration/scripts/ComposerScripts.php';

  // Add our pre-update hook to the scripts section
  if (!isset($composerJson['scripts']['pre-update-cmd'])) {
    $composerJson['scripts']['pre-update-cmd'] = [];
  }
  $pre_hook = "DrupalComposerManaged\ComposerScripts::preUpdate";
  if (!in_array($pre_hook, $composerJson['scripts']['pre-update-cmd'])) {
    $composerJson['scripts']['pre-update-cmd'][] = $pre_hook;
  }

  // Write our modified composer.json file back to disk
  $composerJsonContents = json_encode($composerJson, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
  file_put_contents("composer.json", $composerJsonContents . PHP_EOL);
}

function updateGitIgnore() {
  $gitIgnoreContents = file_get_contents('.gitignore');

  $ignorePatterns = [
        "/patches.lock.json",
    ];

  $ignorePatterns = array_filter($ignorePatterns, function ($item) use ($gitIgnoreContents) {
    return strpos($gitIgnoreContents, $item) === FALSE;
  });

  if (!empty($ignorePatterns)) {
    file_put_contents('.gitignore', $gitIgnoreContents . PHP_EOL . implode(PHP_EOL, $ignorePatterns) . PHP_EOL);
  }
}

downloadStarshotStarterFiles();
modifyStarshotComposerJsonFile();
updateGitIgnore();
