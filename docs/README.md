# drupal-composer-managed

Composer-enabled Drupal template that serves as Pantheon's recommended starting point for forking new [Drupal](https://www.drupal.org/) upstreams that work with the Platform's Integrated Composer build process. It is also the Platform's standard Drupal 9 upstream.

Unlike earlier Pantheon upstreams, files such as Drupal Core that are unlikely to be adjusted while building sites are not stored directly in the main branch of the repository. Instead, they are referenced as Composer dependencies and installed at build time. This approach keeps the upstream lean and ensures that dependency versions are managed declaratively through `composer.json` and `composer.lock`.

The repository is classified as a mature library component owned by the `site` team. It integrates with Pantheon's Integrated Composer build process, which automatically runs `composer install` during the platform build step, resolving all declared dependencies before deployment.

For more information and detailed installation guides, visit the [Integrated Composer Pantheon documentation](https://pantheon.io/docs/integrated-composer).

## Contributing

Contributions are welcome in the form of GitHub pull requests. The `pantheon-upstreams/drupal-composer-managed` repository is a mirror that does not directly accept pull requests. To propose a change, fork [pantheon-systems/drupal-composer-managed](https://github.com/pantheon-systems/drupal-composer-managed) and submit a pull request to that repository.
