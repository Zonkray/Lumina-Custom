param([string]$ZipPath = (Join-Path $PSScriptRoot 'VG2.zip'))
$ErrorActionPreference = 'Stop'
# Herramienta de preparacion local: el paquete listo ya contiene las partes.
# Utilizar solo una imagen de disco que se tenga derecho a utilizar y distribuir.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$target = Join-Path $PSScriptRoot 'ps1'
if (-not (Test-Path -LiteralPath $ZipPath -PathType Leaf)) {
  throw "No se encontro VG2.zip. Las partes del paquete original ya estan listas. Este script solo se necesita para volver a dividir un ZIP que contenga VG2.cue, VG2-track1.bin y VG2-track2.bin."
}
$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ZipPath))
try {
  foreach ($required in @('VG2.cue','VG2-track1.bin','VG2-track2.bin')) {
    if (-not $zip.GetEntry($required)) { throw "El ZIP no contiene $required en su raiz." }
  }
  $cueReader = [IO.StreamReader]::new($zip.GetEntry('VG2.cue').Open())
  try { $cueContent = $cueReader.ReadToEnd() } finally { $cueReader.Dispose() }
  if ($cueContent -notmatch 'FILE "VG2-track1\.bin" BINARY' -or $cueContent -notmatch 'FILE "VG2-track2\.bin" BINARY') {
    throw 'El CUE no referencia ambos archivos BIN.'
  }
} finally { $zip.Dispose() }
$partBytes = 20MB
$stage = Join-Path $PSScriptRoot ('VG2-preparacion-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$stageParts = Join-Path $stage 'VG2-partes'
New-Item -ItemType Directory -Path $stageParts | Out-Null
$parts = [System.Collections.Generic.List[object]]::new()
$stream = [IO.File]::OpenRead((Resolve-Path -LiteralPath $ZipPath))
$size = $stream.Length
try {
  if ($size -le 0 -or $size -gt 900MB) { throw 'Tamano de ZIP no admitido.' }
  $buffer = New-Object byte[] $partBytes
  $index = 0
  while ($stream.Position -lt $stream.Length) {
    $remaining = [Math]::Min([long]$partBytes,$stream.Length - $stream.Position)
    $total = 0
    while ($total -lt $remaining) {
      $n = $stream.Read($buffer,$total,[int]($remaining-$total))
      if ($n -le 0) { throw 'Lectura incompleta del ZIP.' }
      $total += $n
    }
    $name = 'VG2.{0:D3}.part' -f $index
    $path = Join-Path $stageParts $name
    $file = [IO.File]::Create($path)
    try { $file.Write($buffer,0,$total) } finally { $file.Dispose() }
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash.ToLowerInvariant()
    $parts.Add([ordered]@{file=$name;bytes=$total;sha256=$hash})
    Write-Host "Preparada $name"
    $index++
  }
} finally { $stream.Dispose() }
$manifest = [ordered]@{version=1;originalName='VG2.zip';bytes=$size;parts=@($parts.ToArray());sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $ZipPath).Hash.ToLowerInvariant()}
[IO.File]::WriteAllText((Join-Path $stage 'VG2-manifest.json'),($manifest|ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $stage 'VG2.cue'),$cueContent,[Text.ASCIIEncoding]::new())
New-Item -ItemType Directory -Force -Path $target | Out-Null
$dest = Join-Path $target 'VG2-partes'
if (Test-Path -LiteralPath $dest) {
  $backup = Join-Path $PSScriptRoot ('VG2-partes-respaldo-' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss'))
  Move-Item -LiteralPath $dest -Destination $backup
}
Move-Item -LiteralPath $stageParts -Destination $dest
Move-Item -LiteralPath (Join-Path $stage 'VG2-manifest.json') -Destination (Join-Path $target 'VG2-manifest.json') -Force
Move-Item -LiteralPath (Join-Path $stage 'VG2.cue') -Destination (Join-Path $target 'VG2.cue') -Force
Remove-Item -LiteralPath $stage
Write-Host "Listo: $($parts.Count) fragmentos en $dest"
