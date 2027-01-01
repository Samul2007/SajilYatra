# Android releases

The GitHub Actions release workflow builds an APK and publishes a GitHub Release when a supported version tag is pushed.

| Sprint | Version tag | Android build number |
| --- | --- | --- |
| 7 | v1.0.0 | 1 |
| 8 | v1.1.0 | 2 |
| 9 | v1.2.0 | 3 |
| 10 | v1.3.0 | 4 |

For each sprint, finish and merge the code, write `docs/releases/sprint-N.md` with the changes and installation notes, then tag the desired commit on main and push the tag. For example, `git tag v1.1.0 main` followed by `git push origin v1.1.0` publishes Sprint 8 once its notes exist. Tags are immutable release points. Check the Actions tab for build progress.

The current Android release build uses debug signing for prototype distribution. Configure a protected release keystore before production distribution. Local API secrets are excluded from Git and are not supplied to the release workflow.
