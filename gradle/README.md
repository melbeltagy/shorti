# gradle: `gw`, `gwu` helpers

Shortcuts over a project's Gradle wrapper, always run from the current directory, never a system `gradle`, so the build uses the version the project pins.

- **`gw`** is an alias for `./gradlew`: `gw build`, `gw test --continue` and `gw tasks` are the wrapper itself.
- **`gwu [version]`** updates Gradle and the wrapper files (default: the latest release).

Run `gwu help` for usage.

Worth knowing:

- `gwu` runs `./gradlew wrapper --gradle-version <v>` twice. The first run executes on the old Gradle and only bumps `gradle-wrapper.properties`. The second executes on the new Gradle and regenerates `gradlew`, `gradlew.bat` and `gradle-wrapper.jar`, so the scripts match the version they launch.
- The default version `latest` is resolved by Gradle itself and needs the project's current Gradle to be 8.1 or newer. On older projects, pass an explicit version.
- The `wrapper` task rewrites `gradle-wrapper.properties` from its defaults, so hand-edited entries may change. Review the diff before committing.

## Prerequisites

General ones live in the [root README](../README.md#prerequisites). Specific to `gw` and `gwu`:

- An executable `./gradlew` in the current directory
- A JDK the project's Gradle supports, via `JAVA_HOME` or `java` on `PATH`
