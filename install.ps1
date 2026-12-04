$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Repository = if ($env:PAIRO_GITHUB_REPOSITORY) { $env:PAIRO_GITHUB_REPOSITORY } else { "redabelyazid21-rgb/pairo" }
if ($Repository -notmatch "^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$") {
  throw "PAIRO_GITHUB_REPOSITORY must have owner/repository form."
}

$NodeVersionText = (& node -p "process.versions.node" 2>$null)
if ($LASTEXITCODE -ne 0) { throw "Node.js 26.4.0 or newer is required. Install Node.js first." }
try { $NodeVersion = [Version]$NodeVersionText } catch { throw "Could not parse the installed Node.js version." }
if ($NodeVersion -lt [Version]"26.4.0") { throw "Node.js 26.4.0 or newer is required; detected $NodeVersionText." }

$DataRoot = if ($env:PAIRO_DATA_HOME) { [IO.Path]::GetFullPath($env:PAIRO_DATA_HOME) } else { Join-Path $env:LOCALAPPDATA "Pairo" }
$TempRoot = Join-Path ([IO.Path]::GetTempPath()) ("pairo-install-" + [Guid]::NewGuid().ToString("N"))
$ApiUrl = "https://api.github.com/repos/$Repository/releases/latest"
New-Item -ItemType Directory -Path $TempRoot -Force | Out-Null

function Get-ReleaseAssetUrl($Release, [string]$Name) {
  $Found = @($Release.assets | Where-Object { $_.name -eq $Name })
  if ($Found.Count -ne 1 -or -not $Found[0].browser_download_url) {
    throw "GitHub release is missing a unique $Name asset."
  }
  $Uri = [Uri]$Found[0].browser_download_url
  if ($Uri.Scheme -ne "https" -or $Uri.UserInfo) { throw "Release assets must use credential-free HTTPS." }
  return $Uri.AbsoluteUri
}

function Set-CurrentUserAcl([string]$Path, [bool]$IsDirectory) {
  $Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  if ($null -eq $Identity.User) { throw "Current Windows user SID is unavailable." }
  $Acl = Get-Acl -LiteralPath $Path
  $Acl.SetAccessRuleProtection($true, $false)
  foreach ($Existing in @($Acl.Access)) { [void]$Acl.RemoveAccessRuleAll($Existing) }
  $Inheritance = [Security.AccessControl.InheritanceFlags]::None
  if ($IsDirectory) {
    $Inheritance = [Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit
  }
  $Rule = [Security.AccessControl.FileSystemAccessRule]::new(
    $Identity.User,
    [Security.AccessControl.FileSystemRights]::FullControl,
    $Inheritance,
    [Security.AccessControl.PropagationFlags]::None,
    [Security.AccessControl.AccessControlType]::Allow
  )
  [void]$Acl.AddAccessRule($Rule)
  Set-Acl -LiteralPath $Path -AclObject $Acl
  $Verified = Get-Acl -LiteralPath $Path
  $Rules = @($Verified.Access)
  if (-not $Verified.AreAccessRulesProtected -or $Rules.Count -ne 1 -or
      $Rules[0].IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value -ne $Identity.User.Value -or
      $Rules[0].AccessControlType -ne [Security.AccessControl.AccessControlType]::Allow -or
      (($Rules[0].FileSystemRights -band [Security.AccessControl.FileSystemRights]::FullControl) -ne [Security.AccessControl.FileSystemRights]::FullControl)) {
    throw "Could not independently verify a current-user-only DACL on $Path."
  }
}

try {
  $Release = Invoke-RestMethod -Uri $ApiUrl -Headers @{
    Accept = "application/vnd.github+json"
    "User-Agent" = "pairo-installer"
    "X-GitHub-Api-Version" = "2022-11-28"
  }
  if ($Release.draft -or -not $Release.tag_name) { throw "No published Pairo release was found." }
  $Version = ([string]$Release.tag_name).TrimStart("v")
  if ($Version -notmatch "^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$") { throw "Latest release tag is not a valid Pairo version." }
  $ExpectedArchive = "pairo-$Version.tgz"
  $ManifestUrl = Get-ReleaseAssetUrl $Release "release.json"
  $SumsUrl = Get-ReleaseAssetUrl $Release "SHA512SUMS"
  $ArchiveUrl = Get-ReleaseAssetUrl $Release $ExpectedArchive

  $ManifestPath = Join-Path $TempRoot "release.json"
  $SumsPath = Join-Path $TempRoot "SHA512SUMS"
  $ArchivePath = Join-Path $TempRoot $ExpectedArchive
  Invoke-WebRequest -Uri $ManifestUrl -OutFile $ManifestPath -UseBasicParsing
  Invoke-WebRequest -Uri $SumsUrl -OutFile $SumsPath -UseBasicParsing
  Invoke-WebRequest -Uri $ArchiveUrl -OutFile $ArchivePath -UseBasicParsing

  $Manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
  if ($Manifest.schemaVersion -ne 1 -or $Manifest.packageName -ne "pairo" -or
      $Manifest.version -ne $Version -or $Manifest.archive -ne $ExpectedArchive -or
      $Manifest.sha512 -notmatch "^[a-f0-9]{128}$" -or $Manifest.nodeEngine -ne ">=26.4.0") {
    throw "GitHub release manifest is invalid or does not match the tag."
  }
  $ArchiveHash = (Get-FileHash -LiteralPath $ArchivePath -Algorithm SHA512).Hash.ToLowerInvariant()
  $ManifestHash = (Get-FileHash -LiteralPath $ManifestPath -Algorithm SHA512).Hash.ToLowerInvariant()
  $SumLines = Get-Content -LiteralPath $SumsPath
  $ArchiveSums = @($SumLines | Where-Object { $_ -match "^([a-f0-9]{128})\s+\*?$([regex]::Escape($ExpectedArchive))$" })
  $ManifestSums = @($SumLines | Where-Object { $_ -match "^([a-f0-9]{128})\s+\*?release\.json$" })
  if ($ArchiveHash -ne $Manifest.sha512 -or $ArchiveHash -ne $ArchiveSums[0].Substring(0,128) -or
      $ManifestHash -ne $ManifestSums[0].Substring(0,128)) {
    throw "Pairo release SHA-512 verification failed. Nothing was installed."
  }

  $TarEntries = @(& tar.exe -tzf $ArchivePath)
  if ($LASTEXITCODE -ne 0 -or $TarEntries.Count -eq 0) { throw "Release archive is not a readable tar.gz package." }
  foreach ($Entry in $TarEntries) {
    $Name = ([string]$Entry).TrimEnd("/")
    if (-not $Name.StartsWith("package/") -or $Name.StartsWith("/") -or $Name.Contains("\") -or
        ($Name.Split("/") | Where-Object { $_ -eq ".." -or $_ -eq "." }).Count -gt 0) {
      throw "Unsafe path found in Pairo release archive: $Entry"
    }
  }

  $ActivePath = Join-Path $DataRoot "active.json"
  if (Test-Path -LiteralPath $ActivePath) {
    throw "An existing managed Pairo installation was found. Use 'pairo update' instead of reinstalling."
  }

  New-Item -ItemType Directory -Path $DataRoot -Force | Out-Null
  Set-CurrentUserAcl $DataRoot $true
  $VersionsRoot = Join-Path $DataRoot "versions"
  $BinRoot = Join-Path $DataRoot "bin"
  $ExtractRoot = Join-Path $TempRoot "extract"
  New-Item -ItemType Directory -Path $VersionsRoot,$BinRoot,$ExtractRoot -Force | Out-Null
  & tar.exe -xzf $ArchivePath -C $ExtractRoot
  if ($LASTEXITCODE -ne 0) { throw "Could not extract the verified Pairo archive." }

  $PackageRoot = Join-Path $ExtractRoot "package"
  $PackageManifest = Get-Content -LiteralPath (Join-Path $PackageRoot "package.json") -Raw | ConvertFrom-Json
  if ($PackageManifest.name -ne "pairo" -or $PackageManifest.version -ne $Version -or
      $PackageManifest.private -eq $true -or $PackageManifest.engines.node -ne ">=26.4.0" -or
      $PackageManifest.bin.pairo -ne "./bin/pairo.cjs") {
    throw "Verified archive does not contain the expected public Pairo package."
  }
  & npm.cmd install --prefix $PackageRoot --omit=dev --ignore-scripts --no-audit --no-fund
  if ($LASTEXITCODE -ne 0) { throw "Could not install Pairo production dependencies." }

  $VersionRoot = Join-Path $VersionsRoot $Version
  if (Test-Path -LiteralPath $VersionRoot) { throw "Pairo version $Version is already installed; refusing to overwrite it." }
  Move-Item -LiteralPath $PackageRoot -Destination $VersionRoot
  Copy-Item -LiteralPath (Join-Path $VersionRoot "bin\pairo.cjs") -Destination (Join-Path $BinRoot "pairo.cjs")
  Set-CurrentUserAcl $BinRoot $true
  Set-CurrentUserAcl (Join-Path $BinRoot "pairo.cjs") $false

  $ActiveRecord = @{
    version = 1
    activeVersion = $Version
    updatedAt = [DateTime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ss.fffZ")
  } | ConvertTo-Json -Compress
  $ActiveTemp = $ActivePath + ".tmp"
  [IO.File]::WriteAllText($ActiveTemp, $ActiveRecord + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
  Set-CurrentUserAcl $ActiveTemp $false
  Move-Item -LiteralPath $ActiveTemp -Destination $ActivePath
  # The moved active.json retains the verified protected DACL from active.json.tmp.

  $LauncherPath = Join-Path $BinRoot "pairo.cmd"
  @'
@echo off
set "PAIRO_DATA_HOME=%~dp0.."
node --experimental-ffi "%PAIRO_DATA_HOME%\bin\pairo.cjs" %*
'@ | Set-Content -LiteralPath $LauncherPath -Encoding ASCII
  Set-CurrentUserAcl $LauncherPath $false

  $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
  $PathEntries = @($UserPath -split ";" | Where-Object { $_ })
  if ($PathEntries -notcontains $BinRoot) {
    $NewUserPath = (@($PathEntries) + $BinRoot) -join ";"
    [Environment]::SetEnvironmentVariable("Path", $NewUserPath, "User")
  }

  Write-Host "Pairo $Version installed successfully."
  Write-Host "The UACP settings and OS Secret Store were not modified."
  Write-Host "Open a new terminal and run: pairo --help"
}
finally {
  Remove-Item -LiteralPath $TempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
