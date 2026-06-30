# Cue — Distribution

How to package Cue into a `.dmg` and ship it to other Macs.

## Local use (no Apple account)

```bash
./Scripts/package_dmg.sh        # → dist/Cue.dmg (ad-hoc signed)
```

This is fine on your own machine. On *other* Macs, an ad-hoc / unsigned app
trips Gatekeeper ("Cue can't be opened because Apple cannot check it…"), and the
user has to right-click → Open or clear quarantine manually. Permissions
(Accessibility / Input Monitoring) also re-prompt because the code identity isn't
stable across machines.

## Shareable build (Developer ID + notarization)

For a clean install on any Mac you need an **Apple Developer account** ($99/yr),
a **Developer ID Application** certificate, and notarization.

1. **One-time:** store notarization credentials in the keychain.

   ```bash
   xcrun notarytool store-credentials cue-notary \
     --apple-id you@example.com --team-id TEAMID \
     --password <app-specific-password>
   ```

   (Create an app-specific password at appleid.apple.com.)

2. **Build, sign, notarize, staple** in one shot:

   ```bash
   CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
   NOTARY_PROFILE="cue-notary" \
   ./Scripts/package_dmg.sh
   ```

   The script signs the app with the hardened runtime, builds the DMG, submits it
   to Apple's notary service (`--wait`), and staples the ticket so it validates
   offline.

3. Distribute `dist/Cue.dmg`. Users drag Cue to Applications and launch it; on
   first run they grant Accessibility (and Input Monitoring on older macOS).

## Notes

- **Stable code identity matters.** A consistent Developer ID signature means
  macOS remembers the granted permissions across updates; ad-hoc rebuilds reset
  them. Keep the same signing identity for every release.
- **Hardened runtime:** required for notarization. Cue needs no special
  entitlements for the Accessibility API or event taps when **not** sandboxed —
  those are gated by the runtime TCC grant, not entitlements.
- **Do not sandbox.** The App Sandbox forbids the Accessibility API and active
  event taps, which Cue depends on; it also rules out the Mac App Store.
- **Auto-update** (e.g. Sparkle) is a future addition; see the roadmap.
