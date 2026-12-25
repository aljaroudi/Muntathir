# Local releases

Install the pinned Fastlane bundle from the repository root (macOS, Homebrew Ruby):

```sh
export PATH="/opt/homebrew/opt/ruby/bin:/opt/homebrew/bin:$PATH"
export BUNDLE_PATH=vendor/bundle
bundle install
```

| Command | Purpose |
| --- | --- |
| `just version X.Y.Z` | Set the shared marketing version |
| `just lane ios beta` | Upload a build to the Public TestFlight group |
| `just lane ios release` | Upload a new build to TestFlight and submit it for App Review. Use `skip_build:true` to reuse a processed build. |
| `just lane android beta` | Publish phone and Wear OS builds to Play open testing |
| `just lane android release` | Publish both builds directly to Play production |

**Production tags:** once a version is live, push an annotated tag `ios/vX.Y.Z` or `android/vX.Y.Z` on the commit that produced the shipped binary (both may share a commit). Beta builds are identified by TestFlight build number or Play version code.

**Asset packs:** `just apple-packs` (Apple archives), `just android-packs` (Play Asset Delivery files), `just packs-check` (validate databases). Each takes `all` (default), `hadith`, `supplications`, `quran` or `rulings`.

## Apple

`just lane ios check` runs local release checks. Signing, store metadata and marketing media: [ios/SETUP.md](ios/SETUP.md).

## Android

- Upload key: `android/local.properties` or Gradle properties (`UPLOAD_STORE_FILE`, `UPLOAD_STORE_PASSWORD`, `UPLOAD_KEY_ALIAS`, `UPLOAD_KEY_PASSWORD`).
- Play service account JSON: `~/.android/muntathir-upload/play-publisher.json`, or set `SUPPLY_JSON_KEY`.

Enable Wear OS and configure open testing in Play Console first. Both lanes check that both destination tracks exist before building. They stage asset packs and build both signed bundles before uploading either.

Include `android` in the version’s platforms in `shared/release-notes/changelog.json`. Fastlane uses the same localized notes on both tracks, maps the 15 Play locales via `playLocales`, and rejects notes over 500 characters. Listing metadata and screenshots stay unchanged.

- `beta` uploads to `beta` and `wear:beta`. `release` uploads to `production` and `wear:production` without a prior beta.
- Both lanes reject `aab:` and `track:`. Fastlane subtracts the Wear OS offset of 100000 from Wear codes before choosing the next shared code across tracks (1 for an empty app).
- Use `validate_only:true` to upload for validation without publishing or `draft:true` to save drafts. Both flags apply to both bundles.
- Run one Android publisher at a time. Uploads are separate. If Wear OS fails after the phone upload, check Play Console before retrying because the phone release may already be committed.

```sh
just lane android beta validate_only:true
just lane android release draft:true
```

To reuse an existing phone beta, replace `CODE` with its Play version code.

```sh
just lane android promote version_code:CODE validate_only:true
just lane android promote version_code:CODE
```

The second command submits the entire matching beta release, including its localized notes, for full production rollout. It leaves Wear OS unchanged.

Check **Publishing overview** before submitting or retrying. Play can cancel an ongoing review and resubmit pending changes together. With managed publishing off, approval triggers publication. Fastlane reports an error if Play requires manual submission.

### Launcher and Play artwork

Run `just lane android branding` with ImageMagick installed to regenerate phone and Wear OS adaptive foregrounds from `fastlane/android/Muntathir-1024.png`. Android scales the xxxhdpi master for lower densities. The vector backgrounds match the master’s emerald gradient.

The same command exports `icon.png` (512 × 512) and `featureGraphic.png` (1024 × 500) in each Play locale’s `images` directory. All locales share the text-free App Store header design. The command runs locally and release lanes skip image uploads.

### Store screenshots

Start a dedicated Pixel 10 emulator at its native 1080 × 2424 and run `just android-packs`. The capture lane installs the debug and instrumentation APKs and copies the Hadith and Supplications libraries onto the emulator. `style` uses Android Studio's Pixel 10 skin and exports 1080 × 1920 Play images. Set `ANDROID_SERIAL` when several emulators are connected.

```sh
just lane android screenshots languages:ar,en,fa
just lane android style languages:ar,en,fa
```

Omit `languages` for all 15 locales (same on iOS). Review the eight PNGs in each locale's `images/phoneScreenshots`. Apple and Android styling share the scene list, headlines and compositor.
