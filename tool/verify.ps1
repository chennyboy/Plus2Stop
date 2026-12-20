# Verify a built local archive. The camera fixtures and catalog are disposable.
param([string]$Source='local/cameras',[string]$Choose='*.ARW',[string]$Version,[switch]$Deliver)
$ErrorActionPreference='Stop'
if(!$Version){$Version=((Get-Content pubspec.yaml | Where-Object {$_ -match '^version:'}) -split '\s+')[1].Split('+')[0]}
$name="Plus2Stop-$Version-win64"
$zip=Resolve-Path "dist/$name.zip"
$sha=(Get-FileHash $zip -Algorithm SHA256).Hash
if($sha -ne ((Get-Content "$zip.sha256") -split '\s+')[0]){throw 'ZIP digest mismatch'}
$stage=Join-Path $env:TEMP ('LF-studio-'+[guid]::NewGuid())
Expand-Archive $zip -DestinationPath $stage
$exe=Join-Path $stage "$name/plus2stop.exe"
$inputDir=New-Item -ItemType Directory -Path "$stage/inputs"
Get-ChildItem $Source -File | Copy-Item -Destination $inputDir
$hashes=Get-ChildItem $inputDir -File | Get-FileHash
$captures="local/qa-$Version"
# Keep failed runs separate: a stale PNG must not become new JPEG evidence.
$run=Join-Path $captures ([guid]::NewGuid().ToString('N'))
Write-Output "SHA256 $sha  Unpacked: $exe"
& "$PSScriptRoot/capture.ps1" -Bin $exe -Source $inputDir -Choose $Choose -Width 1440 -Height 878 -Extra -Looks:([version]$Version -ge [version]'0.6.0') -Out $run -Deliver:$Deliver -Survey:([version]$Version -ge [version]'0.4.0') -Care:($Deliver -and [version]$Version -ge [version]'0.5.0')
foreach($file in $hashes){if((Get-FileHash $file.Path).Hash -ne $file.Hash){throw "Source modified: $($file.Path)"}}
if($Deliver){
  $output=Get-ChildItem $inputDir -Filter '*-developed.jpg' -File
  if(@($output).Count -ne 1){throw 'Expected one exported JPEG'}
  $sidecar=Get-ChildItem $inputDir -Filter '*.plus2stop.json' -File
  if(@($sidecar).Count -ne 1){throw 'Expected one sidecar'}
  $data=(Get-Content $sidecar.FullName -Raw | ConvertFrom-Json).settings
  if($data.rating -ne 5){throw 'Wrong sidecar rating'}
  $looks=[version]$Version -ge [version]'0.6.0'
  if($looks){
    $layer=$data.recipe.look
    if($layer.id -ne 'silver' -or $layer.version -ne 1 -or $layer.amount -ne 100 -or ($layer.settings.mono -join ',') -ne '24,68,8'){throw 'Wrong creative layer'}
  }elseif($data.recipe.temperature -ne 22){throw 'Wrong sidecar temperature'}
  $jpg=[Drawing.Image]::FromFile($output.FullName)
  try{
    Write-Output "Delivered $($output.Name) $($jpg.Width) x $($jpg.Height) • rated $($data.rating)"
    if($looks){
      $range=@();$errors=@()
      foreach($x in 1..24){foreach($y in 1..16){
        $p=$jpg.GetPixel([int]($jpg.Width*$x/25),[int]($jpg.Height*$y/17));$range+=$p.G
        $errors+=[Math]::Max([Math]::Abs($p.R-$p.G),[Math]::Abs($p.G-$p.B))
      }}
      $span=$range|Measure-Object -Minimum -Maximum;$neutral=($errors|Measure-Object -Maximum).Maximum
      if($span.Maximum-$span.Minimum -lt 50 -or $neutral -gt 2){throw 'Expected detailed neutral Silver print output'}
      Write-Output "Silver print: 384 samples; maximum RGB deviation $neutral; G range $($span.Minimum)-$($span.Maximum)"
    }
    if([version]$Version -ge [version]'0.5.0'){
      if($Choose -eq '*.ARW' -and ($jpg.Width -ne 6000 -or $jpg.Height -ne 4000)){throw 'Unexpected RAW dimensions'}
      # Check the actual JPEG ICC red primary against Display P3, not just the job setting.
      $profile=$jpg.GetPropertyItem(0x8773).Value
      function ReadBE($offset){ $b=$profile[$offset..($offset+3)];[Array]::Reverse($b);[BitConverter]::ToInt32($b,0) }
      $red=0
      for($n=0;$n -lt (ReadBE 128);$n++){
        $offset=132+12*$n
        if([Text.Encoding]::ASCII.GetString($profile,$offset,4) -eq 'rXYZ'){$red=(ReadBE ((ReadBE ($offset+4))+8))/65536.0;break}
      }
      if($red -lt .51 -or $red -gt .52){throw "Unexpected Display P3 red primary $red"}
      Write-Output "Output ICC: Display P3, red X=$red"
    }
  }finally{$jpg.Dispose()}
}
foreach($file in Get-ChildItem $run -Filter '*.png'){
  $img=[Drawing.Image]::FromFile($file.FullName)
  $thumb=[Drawing.Bitmap]::new($img,1430,872)
  try{$thumb.Save([IO.Path]::ChangeExtension($file.FullName,'jpg'),[Drawing.Imaging.ImageFormat]::Jpeg)}finally{$thumb.Dispose();$img.Dispose()}
}
Write-Output "Verified $($hashes.Count) originals unchanged. Captures: $run"
