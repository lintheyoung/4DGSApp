fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios doctor

```sh
[bundle exec] fastlane ios doctor
```

Check local fastlane, App Store Connect API key, and Xcode signing prerequisites

### ios tests

```sh
[bundle exec] fastlane ios tests
```

Run RigCapture unit tests on an iPhone simulator

### ios build_beta

```sh
[bundle exec] fastlane ios build_beta
```

Build a Release IPA for TestFlight without uploading

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Build and upload an internal TestFlight build, waiting for App Store Connect processing

### ios beta_quick_upload

```sh
[bundle exec] fastlane ios beta_quick_upload
```

Upload the existing IPA and return immediately after upload; useful when you want to handle TestFlight groups manually

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
