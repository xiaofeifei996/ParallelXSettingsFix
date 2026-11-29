# ParallelX Settings Fix

A Theos tweak for the ParallelX Settings pane crash on iOS 16.4. It hooks only `com.apple.Preferences` and replaces the `PXSettingsListController` row-selection implementation.

## Build

GitHub Actions builds a release Debian package for arm64 and arm64e using Theos. Push to `main` or start the workflow manually. The `.deb` is uploaded as a workflow artifact.

Package version: 1.0.3. The build has not been tested on the target device; a successful CI build does not by itself confirm that ElleKit loads the tweak or that the Settings crash is fixed.
