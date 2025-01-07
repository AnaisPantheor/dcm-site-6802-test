<?php

function downloadStarshotStarterFiles() {
    $cmsInstallerPath = "web/profiles/drupal_cms_installer";

    // Put Starshot files in place. Note that we are doing an explicit version here,
    // so that it is necessary to take proactive steps to upgrade the Starshot template,
    // and it does not just happen silently when drupal-composer-manage is updated
    // for other reasons. We may in time decide to change this to ^1 and let it float.
    passthru('composer create-project drupal/cms:1-rc2 --no-cache --no-install /tmp/starshot');
    mkdir(dirname($cmsInstallerPath));
    rename("/tmp/starshot/$cmsInstallerPath", $cmsInstallerPath);
    unlink('composer.json');
    rename("/tmp/starshot/composer.json", "composer.json");
}

function modifyStarshotComposerJsonFile() {
    // Restore Pantheon customizations
    passthru('composer config repositories.upstream-configuration path upstream-configuration');
    passthru('composer require --no-install --no-update pantheon-upstreams/upstream-configuration:dev-main pantheon-systems/drupal-integrations:^11');
    passthru('composer config extra.installer-paths --json --merge \'{"web/private/scripts/quicksilver/{$name}/": ["type:quicksilver-script"]}\'');
    passthru('composer config extra.drupal-scaffold --json --merge \'{"allowed-packages": ["pantheon-systems/drupal-integrations"],"file-mapping": {"[project-root]/.editorconfig": false, "[project-root]/pantheon.upstream.yml": false, "[project-root]/.gitattributes": false}}\'');
    passthru('composer config allow-plugins.dealerdirect/phpcodesniffer-composer-installer true');
    passthru('composer config allow-plugins.tbachert/spi true');
    passthru('composer config allow-plugins.phpstan/extension-installer true');

    // We got almost all the way through the needed changes, but 'composer config' 
    // does not support changing the autoload section. Maybe we should convert all 
    // of the above to array manipulations, for consistency?
    $composerJsonContents = file_get_contents("composer.json");
    $composerJson = json_decode($composerJsonContents, true);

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
    if(! in_array($pre_hook, $composerJson['scripts']['pre-update-cmd'])) {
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

    $ignorePatterns = array_filter($ignorePatterns, function($item) use($gitIgnoreContents) { return strpos($gitIgnoreContents, $item) === FALSE; });

    if (!empty($ignorePatterns)) {
        file_put_contents('.gitignore', $gitIgnoreContents . PHP_EOL . implode(PHP_EOL, $ignorePatterns) . PHP_EOL);
    }
}

downloadStarshotStarterFiles();
modifyStarshotComposerJsonFile();
updateGitIgnore();
