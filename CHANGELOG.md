# Changelog

All notable changes to the OctetSDK for iOS are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project adheres to [Semantic Versioning](https://semver.org/).

## [4.0.0] — 2026-12-24

> Major release, in lockstep with Android 4.0.0. Read _Changed (breaking)_ before upgrading,
> or the upgrade guide on octetproof.com.

### Changed (breaking)
- **Update `octet-verify` to 1.11.0 before you ship this version.** Every proof now commits
  the licence it was made under. Verifiers at 1.10 and older report every 4.0 proof as a
  semantic-binding failure. 1.11.0 also verifies 3.x proofs, so update it first. The current
  release is 1.16.1.
  `Octet.verify` on the device already handles it.
- **`BootstrapReason` has a new case, `licenseIdNotCanonical`.** `Octet.start` fails with it
  when the licence it activated can't be committed into proofs. Contact Octet support if you
  see it. A `switch` over `BootstrapReason` without a default branch no longer compiles.
- **`OctetRegion.Shape` and `ProofRegion` have new cases.** A `switch` over them without a
  default branch no longer compiles. Add the cases or a default branch.
- **Background proofs are on by default.** The SDK keeps working while your app is closed when
  your app has the `location` background mode, the Always usage string and the person's Always
  grant. Without them it works only while your app is open and `Octet.start` logs a warning
  naming what is missing. Call `Octet.start` early at every launch. To turn it off, set
  `OctetConfig(background: .off)`. See "Working while your app is closed" in INTEGRATION.md.

### Added
- **Verdict categories.** Where Octet has enabled the assurance tier for your licence,
  `LocationProof.verdictCategory` and `ProofVerification.verdictCategory` give the signed tier
  as a category from 1 (`CONTRADICTED`) to 5 (`HIGH`), and JSON adds `verdict_category`. The
  proof itself is unchanged. Don't present level 1 or 2 to a person as an accusation. See
  "Verdict categories" in INTEGRATION.md.
- **`OctetRegion.cellSet(cells:)`** with the `S2Cell` type: a canonical set of S2 cells as a
  query region. `isWithin` and `isOutside` answer it on the device with a fresh proof.
- **Subdivisions answer worldwide.** Subdivision questions answer at the first level of
  ISO 3166-2 in every country that has one (for example `GB-ENG`, French regions, German
  states), decided on the device, the same way in direct and gateway mode. They used to answer
  only in the United States. An overseas territory answers its own subdivision code (for
  example `FR-NC` for New Caledonia), and its country answer stays the territory's own code.
- **Two more diagnostic counters.** When telemetry is on, the SDK also counts whether its
  built-in border map agrees with the country it resolved, and whether the first position after
  an app restart is consistent with the last one. Fixed labels only, no coordinates and no
  country codes. They are diagnostic signals like the others in "Usage telemetry" in
  INTEGRATION.md, so `flagsEnabled = false` turns them off.

### Changed
- **City, circle and box claims no longer reveal where the device is.** A proof's claimed region
  is now a fixed area that contains the device, not an area centred on it. If you show the claim
  on a map, label it as an area, not as the user's position. A circle query near the edge of its
  circle answers `.indeterminate` more often. Small circles bottom out at about 50 m:
  `contains(center:tol:)` and circle queries can't confirm a radius much below that (more when
  the fix is less accurate), and answer unknown instead.
- **A city query now answers unknown instead of no.** `isWithin(.city(name:))` returns
  `.indeterminate`, because a proof does not name the city the device is in. Treat it as
  unknown, not as outside.
- **Assurance tiers now mean the same on iOS and Android.** An iOS proof is still
  `PLAUSIBLE` at best; no change is needed in your code.
- **Jailbroken devices are handled the same on iOS and Android.** A jailbreak found on the
  device no longer refuses a proof by itself. The proof is still issued at a lower assurance,
  and the SDK refuses with the tampering reason only when other evidence confirms it, or when a
  hooking tool is injected into your app. If your
  app must deny every jailbroken device, enforce that in your own policy.
- **Release downloads are verified with cosign 3 or later.** The checksum signature is now
  one `SHASUMS256.txt.sigstore.json` bundle instead of a `.sig` and `.pem`, and each release
  adds signed SLSA build provenance for the framework. If you verify downloads by hand, update
  your commands from "Verifying your OctetSDK download" in INTEGRATION.md.
- **`ConfidenceSummary.overallScore` is no longer deprecated, and is always `0` in this
  release.** It stays in the API so code that reads it keeps working, whatever your licence
  enables. `toStr()` prints no `conf=`.
- **`verifyOnline` accepts a Play Integrity token up to 65 minutes old** when the
  token is tied to the key that signed the proof, which every token from this SDK
  version is. A token with no key tie is still held to `VerifyOptions.maxAgeSeconds`.
  The proof's own freshness limit is unchanged.
- **Ellipse queries answer `YES` or `NO`.** `isWithin`, `isOutside` and `contains` with an
  `OctetRegion.ellipse` whose axes differ used to answer `INDETERMINATE` with reason
  `notYetReleased`. They now answer `YES` or `NO`, and `INDETERMINATE` when the proof can't
  settle the question.
- **A `forceFresh` proof reflects the device at the moment you ask.** The SDK runs its location
  checks again after your call, so the proof carries the current cell network, Wi-Fi and
  airplane-mode state, not the state from up to a minute before. This usually adds less than a
  second. When no check made after your call completes within about 10 seconds, the answer is
  `INDETERMINATE` with reason `noFix`.
- **Licence terms.** This release ships under the Octet mobile SDK terms v01.04.2027:
  https://octetproof.com/terms/mobile/v01.04.2027/
- **A subdivision answer needs 1.5 km of clearance from an internal border** (was 400 m).
  Near the border between two subdivisions of the same country, a subdivision question answers
  `INDETERMINATE` until the device's accuracy area is at least 1.5 km from that border. US state
  questions near a state line return this answer more often. Country answers are unchanged.
- **The SDK is larger.** A larger border map for worldwide subdivisions adds about
  6 MB to an iOS app.
- **With `background` set to `.off`, the SDK stops when your app leaves the screen**, even if
  your app keeps running there for its own reasons (its own background location or audio),
  and starts again when your app is back. While it is stopped, asking for a proof returns a
  cached proof, `staleFix` when the cached proofs are older, or `noFix` when there is none or
  you pass `forceFresh`. A proof already being made when your app leaves the screen is
  finished.
- **TLS pins.** With `enableCertPinning` on, the SDK pins the certificates of Octet's own
  hosts, so connections to them through a TLS-inspecting proxy fail. 4.0.0 also matches
  Octet's backup pin, so a certificate change on Octet's side no longer breaks pinned
  connections. If you turned pinning on, upgrade.

### Deprecated
- **`OctetRegion.polygonSet(cells:)` and `RegionBuilder.polygonSet`.** Use `cellSet` with S2
  cells for new code. Existing code keeps working: `polygon_set` regions still decode, and
  verifiers keep accepting them.

### Removed
- **`Octet.creditStatus()` and `CreditStatus`** (deprecated in 3.1.0). To learn that your
  account accepts no new devices, handle
  `LicenseError.bootstrapFailed(reason: .newDevicesBlocked(upgradeUrl:))` from `Octet.start`
  and show its `upgradeUrl`. Usage reporting itself is unchanged and never blocks a proof.
- **`OctetConfig.licenseKey`** (deprecated in 3.1.0). Remove the `licenseKey:` argument from your
  `OctetConfig(...)` call. Activation is unchanged.
- **`spoofingRiskScore`, `sensorContributions` and `flags` on `ConfidenceSummary`** (deprecated
  in 3.1.0). `toJson()` and `toJsonl()` no longer write `spoofing_risk_score` or `flags`. Remove
  code that reads them.
- **`VerifyOptions.requireVerdict` and `RequiredVerdict`** (deprecated in 3.1.0). `Octet.verify`
  no longer adds a `verdict-required` check. Where the assurance tier is enabled for your
  licence, read `ProofVerification.spoofingVerdict` and refuse the tiers you don't accept.

### Security
- **The released xcframework no longer writes the SDK's internal diagnostic log
  to the device.** The message text was already marked private, but the category
  stayed readable and warnings and errors were stored on the device. Only a
  debug build of the SDK writes that log now.

### Known limitations
- **What a proof can answer.** Circle, ellipse, box and city-level answers at `PLAUSIBLE`
  need `OctetConfig.advanced.acceptPlausibleContainment = true`, otherwise they answer
  `INDETERMINATE` (`insufficientPrecision`). Subdivision questions in 43 countries
  answer `INDETERMINATE` (`regionUnresolved`). The upgrade guide lists them. City questions by name answer `INDETERMINATE`
  (`noProofAtResolution`): ask with a circle around the city instead. A circle smaller than
  the proof's claimed area, which grows as location accuracy drops, answers `INDETERMINATE`
  (`noProofAtResolution`). See the upgrade guide.

## [3.1.2] — 2026-11-10

> Patch release, in lockstep with Android 3.1.2.

### Changed
- **Framework packaging.** The iOS framework is now a dynamic framework that Xcode embeds and
  signs with your app. No change to the public API or to how you integrate.

## [3.1.1] — 2026-11-10

> Patch release, in lockstep with Android 3.1.1.

### Changed
- **Framework packaging.** Internal packaging changes to the iOS framework. No change to the
  public API, to proofs, or to how you integrate.

## [3.1.0] — 2026-11-09

> Minor release, in lockstep with Android 3.1.0.

### Added
- **Offline `Octet.verify` can check your session nonce.** Pass the `sessionNonce` you
  asked for the proof with as `VerifyOptions.expectedSessionNonce` (`Data?`). The new
  `session-binding` check fails a proof made for a different nonce, or for none, so a
  proof captured from another session can't be replayed to you. Without the option the
  check reports not checked and verification is unchanged. Making sure each nonce is
  used only once is still up to you.
- **License lines you can act on, in the device log.** Every `Octet.start` logs
  which license mode it took (category `OctetLicense`): sandbox when
  `sandboxBypassToken` is set, production otherwise. It warns when the SDK
  version is deprecated or the license stops working within 30 days, and when
  `Octet.start` throws a `LicenseError` it logs the case and what to fix. No line
  carries coordinates, device identifiers or your sandbox token. See "Log output"
  in INTEGRATION.md.
- **Content commitments.** `content` on `isWithin`, `isOutside` and `contains` signs a
  commitment to your content into the proof. The content stays on the device unless you ask
  the SDK to upload it. Caller content is off until Octet enables it for your licence.
  Until then, a query with `content` returns `indeterminate` with reason
  `callerContentNotEnabled`. See "Content commitments" in INTEGRATION.md.
- **`Octet.hashContent`** hashes a file of any size before the proof call.
- **`VerifyOptions.callerMetadata`** and **`requireCallerMetadata`** check a commitment on the
  device.
- **Uploads of committed content to your storage.** Set `upload: true` on a `ContentItem` (or
  `uploadFrom` on a `digest` item) and register `Octet.setContentUploadProvider`, which returns
  an upload target from your backend for each attempt, such as a pre-signed URL. Octet stores
  none of the bytes. `Octet.setContentUploadListener` and `Octet.contentUploads(proofId:)`
  report each item's state. Forward background URL session events to
  `Octet.handleBackgroundUploadEvents`. See "Uploading content to your storage" in
  INTEGRATION.md.

### Changed
- **Proofs use semantic binding v3.** Each proof also signs the region it was asked about,
  so your verifier can read the device's signed inside or outside answer for that region. If
  your backend verifies proofs with `octet-verify`, upgrade it to 1.5.0 or later before you
  ship this version. Older verifiers fail every proof it makes. `Octet.verify` on the device
  already handles it.
- **A licence that is withdrawn or expires stops the running session.** Predicates then
  return `indeterminate` with reason `licenseInactive` and make no proof, and
  `licenseStatus.state` reads `.revoked` or `.expired`. The next `Octet.start` throws a
  `LicenseError`. Handle the new cases `LicenseState.revoked` and `licenseInactive` in any `switch`
  over these types.
- **`BootstrapReason.appPendingContested`**: a typed startup failure when another licence
  claims the same app and your pending registration lost that claim. Register the app again,
  or contact Octet support.
- **Positions at sea next to Crimea, Sevastopol and the other occupied Ukrainian regions
  resolve to Ukraine.** Within 22 km of their coast, the country is `UA` and the region is that
  Ukrainian region, never Russia.
- **No confidence score or assurance tier by default.** Verdicts and proofs now report
  neutral confidence values (`0`, empty), `spoofingVerdict` is `UNSPECIFIED`, and
  `toStr()` prints no `conf=`. `Octet.verify` reports no tier and ignores `requireVerdict`
  (its check reports "not checked"). The answer (`result`, `level`, `reason`) is unchanged.
- **`CheckStatus` has a new case, `inconclusive`.** A `switch` over `CheckStatus` without a
  default branch no longer compiles. Add the case or a default branch.
- **`isAuthentic` is false when a check is `INCONCLUSIVE`.** Only the content check can be
  inconclusive, so nothing changes unless you pass `callerMetadata`.

### Deprecated
- **`Octet.creditStatus()` and `CreditStatus`.** It always reports `overQuota` as false. To
  learn that your account accepts no new devices, handle
  `LicenseError.bootstrapFailed(reason: .newDevicesBlocked(upgradeUrl:))` from `Octet.start`.
  Both will be removed in the next major release.
- **The confidence score fields and `VerifyOptions.requireVerdict`.** `overallScore`,
  `spoofingRiskScore`, `sensorContributions` and `flags` on `ConfidenceSummary`, and
  `requireVerdict`, are deprecated and will be removed in the next major release.
- **`OctetConfig.licenseKey`.** `Octet.start` doesn't use it, so leave it out:
  `OctetConfig()` needs no arguments. Code that still passes `licenseKey:` builds
  with a deprecation warning. The field will be removed in the next major version.

### Fixed
- **The first proof after `Octet.start` waits for the SDK instead of failing.** A fresh proof
  asked for right after start used to return `noFix` straight away while positioning warmed
  up. It now waits up to 30 seconds for a usable fix, so allow for this if your app
  times out its first call.
- **Country proofs work with Precise Location off.** When a user turns Precise Location
  off, iOS reports locations a few kilometres wide, and the SDK used to return
  `noFix` for every proof. Country proofs now work wherever the whole accuracy area is
  inside the country; finer levels return `insufficientPrecision` with the best
  achievable level.
- **Proofs you ask for after a pause are uploaded again.** An upload challenge is
  valid for about 5 minutes, and the SDK keeps one ready in advance. An app that asked
  for proofs less often than that found the prepared challenge expired, so those proofs
  weren't uploaded. A proof you ask for now fetches a fresh challenge first when needed
  (waiting at most 3 seconds). Background proofs are unchanged.
- **Proof uploads ride out a busy or unavailable server.** When your proof upload
  endpoint answers `503` or `429`, the SDK now waits as the `Retry-After` header asks
  (at most 60 seconds per wait) and keeps retrying until shortly before the upload
  challenge expires (about 5 minutes), instead of dropping the proof after three quick
  retries. Other errors are handled as before.
- **`OctetConfig.advanced.logLevel` now takes effect.** It was never applied, so
  the SDK's public log ran at its default level whatever you set. Sinks you add
  with `PublicLog.shared.addSink(_:)` keep receiving lines.
- **`Octet.start` throws a `LicenseError` on a device without App Attest.** It
  threw the system error instead, so `catch let e as LicenseError` missed it. It
  is now `.bootstrapFailed(reason: .attestationInvalid)`.
- **The privacy manifest declares coarse location for Analytics as well as App
  Functionality.** Update your App Store privacy details to match.

## [3.0.0] — 2026-10-09

> Major release, in lockstep with Android 3.0.0. Read _Changed (breaking)_ before upgrading.

### Changed (breaking)

- **Usage reporting is always on.** The SDK sends one usage record per device per day. It
  carries no location, no proof data and no user identity, and it never delays a proof.
  Setting `creditServiceUrl` no longer turns it off. See "Usage reporting" in
  INTEGRATION.md.
- **A pinned `claimedRegion` must be an assigned ISO 3166 code.** Any other value produces
  no proof.

### Added

- **`TransportPolicy`** (`OctetConfig.advanced.transport`) sends all of the SDK's network
  calls through a gateway you run, or through Octet's hosted gateway. Direct mode, the
  default, is unchanged. See "Routing all SDK traffic through your own gateway" in
  INTEGRATION.md for the options, the route table and reference configs.
- **`LocationProof.spoofingVerdict`**: the proof's assurance tier, also `spoofing_verdict`
  in the proof JSON. Read it to decide what a `YES` is worth.
- **`VerifyOptions.requireVerdict`**: `Octet.verify` fails a proof below the tier you
  require, matching `octet-verify --require-verdict`.
- **`OctetConfig.advanced.acceptPlausibleContainment`** (default off) lets `contains(...)`
  and disc queries answer from a `PLAUSIBLE` proof.
- **`BootstrapReason.newDevicesBlocked`**: a typed startup failure when the account accepts
  no new devices. Open its `upgradeUrl` exactly as received.

### Changed

- The first proof after `Octet.start` can wait up to 30 s for startup to finish instead of
  returning `noFix`. Allow for this if your app times out its first call.
- If you verify proofs yourself with `octet-verify`, use 1.5.0 or later.
- If you turned on `enableCertPinning` with 2.0, upgrade to 3.0, which carries updated pins.

## [2.0.0] — 2026-09-09

> Major release, in lockstep with Android 2.0.0. Two things make it major.
> First, **how the SDK activates has changed**: at `Octet.start` it now proves the
> running app instance with **Apple App Attest** and obtains its licence by
> attested bootstrap, replacing the pasted-license-key activation step. Second, the
> proof surface grows — a public on-device **verifier** (`Octet.verify`), a public
> teardown (`OctetSdk.close()`), a cache-bypass (`forceFresh`) — and
> **semantic-binding v2 becomes the default proof form**. **Read _Changed (breaking)_ before upgrading:** beyond the
> activation change, one JSON flag spelling changed, and two verdicts now refuse
> where they previously returned a misleading positive.
>
> _Released 2026-09-09._

### Changed (breaking)

- **Attested activation replaces the license-key flow.** `Octet.start` no longer
  activates by sending a pasted license key to an activation endpoint. It now
  proves the running app instance with **Apple App Attest** and bootstraps its
  licence from the backend. A host that cannot attest — the simulator, CI, or a
  locally built debug app — sets `OctetConfig.sandboxBypassToken` and bootstraps
  through the sandbox path instead; a device with neither attestation nor a sandbox
  token fails closed. `OctetConfig.licenseKey` remains a field for now but is no
  longer the credential that activates the SDK. **This is an integration-level
  change:** an app that relied on a license key alone must be provisioned for App
  Attest (or carry a sandbox token for non-device builds).

- **`confidence.flags` values in `toJson()` / `toJsonl()` are now `UPPER_SNAKE`.**
  iOS emitted Swift case names where Android emitted upper-snake, in an output
  documented as wire-stable — so the same flag read differently depending on which
  platform produced it.

  | Before (iOS) | Now (both platforms) |
  |---|---|
  | `unspecified` | `UNSPECIFIED` |
  | `vpnActive` | `VPN_ACTIVE` |
  | `airplaneMode` | `AIRPLANE_MODE` |
  | `uncertaintyHigh` | `UNCERTAINTY_HIGH` |

  **Migration:** affects only callers parsing `toJson()` / `toJsonl()` on iOS. The
  typed `ConfidenceSummary.flags` is unchanged, as is `toStr()`. Android is
  unaffected — it already emitted these spellings.

### Added

- **`Octet.verify(...)` — public on-device proof verification.** An offline
  verifier that checks a proof's signature, freshness, semantic binding, and
  hardware-attestation anchoring, and returns a grouped, human-readable result
  naming every check that ran and every check that could not — and why. It makes no
  network call and needs no backend, so a relying party can reach a local trust
  decision, or triage a proof before forwarding it. The authoritative end-to-end
  verifier remains the standalone `octet-verify` CLI; `Octet.verify` runs the same
  checks in-process.

- **Hardware-attestation anchoring in the verifier.** `Octet.verify` can anchor a
  proof's device key to the platform hardware root — Apple's App Attest root — so a
  verified proof carries evidence it came from a genuine app instance on genuine
  hardware, not merely that its signature checks out.

- **`OctetSdk.close()` — public teardown.** Stops all SDK activity — location
  monitoring, the background heartbeat, any in-flight upload — and releases the
  handle, so a host that needs the SDK for only part of its lifecycle can shut it
  down cleanly rather than leave it running. Idempotent.

- **`forceFresh` on `isWithin` / `isOutside` / `contains`.** An optional flag that
  bypasses the short-lived proof-reuse cache and forces a freshly measured proof
  for this call — for a caller that needs a just-now measurement rather than a
  buffered one. Omitted (the default), behaviour is unchanged: the cache is
  consulted.

- **`regionFromJson`.** The inverse of `OctetRegion.toJson()` / `toJsonl()`:
  decodes the same stable tagged shape the forward direction emits, round-tripping
  every factory. It exists so a non-native caller — React Native, a server payload,
  a stored region — can hand a region across a language boundary without
  re-modelling seven shapes on the far side.

  Input is treated as untrusted, so unlike the region factories it always throws
  `OctetRegion.DecodeError` on malformed, missing, wrong-typed or out-of-range
  input, and never traps. `disc` has no tag of its own (it round-trips through
  `ellipse`), and H3 cells are hex strings rather than JSON numbers, because an H3
  index exceeds the exact-integer range of a JSON number.

- **`decisionRef` on `isWithin` / `isOutside` / `contains`.** An optional opaque
  decision identifier (host-minted, ≤256 chars) that binds a generated proof to one
  specific authorization decision, letting a relying party fetch and trust a proof
  for exactly that decision. Additive and backwards-compatible: the default `nil`
  is unchanged behaviour and the upload envelope stays `schema_version: 2`.

- **Remote configuration — `sdk.flags`.** A read-only surface: `getBoolean` /
  `getInt` / `getString(key, default)` and `getAssignment(experiment)`, backed by a
  signed bundle fetched at `start()` and refreshed on each heartbeat, cached
  last-good. Default-on via `OctetConfig.flagsEnabled`. Entirely fail-safe — a
  disabled subsystem, no bundle, or an unknown or wrong-typed key all return the
  default you supplied.

- **New refusal reason `regionUnresolved`.** Returned when a region genuinely
  cannot be resolved at the required confidence — an honest "couldn't measure",
  deliberately distinct from a detected spoof.

### Changed

- **semantic-binding v2 is now the default proof form.** A proof now binds its
  semantic fields — level, region type, integrity status, and the position-
  commitment geometry — under the v2 scheme by default, hardening it against
  post-hoc field edits. A current `octet-verify` accepts both the v1 and v2 forms;
  verifying a v2 proof needs an up-to-date verifier.

- **The App Attest assertion binds the Secure-Enclave signing key.** The iOS App
  Attest assertion now commits to the device's Secure-Enclave signing key, tying
  the attested app instance to the exact key that signs its proofs.

- **Telemetry hardened.** The optional anonymous usage counters — on by default, no
  location data, unchanged in shape since 1.1.0 — are now encrypted at rest on the
  device, their upload sample rate can be tuned by remote configuration, and a
  fresh install no longer uploads a report before its first activity. Disable all
  of it with `OctetConfig.telemetryEnabled = false`.

- **A country or subdivision proof now claims where the device *is*, not what was
  *queried*.** `isWithin(country("XX"))` previously stamped the queried region into
  the proof's claim, which made a decision-bound country predicate able to answer
  only `YES`. The claim is now derived from the estimate, with granularity clamped
  to the query — never finer, so no street-level geometry leaks out of a country
  predicate — and decision binding moves entirely onto `challenge_decision_ref` and
  `region_ref`.

  **Expect more refusals at first.** A country-level decision whose honest claim
  differs from the queried country now fails closed. That is the intended
  behaviour, not a regression: the previous answer was tautological.

### Security

Brief — each hardens a case that previously produced a misleading positive:

- **A software-simulated location is refused, not proven** — such a fix now yields
  `INDETERMINATE` with `mockLocationDetected`, never a positive proof. An external
  GPS accessory is still treated as legitimate.
- **An unavailable cross-check no longer counts as agreement** — a corroborating
  signal that cannot be measured is recorded as unverifiable, not as confirmation.
- **Refusal reasons distinguish adversarial from benign** — a detected spoof
  carries an adversarial reason (`mockLocationDetected`, `spoofingDetected`,
  `tampering`, `attestationFailed`), machine-distinguishable from the benign
  couldn't-measure reasons, so a policy layer can treat them differently.
- **IP geolocation is no longer promoted to a country anchor** — an IP-derived
  country no longer stands in for a measured one.

### Fixed

- **`toJson()` / `toJsonl()` now emit the real proof.** Both platforms emitted a
  placeholder in place of `proof` and `confidence`, so a JSON consumer received a
  `YES` verdict carrying no proof bytes at all. `proof` now carries `id`, `level`,
  `timestamp_ms`, `sdk_version`, `platform`, `confidence`,
  `position_commitment_b64` and `proof_bytes_b64`, and `achievable_level` is now
  emitted at the top level. `claimedRegion` stays absent — it already travels
  inside the proof bytes. No typed API change.

- **A decision-bound call no longer returns a proof minted without that decision.**
  `isWithin` / `isOutside` / `contains` with a `decisionRef` could return a
  buffered, non-decision-bound proof, so no decision-scoped proof was ever
  uploaded and a relying party's fetch-by-decision found nothing and denied. The
  freshness buffer is now consulted only when neither a session nonce nor a
  decision reference is set.

- **`Octet.start` no longer stalls the main thread during device attestation.** The
  attestation step now runs off the main actor, so a slow attestation can no longer
  cause an app-not-responding hang at launch.

- **The first proof upload after a fresh activation is reliable.** A transient
  device-identity mismatch that could make the very first upload retry once before
  succeeding is resolved, so the first proof uploads cleanly.

- **The activation bearer is refreshed against its real expiry.** The SDK assumed a
  ~24 h window against a backend token that actually lives ~1 h, so authenticated
  calls could be rejected with `401` after the first hour of a session. The SDK now
  honours the token's real expiry, treats it as expired 30 s early, and refreshes
  at a cadence derived from that lifetime. Sessions established before this change
  fall back to the previous behaviour, so upgrades are seamless.

## [1.2.1] — 2026-08-03

> **Security hotfix, released in lockstep with Android 1.2.1.** No new features and
> **no change to the proof wire format, proof semantics, trust levels, or verdict
> codes** — a 1.2.1 proof means exactly what a 1.2.0 proof means. The binary
> hardening in 1.2.1 is Android-specific (the iOS framework is pure Swift); iOS ships
> 1.2.1 to stay version-aligned and to remove `OctetConfig.debugMode`. **All consumers
> should upgrade**; 1.0.0 / 1.1.0 / 1.2.0 are deprecated.
>
> _Release date stamped at tag time._

### Removed (breaking)

- **`OctetConfig.debugMode` (added in 1.2.0).** Removing it restores the safe default
  in which a released SDK does not surface internal diagnostics through the host app.
  **Breaking** for anyone who set it — the field existed for only one release.

### Deprecated

- **All releases before 1.2.1 are deprecated in favour of 1.2.1** — the four
  `0.0.x-alpha` previews and `1.0.0`, `1.1.0`, `1.2.0`, released in lockstep with
  Android 1.2.1. Their downloadable artifacts have been **removed from the GitHub
  release pages** for security; a build pinned to an old version must move to
  **≥ 1.2.1**.

## [1.2.0] — 2026-07-29

> Feature release on top of 1.1.0. Backwards-compatible, drop-in upgrade: the
> public API additions are additive and the proof wire format is a strict superset
> of 1.1.0 — a proof made without a session nonce is byte-identical, and the new
> optional session-binding stage is ignored (NOT-CHECKED) by a 1.1.0 verifier.
> **Enforcing** session-binding needs octet-verify ≥ 1.2.0. Two other additions
> ship **inert** (SDK-version upgrade gating; the `creditServiceUrl` hook) —
> present but with no runtime effect until their backends turn them on — so
> upgrading changes nothing for existing integrations.

### Added

- **Verifier hardware-root bootstrap — `Octet.attestationEnrolmentBundle()`.**
  Returns this device key's `AttestationEnrolmentBundle` (`jsonString()` /
  `protoData()`), carrying the App Attest object, its nonce, and a matching
  assertion. Hand it to a verifier's enrolment step so the verifier can establish
  this device's hardware root **without** waiting for the once-per-key attestation
  object to arrive on a submitted proof — useful for a freshly-deployed, scaled,
  or migrated verifier. Cheap and local (a Keychain read, no network); returns
  `nil` until the device key has been attested (first proof of the install).
- **SDK version reporting + upgrade gating.** The SDK now reports its version and
  platform on every backend request. Two new surfaces:
  `LicenseError.upgradeRequired(minVersion:message:)`, thrown from `Octet.start`
  when the backend rejects an out-of-support version; and non-fatal soft-warning
  hints on `LicenseStatus` — `upgradeRecommended: Bool` and
  `minSupportedVersion: String?`. **Inert in 1.2.0** — the backend gates no version
  yet, so you will not see these until version policy is enabled.
- **`OctetConfig.creditServiceUrl` (reserved).** Opt-in endpoint for a forthcoming
  credit-consumption subsystem. Default `nil` disables it; **metering is not active
  in this release.**
- **Privacy manifest.** The xcframework now bundles a `PrivacyInfo.xcprivacy`
  declaring collected data types (location, device identifier, aggregate usage
  counters) and required-reason API usage. Xcode aggregates it into your app's
  privacy report automatically. See INTEGRATION.md → "Privacy manifest."
- **`OctetConfig.debugMode`.** New opt-in config field (default `false`). When
  `true`, the SDK unlocks its verbose diagnostics-capture tier in a **release**
  build for a support deep-dive — previously only available in a debug build of
  the SDK. Client-side only; PII discipline unchanged.
- **Session-binding for logins.** `isWithin` / `isOutside` / `contains` gain an
  optional `sessionNonce: Data?`. Pass the one-time nonce your login backend issued
  and it's committed inside the signed proof, so your verifier can confirm the proof
  was made *for that specific login*; forward the returned `verdict.proof` to your
  backend. Only a hash of the nonce is serialized (never the raw bytes); omitting it
  preserves 1.1.0 behaviour exactly. Enforcement needs octet-verify ≥ 1.2.0.

### Changed

- **Stronger GNSS anti-spoofing.** The raw-GNSS witness that cross-checks the OS
  location provider is now fully functional and degrades honestly on weak signal,
  improving spoof resistance for on-Earth proofs. No change to the proof wire
  format or public API.
- **Rolling license-token persistence.** The SDK persists the refreshed license
  token returned on lease responses, so a device holds a fresh token across
  restarts within the offline-grace window.

### Build & distribution

- Releases now publish **SHA-256 checksums** and **SLSA build provenance**, an
  **SBOM**, and a **keyless cosign signature** for the xcframework. See the
  "Verifying the download" section in `INTEGRATION.md`.

## [1.1.0] — 2026-06-25

> Feature release on top of 1.0.0. Backwards-compatible, drop-in upgrade: the
> public API additions are additive and the proof wire format stays compatible
> (existing proofs remain valid).

### Added

- **Device attestation.** Proofs now carry an Apple App Attest assertion bound
  into the signed proof chain, so a verifier can confirm a proof came from a
  genuine app instance on a genuine device. Cadence is configurable via
  `OctetConfig.advanced.attestationCadence` (per-session / periodic / per-proof).
- **Anti-replay protection for uploaded proofs.** Each uploaded proof carries a
  server-issued, single-use upload nonce and a replay-control binding, so the
  backend can reject duplicated or replayed uploads. Proofs generated offline
  still upload and remain valid.
- **Semantic field binding.** A proof's level, region type, and integrity status
  are cryptographically bound into the proof chain and can't be altered after the
  fact without invalidating the proof.
- **Optional usage telemetry.** Aggregated, privacy-preserving usage counters
  (no location data) reported to the license backend. On by default; disable with
  `OctetConfig.telemetryEnabled = false`. Counters are buffered encrypted on
  device and uploaded at most once a day.
- **`OctetVerdict.achievableLevel` + clearer reason codes.** When the SDK can't
  produce a proof at the requested precision, the verdict reports the level it
  *can* reach, plus reason codes that separate a benign precision shortfall
  (`insufficientPrecision`) from a security refusal (`spoofingDetected` /
  `tampering`).

### Changed

- When a location can't be proven at the requested precision, the SDK now returns
  an `indeterminate` verdict carrying the achievable level instead of silently
  emitting a coarser proof — your app decides any fallback.

### Fixed

- Proof uploads no longer stall after an activation lease expires during an
  offline grace period; the SDK re-activates and resumes.
- Warm-start reliability: a stale activation token is refreshed before the first
  proof upload after launch.

## [1.0.0] — 2026-06-11

> **First stable release.** The public API, proof wire format, and license-
> claim schema are committed to under semantic versioning from this release
> forward — backwards-compatible changes ship as 1.x.x. Drop-in upgrade
> from 0.0.4-alpha for consumers using the documented public API.

### Stable surfaces

- **Public API** — `Octet.start(...)`, the `sdk.loc.isWithin(...)` predicate
  surface, `OctetVerdict`, `LicenseStatus`, `OctetRegion` shapes, the
  `LocationProof` envelope, and supporting value types in the `OctetSDK`
  module.
- **Wire format** — `LocationProof` envelope (slim public proto with
  opaque `proof_bytes` plus curated public fields), license PASETO v4.public
  claim schema, activation lease shape.
- **Distribution channels** — SwiftPM + Carthage.

### Changed — public API surface narrowed

The 1.0 build narrows the visible surface to the documented public API.
Consumers using the public `Octet` API are unaffected. Consumers who had
imported other symbols will see "no such type" on rebuild — those symbols
are not part of the supported surface.

Surfaces that are public from 1.0:
- `DeviceKeySecurityLevel` (`HARDWARE_STRONGBOX` / `HARDWARE_TEE` /
  `SOFTWARE`) — surfaced via the attestation chain so relying parties can
  read the device-key tier per proof.
- `LogSink` + `LogLevel` + the platform default sink (`OSLogSink`) —
  implement `LogSink` to route SDK logs into your own pipeline.

### Fixed

- Clean SwiftPM consumers of the published xcframework no longer hit
  `Unable to resolve module dependency: SwiftProtobuf` at build time; the
  binary distribution is now self-contained.

### Carry-over from 0.0.4-alpha

If you're upgrading from 0.0.3-alpha or earlier, the 0.0.4-alpha entry
below details the security-hardening pass: opt-in TLS public-key pinning,
hardware-backed key storage, fail-closed proof verifier, default-private
logging, hardened URL validation, and a magnetometer-based liveness signal
added to on-Earth proof confidence. All carry forward unchanged.

## [0.0.4-alpha] — 2026-06-11

> **Security-hardening pass.** Every change is opt-in or fail-safer-
> by-default; the public API surface is unchanged. Drop-in upgrade
> from 0.0.3-alpha.

### Added

- **Opt-in TLS public-key pinning** for connections to
  `api.octetproof.com`. Off by default in this release; enable via
  the SDK's networking configuration. Pin set covers the current
  certificate-authority intermediate and a backup pin; pin expiry is
  tracked.
- **Magnetometer-based liveness signal** is now incorporated into
  on-Earth proof confidence (alongside existing motion / GPS
  signals).
- `DeviceKeySecurityLevel` value exposed on the hardware-attestation
  surface, reporting the actual storage tier
  (`hardwareSecureEnclave` / `software`) for the device key used in
  the current run.

### Changed — defaults

- **Unified-log privacy hardened.** Internal log call sites now treat
  free-form interpolations as `.private` by default; tags remain
  `.public`. Release builds no longer surface message bodies through
  `Console.app` / `log show` without explicit privacy opt-in.
- **Keychain items** for the device key, activation bearer, and
  device-id are written with `SecAccessControl` requiring
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (or stricter on
  hardware-backed devices). Items are no longer included in iCloud
  Keychain backups or device-to-device transfer.
- **On-device proof verifier fails closed.** The on-device verifier
  now returns an explicit `VerificationStatus` of
  `verified` / `shapeValidUnverified` / `invalid`, with `isValid` set
  only when the signature has been cryptographically verified against
  a trusted key. The authoritative end-to-end verifier remains the
  standalone `octet-verify` CLI.
- **Proof-upload URL validation** tightened. The LAN-HTTP exception
  (RFC 1918 + loopback, when proof-upload is opt-in pointed at a
  development backend) now uses strict numeric-literal parsing rather
  than DNS-resolving string-prefix matches.

### Sample app

- Sample renamed from `OctetV1Toy` to `OctetSample`; SwiftPM target,
  scheme, and bundle ID (`com.octetproof.sample`) updated. The xcodeproj
  is generated from `project.yml` via XcodeGen.
- Sample `Info.plist` usage strings rewritten to neutral, end-user-
  appropriate copy.

## [0.0.3-alpha] — 2026-06-09

> **Proof upload + heartbeat lease refresh.** Opt-in proof upload to an
> `octet-proofs` backend, hardware-backed activation-bearer cache, and
> a periodic heartbeat scheduler. Backwards-compatible with 0.0.2-alpha
> consumers — the new features are gated on a new `proofUploadUrl`
> field that defaults to `nil` (upload subsystem entirely disabled).

### Added — proof upload

- `OctetConfig.proofUploadUrl: String?` — opt-in proof-upload endpoint.
  Default `nil`: upload subsystem disabled entirely (no scheduler, no
  network calls). When set, the SDK uploads each generated
  `LocationProof` to your configured `octet-proofs` backend. HTTPS-only,
  with a LAN-HTTP exception (RFC 1918 + loopback) for local development.
- Authentication, retry-with-backoff, and queuing across app restarts
  are handled by the SDK — nothing additional to wire up.

### Added — heartbeat scheduler + activation-bearer cache

- The activation bearer issued at `/v1/activate` is now persisted in
  Keychain (`ThisDeviceOnly`) so the SDK can refresh license leases and
  authenticate proof uploads across app restarts without re-activating.
- A background scheduler performs periodic lease-refresh pings at the
  cadence the activate response specifies. The device fingerprint stays
  consistent across restarts.

### Independent verifier

- The independent proof verifier is now its own repository:
  [`octetproof/octet-verify`](https://github.com/octetproof/octet-verify).
  It verifies a proof from a file or by fetching from a backend, and
  prints what was and was not validated. Designed to be auditable end-
  to-end by anyone integrating against the SDK.

### Documented

- New section in `INTEGRATION.md` on proof-upload data handling — what
  the SDK transmits when upload is enabled, how long uploaded proofs
  are retained on the Octet-hosted backend, the option to fetch and
  persist proofs yourself, and the self-hosted backend configuration.

### Sample app

- Sample updated to demonstrate proof upload against the configured
  activation backend.

## [0.0.2-alpha] — 2026-06-04

> **v1 license-key cutover.** Wire-breaking: v0-alpha tokens issued
> before this release will not verify against the v1 verifier.
> Existing customers receive re-issued v1 tokens.

### Changed — license model (wire-breaking)

- New v1 PASETO v4.public claim schema (`iss, iat, nbf, exp, lid, sub,
  jti, typ, v, prod, pver, plat, tier, model, limits, feat, ehash,
  meta`). Tolerant-reader on unknown claims; fail-closed defaults; 60s
  skew tolerance on `nbf` / `exp`.
- New `LicenseError.verificationFailed(reason:)` carrying a
  `VerificationReason` value that names the specific failure mode
  (vendor prefix, signature, validity window, schema mismatch,
  product/platform mismatch, clock rollback). The other
  `LicenseError` cases (`malformedKey`, `expired`,
  `activationWindowClosed`, `revoked`, `network`, `noActivation`,
  `serverRejected`) are unchanged.
- Activation flow: `/v1/activate` now returns a plain JSON lease (TLS
  is the integrity layer); no more signed PASETO activation tokens.
  `ActivationClient` exposes `activate` / `heartbeat` / `deactivate`.
  14-day offline grace after a successful activation.
- Stable device-fingerprint formula:
  `b64url(sha256(install_uuid || platform_hint))` where
  `platform_hint` is `UIDevice.current.identifierForVendor`.
- Anti-rollback clock: `AnchoredClock` persists server-
  timestamp anchors in Keychain (`ThisDeviceOnly`), raises
  `.clockRollback` when the wall clock regresses past tolerance.

### Removed

- The v0-alpha activation-token PASETO shape (`ActivationClaims` /
  `octet.activation` typ). v1 activation returns plain JSON.
- `Octet.start`'s old `sdkVersion` + `appId` activate-time claims —
  token + device fingerprint are the v1 auth surface.

### Sample app

- `LocalConfig.swift.example` gains an `activationServerUrl` field
  (defaults to `https://api.octetproof.com`; override to a LAN
  address when running against a self-hosted activation backend).

### Deprecated

- **[0.0.1-alpha](https://github.com/octetproof/octet-sdk-ios/releases/tag/0.0.1-alpha)
  is deprecated.** Tokens from the current production backend will
  fail to verify on 0.0.1-alpha with
  `LicenseError.verificationFailed(.unsupportedSchema)` at
  `Octet.start`. Upgrade to `0.0.2-alpha` or later.

## [0.0.1-alpha] — 2026-05-28

First public release. Pre-stable: API, naming, and on-disk surface may
still change without notice across `0.0.x`.

### License model

License keys are valid for 90 days from issuance, followed by a 15-day
grace window (the SDK keeps working and surfaces a renewal nudge via
`LicenseStatus.state == .gracePeriod`), then a hard stop at 105 days.
There is no per-device activation cap — a license is bound to its
holder, not to a specific device install.

### SDK distribution

- Public `OctetSDK` module shipped as a binary `OctetSDK.xcframework`,
  statically linking SwiftProtobuf so consumers see no extra SwiftPM
  transitive dependencies.
- Single module name across distribution channels: SwiftPM and Carthage
  consumers both write `import OctetSDK`.

### Public API

- `Octet.start(config:startPosition:)` async entrypoint; license
  verification + first-run activation against
  `api.octetproof.com/v1/activate`, activation token cached in Keychain.
- Predicate API `sdk.loc.isWithin(region:atTime:)` with `OctetRegion`
  shapes (country, polygon, circle) and structured `OctetVerdict`
  (result / reason / message / optional cryptographic proof).
- License + activation envelopes use PASETO v4.public.

### Known limitations in 0.0.1-alpha

- The xcframework is **unsigned**. Apple recommends signing since
  Xcode 15; consumers will see a signing-status warning but the
  framework is functionally usable. Codesigning lands when the paid
  Apple Developer Program cert is provisioned.
