# Fastlane TestFlight Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a safe local fastlane workflow for building RigCapture and uploading internal-only TestFlight beta builds.

**Architecture:** Keep App Store Connect credentials outside git and read them from environment variables. Use Xcode automatic signing locally for the first TestFlight path, then build a Release IPA and upload it with App Store Connect API key authentication.

**Tech Stack:** Xcode project, fastlane Ruby DSL, App Store Connect API key, TestFlight Internal Testing.

---

### Task 1: Add Version Settings

**Files:**
- Modify: `project.yml`
- Modify: `RigCapture.xcodeproj/project.pbxproj`
- Modify: `RigCapture/App/Info.plist`

- [x] Set `MARKETING_VERSION` to `0.1.0` and `CURRENT_PROJECT_VERSION` to `1`.
- [x] Change Info.plist to use `$(MARKETING_VERSION)` and `$(CURRENT_PROJECT_VERSION)`.
- [x] Verify with `xcodebuild -showBuildSettings -project RigCapture.xcodeproj -scheme RigCapture -configuration Release`.

### Task 2: Add fastlane Configuration

**Files:**
- Create: `fastlane/Appfile`
- Create: `fastlane/Fastfile`
- Create: `fastlane/.env.example`
- Modify: `.gitignore`

- [x] Use Homebrew fastlane for this local machine without committing private credentials.
- [x] Add lanes for `tests`, `build_beta`, `beta`, `beta_quick_upload`, and `doctor`.
- [x] Validate lane syntax with `ruby -c fastlane/Fastfile`.

### Task 3: Document Manual Apple Login Steps

**Files:**
- Create: `docs/testflight-internal.md`
- Modify: `README.md`
- Modify: `docs/README.zh-CN.md`

- [x] Document App Store Connect app creation, API key creation, Xcode account login, internal tester group setup, and local commands.
- [x] Make clear that `.p8` files and `fastlane/.env` are private and ignored.

### Task 4: Verify and Commit

**Files:**
- All changed files.

- [x] Run syntax and Xcode settings verification.
- [x] Confirm git status only contains intended files.
- [ ] Commit and push the fastlane setup.
