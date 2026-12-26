# D9 — CODEX Visual Identity & Update Center

## Update manifest contract

The client checks for updates only when built with
`--dart-define=CODEX_UPDATE_MANIFEST_URL=https://...`.
The endpoint must be HTTPS and return JSON with this shape:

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
2. Publish the manifest only after every listed URL is live and verified.
3. Increase `version` and, when needed, `minimum_supported_version`.
4. Keep `force_update` false for normal releases. Mandatory updates cannot be
   deferred in the app.
5. Supply the manifest URL at build time. Without it, update checking remains
   disabled and cannot block sign-in or workspace access.

Current app version remains 2.0.0 until a real release is prepared. No release,
deployment, or production setting is changed by this stage.
