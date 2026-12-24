# Windows PowerShell / pwsh. The pinned input belongs to this project.
# Only files in docs/referencias-mapillary/ are accepted. Never overwrite.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root = Split-Path -Parent $PSScriptRoot
$docs = Join-Path $root 'docs'
$target = Join-Path $docs 'referencias-mapillary'
$path = Join-Path $docs 'referencias-mapillary-seleccion.zip'
if ((Get-Item -LiteralPath $docs).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'Unexpected link at docs'
}
if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne 'A0D83A6FA0DA97BF21F2A480DD85DD144874934EB80628AA73D14E7D0255617B') {
    throw 'Unexpected Mapillary archive. Check the original from develop 0fe0c4c.'
}
$zip = [IO.Compression.ZipFile]::OpenRead($path)
try {
    $entries = @{}
    foreach ($entry in $zip.Entries) {
        if ($entry.FullName -cnotmatch '^docs/referencias-mapillary/(indice\.json|[0-9]{3}_[A-Za-z0-9_-]+\.jpg)$' -or
            $entry.Length -gt 5000000 -or $entries.ContainsKey($entry.Name)) {
            throw "Unexpected archive member $($entry.FullName)"
        }
        $entries[$entry.Name] = $entry
    }
    if ($entries.Count -ne 133) { throw 'Expected index and 132 photos' }
    $reader = [IO.StreamReader]::new($entries['indice.json'].Open())
    try { $index = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    if ($index.images.Count -ne 132) { throw 'Unexpected image count' }
    for ($i = 0; $i -lt 132; $i++) {
        $name = $index.images[$i].file
        if (-not $entries.ContainsKey($name) -or -not $name.StartsWith(('{0:D3}_' -f $i))) {
            throw "Unexpected image at $i"
        }
    }
    if (Test-Path -LiteralPath $target) {
        if (((Get-Item -LiteralPath $target -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            -not (Test-Path -LiteralPath (Join-Path $target '.gdignore') -PathType Leaf)) {
            throw 'Unexpected existing reference directory'
        }
        # A repeat run verifies every file against the original archive.
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            foreach ($entry in $entries.Values) {
                $file = Get-Item -Force -LiteralPath (Join-Path $target $entry.Name)
                if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected link' }
                $stream = $entry.Open()
                try { $digest = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
                finally { $stream.Dispose() }
                if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne $digest) {
                    throw "Different local file preserved at $($file.FullName)"
                }
            }
        } finally { $sha.Dispose() }
        Write-Output 'All 132 photos and index match the original archive. No changes.'
        return
    }
    [void](New-Item -ItemType Directory -Path $target)
    [IO.File]::Open((Join-Path $target '.gdignore'), [IO.FileMode]::CreateNew).Dispose()
    foreach ($entry in $entries.Values) {
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $target $entry.Name), $false)
    }
    Write-Output "Extracted 132 photos and index to $target"
} finally { $zip.Dispose() }
