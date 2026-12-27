# NULL Android autofill fixture

An Android SDK-only synthetic login target with no dependencies, network access,
credential logging or saved values. Build using the existing pinned wrapper:

```powershell
. D:\PROJECTS\Null\scripts\dev-env.ps1
app\android\gradlew.bat --project-dir test_apps\autofill_android assembleDebug
```

The verify button reports only PASS/FAIL for the public synthetic fixture values.
The unverified website mode must never receive a dataset. Use a separate NULL
fixture application (`--dart-define=NULL_M6_FIXTURE=true`), which has
application ID `dev.shellghost.null_vault.m6test` and isolated storage. Never use
the normal user vault for these checks. Do not publish fixture APKs as releases.
