## 1. Defaults

- [x] 1.1 Restore `SystemSettings.Urls` default to `http://localhost:9960`
- [x] 1.2 Restore `SettingsWindowViewModel` `_urls` default to `http://localhost:9960`

## 2. Decouple MinimalWebHost

- [x] 2.1 In `MaterialClient.Desktop.Hosting` `MinimalWebHostService.ResolveUrls`, remove `SystemSettings.Urls` fallback; use `MinimalWebHost:Urls` then `http://localhost:9933` only
- [x] 2.2 Update related comments so LPR listen vs diagnostic ports are described as separate

## 3. Verify

- [x] 3.1 Confirm Urban/Recycle MinimalWebHost still default to `9933` and do not read `SystemSettings.Urls`
- [x] 3.2 Mark tasks complete after code changes land on branch `fix-lpr-listen-url-default-9960`
