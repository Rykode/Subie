# Gives GitHub the signing key, once, so it can sign releases. Both values go
# to the repository's encrypted secrets; nothing is printed.
$ErrorActionPreference = 'Stop'
$repo = 'Rykode/Subie'
$props = 'D:\Android\signing\subie.properties'
if (-not (Test-Path $props)) { throw "No key found at $props. Make one with make-signing-key.ps1." }
$key = @{}
Get-Content $props | ForEach-Object { $name, $value = $_ -split '=', 2; $key[$name] = $value }
if (-not $key.storeFile -or -not $key.storePassword) { throw "$props is missing the key file or its password." }

[Convert]::ToBase64String([IO.File]::ReadAllBytes($key.storeFile)) | gh secret set SUBIE_KEYSTORE_BASE64 --repo $repo
if ($LASTEXITCODE -ne 0) { throw 'The key was not saved.' }
$key.storePassword | gh secret set SUBIE_KEY_PASSWORD --repo $repo
if ($LASTEXITCODE -ne 0) { throw 'The password was not saved.' }
Write-Host "Done. GitHub can now sign releases for $repo."
