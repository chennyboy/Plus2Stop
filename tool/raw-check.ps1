# Run on local, trusted camera files. No library and no output files.
param([string]$Folder='local/cameras',[string]$Worker='engine/target/release/plus2stop_engine.exe')
$ErrorActionPreference='Stop'
$proc=[Diagnostics.Process]::new()
$proc.StartInfo.FileName=(Resolve-Path $Worker).Path
$proc.StartInfo.UseShellExecute=$false
$proc.StartInfo.RedirectStandardInput=$true
$proc.StartInfo.RedirectStandardOutput=$true
$proc.StartInfo.StandardInputEncoding=[Text.UTF8Encoding]::new($false)
$proc.StartInfo.Environment['RAYON_NUM_THREADS']=if($env:RAYON_NUM_THREADS){$env:RAYON_NUM_THREADS}else{'4'}
[void]$proc.Start()
$stream=[IO.BufferedStream]::new($proc.StandardOutput.BaseStream,65536)
function Frame($file,$settings,$bounds){
 $req=@{op='render';path=$file.FullName;size=1600;recipe=$settings}
 if($bounds){$req.size=0;$req.region=$bounds}
 $cmd=$req|ConvertTo-Json -Compress -Depth 9
 $timer=[Diagnostics.Stopwatch]::StartNew()
 $proc.StandardInput.WriteLine($cmd)
 $proc.StandardInput.Flush()
 $line=[Text.StringBuilder]::new()
 while(($v=$stream.ReadByte()) -ne 10){if($v -lt 0){throw 'worker stopped'};[void]$line.Append([char]$v)}
 $head=ConvertFrom-Json $line.ToString()
 if($head.error){throw "$($file.Name): $($head.error)"}
 if(!$head.sensor -or $head.bytes -ne 4*$head.width*$head.height){throw 'Invalid sensor response'}
 $bytes=[byte[]]::new($head.bytes)
 $read=0
 while($read -lt $head.bytes){$n=$stream.Read($bytes,$read,$head.bytes-$read);if(!$n){throw 'Short response'};$read+=$n}
 $timer.Stop()
 foreach($bins in $head.histogram){if(($bins | Measure-Object -Sum).Sum -ne $head.width*$head.height){throw 'Bad histogram'}}
 return @{size="$($head.nativeWidth)x$($head.nativeHeight)";ms=$timer.ElapsedMilliseconds;hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
}
try{
 $rows=foreach($file in Get-ChildItem $Folder -File){
  $cold=Frame $file @{} $null
  $recipe=@{chroma=40;rolloff=80;temperature=-10;exposure=0.35;red=@(@(0,0),@(.45,.47),@(1,1));angle=1.4;vertical=-8;distortion=15}
  $edit=Frame $file $recipe $null
  $tile=Frame $file $recipe @(200,250,1280,900)
  $repeat=Frame $file $recipe $null
  if($cold.hash -eq $edit.hash -or $repeat.hash -ne $edit.hash){throw 'Edit or cache mismatch'}
  [PSCustomObject]@{File=$file.Name;Native=$cold.size;ColdMs=$cold.ms;CorrectedMs=$edit.ms;TileMs=$tile.ms;WarmMs=$repeat.ms}
 }
 $rows | Format-Table -AutoSize
}finally{$proc.StandardInput.Close();if(!$proc.WaitForExit(5000)){$proc.Kill()};$proc.Dispose()}
