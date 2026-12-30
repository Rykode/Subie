# Makes Subie's own signing key, once. You choose the password; nothing prints it.
$ErrorActionPreference = 'Stop'
$folder = 'D:\Android\signing'
$jks = "$folder\subie-release.jks"
$props = "$folder\subie.properties"
if ((Test-Path $jks) -or (Test-Path $props)) { throw "A Subie key is already there. It is kept." }
$keytool = 'D:\Android\jdk\jdk-21.0.13.1+2\bin\keytool.exe'
function Read-Plain($ask) {
    $s = Read-Host $ask -AsSecureString
    [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}
$first = Read-Plain 'Choose a password (6 letters or digits at least)'
if ($first -cne (Read-Plain 'Type it again')) { throw 'They differ. Nothing was made.' }
if ($first -notmatch '^[A-Za-z0-9]{6,}$') { throw 'Use 6 or more letters and digits only.' }
$env:SUBIE_PASS = $first
try {
    & $keytool -genkeypair -keystore $jks -storetype PKCS12 -alias subie -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Subie' -storepass:env SUBIE_PASS -keypass:env SUBIE_PASS
    if ($LASTEXITCODE -ne 0) { throw 'keytool failed.' }
    Set-Content -Path $props -Encoding ascii -Value @(
        "storeFile=$($jks -replace '\\', '/')",
        "storePassword=$first",
        'keyAlias=subie',
        "keyPassword=$first"
    )
} finally {
    Remove-Item Env:SUBIE_PASS
}
Write-Host "Done. Copy $jks and $props somewhere off this PC: without them an update can't install over the app."
