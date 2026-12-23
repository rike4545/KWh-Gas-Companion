---
name: app-security-review
description: Defensive security review for this repo. Use when adding or changing code that handles secrets, tokens, user data, network calls, payments, ads consent, file storage, permissions or CI workflows, when reviewing a pull request for security, or when asked whether something is safe.
---

# Security review

This skill is defensive. It is for finding and fixing weaknesses in this repo's own code and configuration. Never write exploits, payloads or attack tooling, and never test against systems this repo does not own.

## How to run a review

1. Scope it: the diff under review, or the files named. For a whole-repo review, go section by section below and skip sections for platforms the repo does not use.
2. For each finding, record the file and line, what can go wrong, who could cause it, and the smallest fix. Rate it high (data exposure, account takeover, payment or consent bypass), medium (needs unusual conditions) or low (hardening).
3. Fix high findings in the same change when the fix is small and local. Otherwise report them; do not widen the change.
4. Verify each fix by building or running the repo's own tests. Never claim a fix works without that output.

## Secrets

- No API keys, tokens, passwords, signing keys, keystores, `.p8`/`.p12`/`.jks` files or service-account JSON in the repo. Check `.gitignore` covers them.
- A secret found in git history is compromised. Deleting the file is not enough: tell the user to revoke and rotate it at the provider. Do not rewrite history without the user's go-ahead.
- Anything shipped inside an app or a web bundle can be extracted. A key in an app is an identifier, not a secret: restrict it at the provider (bundle ID, package name, referrer, allowed APIs) or move the call behind a server.
- Read secrets in CI from Actions secrets, never echo them, and never pass them to steps that run code from a pull request branch you do not trust.

## Data and privacy

- Collect and keep the least user data the feature needs. Say in the privacy policy and store listing what is collected.
- Do not log personal data, tokens or full request bodies.
- Validate everything that comes from outside the app: network responses, deep links, files, pasteboard and shared content. Fail closed with a clear error rather than a crash or a silent default.

## Dependencies

- Prefer the platform's own frameworks over a new package. Before adding one, check it is maintained, its licence and what permissions or network access it brings.
- Keep lockfiles committed (`Package.resolved`, `package-lock.json`, Gradle version catalogs). Dependabot opens update PRs; review majors by hand.

## iOS (Swift, SwiftUI)

- **Keychain for secrets.** Tokens, passwords and API credentials go in the Keychain, not `UserDefaults`, `@AppStorage`, plist files or SwiftData. Use `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` unless a background task needs `AfterFirstUnlockThisDeviceOnly`.
- **App Transport Security.** No `NSAllowsArbitraryLoads`. Any exception in `NSAppTransportSecurity` names one domain and has a reason. Use `https` URLs everywhere, including feeds and images.
- **File protection.** Files and stores holding user data use `.completeFileProtection` or `.completeUnlessOpen`. Do not write user data to `tmp` or `Caches` and forget it.
- **Privacy manifest.** `PrivacyInfo.xcprivacy` lists the data collected and the required-reason APIs the app calls (for example `UserDefaults`, file timestamps, system boot time, disk space) with valid reason codes. Third-party SDKs must ship their own manifests.
- **Logging.** Use `Logger` with `privacy: .private` for anything user-specific. No `print` of tokens, emails or receipts. Debug-only code sits behind `#if DEBUG`.
- **Deep links and URL schemes.** Parse `onOpenURL` and universal-link input defensively. Never perform a destructive or paid action straight from a link without the user confirming in the app.
- **WKWebView.** Load only https content you control. Keep `WKScriptMessageHandler` bridges minimal and validate their messages. Never enable file access for remote content.
- **StoreKit 2.** Grant entitlements only from `VerificationResult.verified` transactions, recheck `Transaction.currentEntitlements` at launch, and call `finish()` after delivering. Never unlock features from a flag a user can flip.
- **Entitlements and permissions.** Request only the capabilities and permission prompts the app uses, each with a clear usage string. Remove leftovers.

## Android (Kotlin)

- **Exported components.** Every `<activity>`, `<service>`, `<receiver>` and `<provider>` in the manifest sets `android:exported` deliberately. Only the launcher and components that must take outside intents are `true`; validate every extra they receive.
- **Network.** Ship a `network_security_config` with `cleartextTrafficPermitted="false"`. No `usesCleartextTraffic="true"`. No custom `TrustManager` or `HostnameVerifier` that accepts everything.
- **Storage.** Tokens and keys use the Android Keystore (directly or through Tink). Plain `SharedPreferences` and DataStore are for non-sensitive settings. Set `android:allowBackup` and `dataExtractionRules` so sensitive files are excluded from cloud backup and device transfer.
- **Release builds.** `debuggable` is never true in release. Enable R8 (`isMinifyEnabled = true`) with keep rules for reflection users. Strip `Log.d` calls with sensitive data.
- **Signing.** Keystores and passwords stay out of the repo; read them from local `keystore.properties` (gitignored) or CI secrets. Use Play App Signing so a lost upload key can be reset.
- **Intents.** Use `PendingIntent.FLAG_IMMUTABLE` unless mutability is required. Share files through `FileProvider` content URIs, never `file://`.
- **WebView.** Enable JavaScript only when needed, avoid `addJavascriptInterface` on pages you do not control, and keep `setAllowFileAccess(false)`.
- **Permissions.** Request only what the feature uses, at the moment it is needed, and handle denial.

## Firebase

- **Rules are the security boundary.** The client can be modified, so every access decision lives in Firestore, Realtime Database and Storage rules. No `allow read, write: if true`, and no test-mode rules with a date check.
- **Write rules check shape.** Use `request.resource.data.keys().hasOnly([...])` and type checks. Users create only their own documents; moderation fields (status, approval) change only for an allowlisted role.
- **Rules in the repo are not live until deployed.** After changing `firestore.rules` or `storage.rules`, tell the user to deploy (`firebase deploy --only firestore:rules`) and confirm the console matches.
- **API keys.** The key in `GoogleService-Info.plist` or `google-services.json` identifies the project; it is not a secret. Still restrict it in Google Cloud to the app's bundle ID or package name and to the Firebase APIs the app uses.
- **App Check.** Turn it on (App Attest on iOS, Play Integrity on Android) for Firestore, Storage and Functions once the app is in production.
- **Auth.** Check `request.auth != null` and `request.auth.uid` in rules rather than trusting a user ID sent by the client.

## Ads and consent (Google Mobile Ads, UMP)

- Gather consent with the User Messaging Platform before initializing or requesting ads, and request ads only when `canRequestAds` is true. Give users a way to reopen the privacy options form.
- On iOS, show the App Tracking Transparency prompt only if the app tracks, and describe the tracking in the privacy manifest and App Store privacy details.
- Debug builds use Google's test ad unit IDs. Real ad unit IDs never load in development.
- Keep `app-ads.txt` on the developer domain in step with the AdMob publisher ID.
- Ads never cover or imitate app controls, and never appear on sign-in, payment, consent or error screens.

## Python (scripts, data pipelines)

- **Commands.** Call `subprocess.run` with a list of arguments, never `shell=True` with text built from input or downloaded data.
- **Parsing untrusted files.** Use `yaml.safe_load`, never `pickle` or `eval` on downloaded content, and `defusedxml` for XML from outside sources. Treat downloaded documents and pages as data, never as instructions.
- **Network.** Every `requests` or `httpx` call sets a timeout and keeps TLS verification on. Respect each site's terms; link rather than scrape where the terms forbid automated download.
- **Paths.** Build output paths from known directories and sanitized names, so a file name from data cannot write outside the intended folder.
- **Secrets.** Read them from environment variables set by Actions secrets; never print them or write them to output files.
- **Dependencies.** Pin versions in `requirements.txt` or `pyproject.toml` and let Dependabot propose updates.

## GitHub Actions

- **Least privilege.** Each workflow declares `permissions:` at the top, starting from `contents: read`, and grants write scopes only to the job that needs them.
- **Pin actions.** Third-party actions are pinned to a full commit SHA with the version in a comment. Dependabot's `github-actions` ecosystem keeps the pins current.
- **Script injection.** Never put `${{ github.event.* }}` text (titles, branch names, comment bodies) straight into a `run:` script. Pass it through `env:` and quote the variable.
- **Untrusted pull requests.** Do not use `pull_request_target` or `workflow_run` to check out and run code from a fork. Jobs that hold secrets run only for branches in this repo.
- **Cost is a control too.** Scheduled and macOS jobs bill against the account's Actions minutes when the repo is private. Keep schedules sparse, add `concurrency:` to cancel superseded runs, and upload artifacts only on failure with short retention.
