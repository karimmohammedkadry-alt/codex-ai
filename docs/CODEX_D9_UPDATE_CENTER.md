# D9 — CODEX Visual Identity & Update Center

## Update manifest contract

The client checks GitHub Releases by default at the repository's latest-release
endpoint. Publish a tagged GitHub Release with a version tag such as `v2.1.0`
and attach platform installers (`.exe`/`.msi`, `.apk`, `.dmg`, or `.AppImage`).
The app opens the matching installer when available, or the release page if no
matching installer is attached. A custom HTTPS JSON manifest can override the
default using `--dart-define=CODEX_UPDATE_MANIFEST_URL=https://...` and this shape:

```json
{
  "version": "2.1.0",
  "minimum_supported_version": "2.0.0",
  "force_update": false,
  "campaign": "standard",
  "title_ar": "تحديث جديد متاح",
  "title_en": "A new update is available",
  "release_notes_ar": ["تحسينات في الأداء", "إصلاحات للأخطاء"],
  "release_notes_en": ["Performance improvements", "Bug fixes"],
  "platforms": {
    "web": { "url": "https://example.com/app" },
    "windows": { "url": "https://example.com/releases/codex-setup.exe" },
    "android": { "url": "https://example.com/releases/codex.apk" },
    "ios": { "url": "https://apps.apple.com/app/id0000000000" }
  }
}
```

Use a real HTTPS release/download URL for each supported platform. The app does
not install packages silently: it opens the official platform download or store
page. Web releases should point to the deployed web app or release page.
The manifest can select `standard`, `new_year`, `ramadan`, or `eid` for
seasonal workspace artwork. A build-time `--dart-define=CODEX_CAMPAIGN=...`
can also pin a campaign for previewing; valid values are `auto`, `standard`,
`new_year`, `ramadan`, and `eid`. If omitted, the app uses the standard theme,
except for its built-in New Year window.

## Safe rollout

1. Publish and verify platform installers/store releases first.
2. Create a GitHub Release with a semantic version tag after the installers are live.
3. The app checks the latest release automatically; use a custom manifest only
   when you need per-platform URLs, localized notes, or a minimum supported version.
4. Keep `force_update` false for normal releases. Mandatory updates cannot be
   deferred when a valid HTTPS update destination is available.
5. If GitHub Releases are unavailable in a deployment, configure a custom HTTPS
   manifest with `CODEX_UPDATE_MANIFEST_URL`. A failed check never blocks sign-in.

Current app version remains 2.0.0+1 until a real release is prepared. No release,
deployment, or production setting is changed by this stage. For a GitHub Release,
add a line such as `codex-campaign: ramadan` to the release body to select one of
the seasonal artwork themes.
