# Compose labeled contact sheets from tool/look_proofs.dart outputs, offline.
param([Parameter(Mandatory)][string]$Scene,[Parameter(Mandatory)][string]$Out,[int]$Columns=5,[int]$Width=260,[switch]$Amounts,[switch]$Sampler,[string]$Group)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$dir=Join-Path local/proofs $Scene
$rows=@(Import-Csv "$dir/stats.csv")
if($Group){$rows=@($rows | Where-Object group -eq $Group);if(!$rows.Count){throw 'Unknown group'}}
if($Sampler){$rows=@($rows | Group-Object group | ForEach-Object {if($_.Name -eq 'Black & White'){$_.Group}else{$_.Group[0]}})}
if($Amounts){$Columns=3;$rows=@(0,50,100 | ForEach-Object {[pscustomobject]@{id="amount-$_";name="Silver print   /   $_%"}})}
$h=[int]($Width*0.65);$step=$h+36
$bmp=[Drawing.Bitmap]::new(($Columns*$Width+10),([int][Math]::Ceiling($rows.Count/$Columns)*$step+12))
$g=[Drawing.Graphics]::FromImage($bmp);$g.Clear([Drawing.Color]::FromArgb(23,24,27));$g.InterpolationMode='HighQualityBicubic';$g.TextRenderingHint='AntiAliasGridFit'
$font=[Drawing.Font]::new('Segoe UI',11,[Drawing.FontStyle]::Regular)
try{
 for($i=0;$i -lt $rows.Count;$i++){
  $row=$rows[$i];$img=[Drawing.Image]::FromFile((Resolve-Path "$dir/$($row.id).jpg").Path)
  try{
   $x=10+($i%$Columns)*$Width;$y=10+[int][Math]::Floor($i/$Columns)*$step
   $scale=[Math]::Min(($Width-10)/$img.Width,$h/$img.Height);$w=[int]($img.Width*$scale);$height=[int]($img.Height*$scale)
   $g.DrawImage($img,[int]($x+($Width-10-$w)/2),[int]($y+($h-$height)/2),$w,$height)
   $g.DrawString($row.name,$font,[Drawing.Brushes]::WhiteSmoke,$x,($y+$h+4))
  }finally{$img.Dispose()}
 }
 $bmp.Save([IO.Path]::GetFullPath($Out),[Drawing.Imaging.ImageFormat]::Jpeg)
}finally{$g.Dispose();$bmp.Dispose();$font.Dispose()}
