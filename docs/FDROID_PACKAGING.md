# F-Droid Packaging & Reproducible Build Readiness (#25)

This document summarizes the F-Droid compliance checks and metadata layout prepared for Mindful.

## Compliance Verification
- **License**: GPL-2.0 (`LICENSE`).
- **Zero Proprietary Blobs**: `android/app/build.gradle` contains zero Google Mobile Services (`play-services-*`), Firebase (`firebase-*`), Crashlytics, or closed-source analytics SDKs.
- **Offline-First**: All core functionality runs 100% locally on-device with no mandatory network calls.
- **Fastlane Metadata**: Standard F-Droid `fastlane/metadata/android/en-US/` title, short description, and full description are included in this repository.

## Reproducible Build Notes
1. Build release APK from source using the pinned Flutter/Dart toolchain and Gradle wrapper (`android/gradlew`):
   ```bash
   flutter gen-l10n
   dart run build_runner build --delete-conflicting-outputs
   flutter build apk --release
   ```
2. Release signing reads `KEYSTORE_FILE`, `STORE_PASSWORD`, `KEY_ALIAS`, and `KEY_PASSWORD` from environment variables (falling back to debug signing only for local development).
3. **External Submission Step**: Publishing to the official F-Droid index requires opening a merge request against `https://gitlab.com/fdroid/fdroiddata` with a `metadata/com.mindful.android.yml` recipe referencing a tagged Git release commit.
