# Internal TestFlight Release Guide

This guide explains how to upload RigCapture to TestFlight for fast internal lab testing.

## What This Setup Does

- Builds a signed Release IPA from `RigCapture.xcodeproj`.
- Uploads it to App Store Connect TestFlight.
- Uses App Store Connect API key authentication instead of storing an Apple ID password.
- Keeps external testing disabled by default, so this path is for internal testers only.

## What You Must Do Manually

### 1. Log In To Apple Developer / App Store Connect

Use the Apple ID that belongs to the Apple Developer Program:

```text
ldyisme@outlook.com
```

Open:

- <https://developer.apple.com/account>
- <https://appstoreconnect.apple.com>

Confirm the account can access the team:

```text
Team ID: 7PFV5LQYXG
Bundle ID: com.rigcapture.app
```

### 2. Create Or Confirm The App Store Connect App

In App Store Connect:

1. Go to **Apps**.
2. Create a new iOS app if RigCapture is not listed yet.
3. Use bundle ID `com.rigcapture.app`.
4. Use a temporary app name such as `RigCapture`.
5. Fill the required metadata enough for TestFlight processing.

Internal TestFlight builds do not need the external beta review path, but App Store Connect still needs the app record and basic compliance metadata.

### 3. Create An App Store Connect API Key

In App Store Connect:

1. Go to **Users and Access**.
2. Open **Integrations** / **Keys**.
3. Create an API key with a role that can upload and manage TestFlight builds, preferably **App Manager** for this app.
4. Download the `.p8` private key once.
5. Copy the values:
   - `Key ID`
   - `Issuer ID`
   - absolute path to the downloaded `.p8` file

Create a local file from the template:

```bash
cp fastlane/.env.example fastlane/.env
```

Edit `fastlane/.env`:

```bash
ASC_KEY_ID=YOUR_KEY_ID
ASC_ISSUER_ID=YOUR_ISSUER_ID
ASC_KEY_PATH=/absolute/path/to/AuthKey_YOUR_KEY_ID.p8
TESTFLIGHT_CHANGELOG=RigCapture internal lab build
```

Never commit `fastlane/.env` or any `.p8` file. They are ignored by `.gitignore`.

### 4. Log In To Xcode For Signing

Open Xcode:

1. Go to **Xcode > Settings > Accounts**.
2. Add `ldyisme@outlook.com` if it is not already there.
3. Select team `7PFV5LQYXG`.
4. Make sure Xcode can manage signing for `com.rigcapture.app`.

The first App Store archive may require Xcode to create or download an Apple Distribution certificate and App Store provisioning profile. The fastlane build lane passes `-allowProvisioningUpdates` so Xcode can do this, but the Apple account must already be logged in locally.

### 5. Create An Internal Testing Group

In App Store Connect:

1. Open the RigCapture app.
2. Go to **TestFlight**.
3. Create an internal testing group, for example `Lab Internal Testers`.
4. Add lab members as App Store Connect users first, then add them to this internal group.
5. Enable automatic build distribution for the group if App Store Connect offers that option, or manually add each uploaded build to the group.

Internal testers are App Store Connect users with access to the app. They are different from external testers. External testing may require Beta App Review; internal testing is the fast path.

## Install fastlane

This Mac's system Ruby may be too old for current fastlane. Use Homebrew fastlane locally:

```bash
brew install fastlane
```

```bash
fastlane doctor
```

## Upload Commands

Run from the repository root.

Check credentials and the latest TestFlight build:

```bash
fastlane doctor
```

Build a signed IPA without uploading:

```bash
fastlane build_beta
```

Build a signed IPA with an explicit build number without uploading:

```bash
BUILD_NUMBER=123 fastlane build_beta
```

Build and upload to internal TestFlight, waiting for processing:

```bash
fastlane beta
```

Upload an existing IPA and return immediately after upload:

```bash
fastlane beta_quick_upload
```

## Expected Flow For Lab Testing

1. You run `fastlane beta`.
2. fastlane reads the latest TestFlight build number and builds the IPA with the next number.
3. Xcode creates a Release archive and exports `build/fastlane/RigCapture.ipa`.
4. fastlane uploads the IPA to App Store Connect.
5. App Store Connect processes the build.
6. Internal testers install or update RigCapture from the TestFlight app.

## Troubleshooting

- `Missing required environment variable`: edit `fastlane/.env` or export the variable in your shell.
- `ASC_KEY_PATH does not exist`: use an absolute path to the `.p8` file.
- Code signing errors: open Xcode, log in to the Apple ID, select the team, and let Xcode manage signing once.
- App not found in App Store Connect: create the app record for `com.rigcapture.app`.
- Internal tester cannot be added: invite them as an App Store Connect user first, then add them to the internal group.
- Build uploaded but testers cannot see it: wait for processing, then add the build to the internal group or enable automatic distribution for the internal group.
