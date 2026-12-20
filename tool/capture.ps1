param([string]$Bin='build/windows/x64/runner/Release/plus2stop.exe',[string]$Source='samples',[string]$Out='local/captures',[int]$Width=1540,[int]$Height=960,[switch]$Extra,[switch]$Looks,[string]$Choose='',[switch]$Deliver,[switch]$Survey,[switch]$StressPairs,[switch]$Care,[int]$CloseChecks=0,[string]$LegacyBin='')
# Local QA; never reads the user's catalog. Only messages the launched window.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class LFWindow {
 [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
 [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
 [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h,out System.Drawing.Rectangle r);
 [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h,int n);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,uint m,int w,int l);
 [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint vk,uint m);
 [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h,IntPtr place,int x,int y,int w,int ht,uint flags);
 [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
}
'@ -ReferencedAssemblies 'System.Drawing.Primitives'
$prior=[LFWindow]::SetThreadDpiAwarenessContext(-4)
$oldTrace=$env:PLUS2STOP_CLOSE_TRACE
$oldLooks=$env:PLUS2STOP_LOOK_TRACE
if($Looks){$env:PLUS2STOP_LOOK_TRACE='1'}
if($CloseChecks){$env:PLUS2STOP_CLOSE_TRACE='1'}
$old=$env:PLUS2STOP_HOME
$legacyHome=$env:LUMAFORGE_HOME
$env:PLUS2STOP_HOME=Join-Path $env:TEMP ('Plus2Stop-QA-'+[guid]::NewGuid())
# LegacyBin must use the same disposable catalog, never the user's default.
$env:LUMAFORGE_HOME=$env:PLUS2STOP_HOME
New-Item -ItemType Directory -Force $Out | Out-Null
$Out=(Resolve-Path $Out).Path
$binPath=(Resolve-Path $Bin).Path
function MeasureWorkers($name){
 $workers=@(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id) and Name='plus2stop_engine.exe'")
 $mb=[math]::Round(($workers|Measure-Object WorkingSetSize -Sum).Sum/1MB,1)
 "$name,$($workers.Count),$mb" | Add-Content (Join-Path $Out 'workers.csv')
}
function Capture($name){
 $r=New-Object Drawing.Rectangle
 [void][LFWindow]::GetClientRect($h,[ref]$r)
 if(!$r.Width -or !$r.Height){$proc.Refresh();throw "No window for $name; exit $($proc.ExitCode)"}
 $img=[Drawing.Bitmap]::new($r.Width,$r.Height);$g=[Drawing.Graphics]::FromImage($img);$dc=$g.GetHdc()
 try{if(![LFWindow]::PrintWindow($h,$dc,3)){throw 'PrintWindow failed'}}finally{$g.ReleaseHdc($dc);$g.Dispose()}
 $img.Save((Join-Path $Out "$name.png"),[Drawing.Imaging.ImageFormat]::Png);$img.Dispose()
}
# The fixture photos have texture in both panes. Do not zoom while a pane
# still shows just the loading spinner, even on a busy test machine.
function CapturePair($name){
 $limit=[DateTime]::UtcNow.AddSeconds(25)
 do{
   Capture $name
   $frame=[Drawing.Bitmap]::new((Join-Path $Out "$name.png"))
   try{
     $ready=$true
     foreach($side in 0,1){
       $colors=@{}
       foreach($x in 2..8){foreach($y in 3..7){
         $pixel=$frame.GetPixel([int](($side*10+$x)*$frame.Width/20),[int]($y*$frame.Height/10))
         $colors[$pixel.ToArgb()]=$true
       }}
       if($colors.Count -lt 10){$ready=$false}
     }
   }finally{$frame.Dispose()}
   if($ready){return}
   Start-Sleep -Milliseconds 400
 }while([DateTime]::UtcNow -lt $limit)
 throw "Comparison panes did not finish loading: $name"
}
# Do not audition an unpainted tile or mistake the embedded RAW preview
# for the creative render. These probes are for the two colored QA scenes.
function CaptureLook($name,[switch]$Neutral,[switch]$Star){
 $until=[DateTime]::UtcNow.AddSeconds(35)
 do{
   Capture $name
   $frame=[Drawing.Bitmap]::new((Join-Path $Out "$name.png"))
   try{
     $values=@{};$colors=@{};$delta=0;$gold=0
     foreach($x in 70,90,115,130,154,171){foreach($y in 219,229,243,254,265){
       $p=$frame.GetPixel([int]($x*$ratio),[int]($y*$ratio));$values[$p.R]=1
     }}
     foreach($x in 476,563,640,741,823,938){foreach($y in 279,341,427,491,560){
       $p=$frame.GetPixel([int]($x*$ratio),[int]($y*$ratio));$colors[$p.R]=1
       $delta=[Math]::Max($delta,[Math]::Abs($p.R-$p.B))
     }}
     if($Star){foreach($x in 171..182){foreach($y in 286..298){
       $p=$frame.GetPixel([int]($x*$ratio),[int]($y*$ratio));if($p.R-$p.B -gt 45 -and $p.R -gt 170){$gold++}
     }}}
     $ok=$values.Count -ge 10 -and $colors.Count -ge 10 -and $(if($Neutral){$delta -le 3}else{$delta -gt 6}) -and (!$Star -or $gold -gt 3)
   }finally{$frame.Dispose()}
   if($ok){return}
   Start-Sleep -Milliseconds 250
 }while([DateTime]::UtcNow -lt $until)
 throw "Missing proof, star or canvas: $name ($($values.Count) shades, color $delta, star $gold)"
}
function Key([char]$letter){$vk=[int]$letter;$scan=([LFWindow]::MapVirtualKey($vk,0) -shl 16) + 1
 if($vk -in 37,38,39,40){$scan=$scan -bor 0x01000000} # extended Windows arrow keys
 [void][LFWindow]::PostMessage($child,256,$vk,$scan);[void][LFWindow]::PostMessage($child,257,$vk,([int]$scan -bor -1073741824))
}
function ClickAt([int]$x,[int]$y){$pt=([int]($y*$ratio) -shl 16)+[int]($x*$ratio);[void][LFWindow]::PostMessage($child,512,0,$pt);Start-Sleep -Milliseconds 100;[void][LFWindow]::PostMessage($child,513,1,$pt);Start-Sleep -Milliseconds 80;[void][LFWindow]::PostMessage($child,514,0,$pt)}
$launchNumber=0
function Launch([string[]]$files){
 $script:launchNumber++
 $script:closePosted=$false
 $argsList=@($files|ForEach-Object{'"'+$_+'"'})
 $script:proc=Start-Process -PassThru -FilePath $binPath -ArgumentList $argsList -RedirectStandardOutput (Join-Path $Out "trace-$launchNumber.log") -RedirectStandardError (Join-Path $Out "errors-$launchNumber.log")
 $deadline=[DateTime]::Now.AddSeconds(15)
 do{[void]$proc.WaitForExit(120);$proc.Refresh();if($proc.HasExited){throw "Unexpected exit $($proc.ExitCode)"};$script:h=$proc.MainWindowHandle}while($h -eq [IntPtr]::Zero -and [DateTime]::Now -lt $deadline)
 Write-Output "Window: $h $($proc.MainWindowTitle)  Catalog: $env:PLUS2STOP_HOME"
 if($h -eq [IntPtr]::Zero){throw 'No native window'}
 # Do not race window_manager's initial centering and DWM surface resize.
 if($proc.WaitForExit(950)){throw 'Exited during startup'}
 $script:ratio=[LFWindow]::GetDpiForWindow($h)/96.0
 [void][LFWindow]::SetWindowPos($h,0,10,10,[int]($Width*$ratio),[int]($Height*$ratio),20)
 $script:child=[LFWindow]::GetWindow($h,5)
 if($child -eq [IntPtr]::Zero){throw 'No Flutter child window'}
}
function Quit(){
 if(!$proc -or $script:closePosted){return}
 if($proc.HasExited){throw "Unexpected window exit $($proc.ExitCode)"}
 $timer=[Diagnostics.Stopwatch]::StartNew()
 if(![LFWindow]::PostMessage($h,16,0,0)){throw 'Cannot send close request'}
 $script:closePosted=$true
 if(!$proc.WaitForExit(6000)){
   Write-Warning "Launch $launchNumber still closing after 6 seconds"
   if(!$proc.WaitForExit(14000)){throw 'Close exceeded 20 seconds; left running for normal cleanup'}
 }
 Write-Output "Launch $launchNumber exited in $($timer.ElapsedMilliseconds) ms"
 if($proc.ExitCode -ne 0){throw "Exit code $($proc.ExitCode)"}
}
try{
 $inputs=@(Get-ChildItem $Source -File | Where-Object {$_.Extension -in '.jpg','.arw','.nef','.dng','.raf','.cr2','.cr3','.rw2','.orf','.pef'} | Sort-Object Name -Descending | ForEach-Object FullName)
 if(!$inputs){throw 'No samples'}
 if($Choose){$inputs=@($inputs | Sort-Object { if([IO.Path]::GetFileName($_) -like $Choose){0}else{1} })}
 if($Deliver -and (!(Resolve-Path $Source).Path.StartsWith((Join-Path $env:TEMP 'LF-studio-')) -or (Split-Path $Source -Leaf) -ne 'inputs')){throw 'Run -Deliver only from verify.ps1 on disposable copies'}
 if($CloseChecks -gt 0){
   . "$PSScriptRoot/close-check.ps1"
   return
 }
 Launch $inputs
 # Give the native image worker time to finish import before capturing.
 Start-Sleep -Milliseconds (6200+135*$inputs.Count)
 Capture 'library'
 Key 'D';Start-Sleep -Milliseconds 1300;Capture 'develop'
 if($StressPairs){
  'Stage,Workers,WorkingSetMiB' | Set-Content (Join-Path $Out 'workers.csv')
  foreach($pass in 1..5){
    Key 'Q';Start-Sleep -Milliseconds 1250
    Key 'Z';Start-Sleep -Milliseconds 400
    if($pass -eq 1){Capture 'focus'}
    Key 'S';Start-Sleep -Milliseconds 240
    Key 'F';Start-Sleep -Milliseconds 240
    Key 'Q';Start-Sleep -Milliseconds 520
    Key 'G';Start-Sleep -Milliseconds 500
    Capture "returned-$pass";MeasureWorkers "return-$pass"
    Key 'D';Start-Sleep -Milliseconds 850
  }
 }
 if($Extra){
   Key 'C';Start-Sleep -Milliseconds 650;Capture 'crop'; Key 'E';Start-Sleep -Milliseconds 600
   Key 'L';Start-Sleep -Milliseconds 1550
   if($Looks){
     CaptureLook 'looks'
     foreach($code in 40,39,37){Key ([char]$code);Start-Sleep -Milliseconds 1150}
     CaptureLook 'audition' -Neutral
     Key 'L';Start-Sleep -Milliseconds 1200;Key 'L';Start-Sleep -Milliseconds 600
     ClickAt 176 292;Start-Sleep -Milliseconds 300;CaptureLook 'starred' -Star
   }else{Capture 'looks'}
   ClickAt 141 $(if($Looks){242}else{218});Start-Sleep -Milliseconds 1250
   if($Looks){CaptureLook 'applied' -Neutral -Star}
   Key 'L';Start-Sleep -Milliseconds 400
   Key 'B';Start-Sleep -Milliseconds 1150;Capture 'compare'
   Key 'Z';Start-Sleep -Milliseconds 900;Capture 'detail'
   ClickAt 115 ($Height-192);Start-Sleep -Milliseconds 650;Capture 'pan'
   Key 'F';Key 'B';Key '5';Start-Sleep -Milliseconds 650;Capture 'edited'
   ClickAt 25 263;Start-Sleep -Milliseconds 2300;Capture 'sidecar'
   if($Deliver){
    ClickAt 893 540
    $recipe=$inputs[0]+'.plus2stop.json'
    $limit=[DateTime]::UtcNow.AddSeconds(15)
    while(!(Test-Path $recipe)){if([DateTime]::UtcNow -gt $limit){throw 'Sidecar write not completed'};Start-Sleep -Milliseconds 150}
    Start-Sleep -Milliseconds 850
   }else{Key ([char]27)}
   Start-Sleep -Milliseconds 350
   ClickAt ($Width-201) 28;Start-Sleep -Milliseconds 650
   if($Care){ClickAt 910 396;Start-Sleep -Milliseconds 500}
   Capture 'export'
   if($Deliver){
     if($Care){ClickAt 891 671}else{ClickAt 891 645}
     $expected=Join-Path (Split-Path $inputs[0]) ([IO.Path]::GetFileNameWithoutExtension($inputs[0])+'-developed.jpg')
     $limit=[DateTime]::UtcNow.AddSeconds(30)
     while(!(Test-Path $expected)){if([DateTime]::UtcNow -gt $limit){Capture 'delivery-failure';throw 'JPEG delivery not completed'};Start-Sleep -Milliseconds 200}
     Start-Sleep -Milliseconds 600;ClickAt 1032 28;Start-Sleep -Milliseconds 650;Capture 'queue'
     'Stage,Workers,WorkingSetMiB' | Set-Content (Join-Path $Out 'workers.csv')
     MeasureWorkers 'post-delivery';Start-Sleep -Milliseconds 3500;MeasureWorkers 'settled'
   }
   Key ([char]27);Start-Sleep -Milliseconds 350
   Quit; Launch @($inputs[0]); Start-Sleep -Milliseconds 4800;Capture 'reopened'
   if($Looks){
     Key 'D';Start-Sleep -Milliseconds 1400;Key 'L';Start-Sleep -Milliseconds 950;ClickAt 97 150;Start-Sleep -Milliseconds 600;CaptureLook 'favorite' -Neutral -Star
     ClickAt 199 850;Start-Sleep -Milliseconds 1200;CaptureLook 'reedit' -Star;Key 'L';Start-Sleep -Milliseconds 500
   }
   if($Deliver){
    Key '4';Start-Sleep -Milliseconds 450;ClickAt 25 263;Start-Sleep -Milliseconds 2600;Capture 'conflict';Key ([char]27);Start-Sleep -Milliseconds 700;Key 'D';Start-Sleep -Milliseconds 1000
    Key 'C';Start-Sleep -Milliseconds 550;ClickAt 1279 404;Start-Sleep -Milliseconds 1300;Capture 'optics';Key 'E';Start-Sleep -Milliseconds 800
    Key 'W';Start-Sleep -Milliseconds 450;Capture 'picker';ClickAt 560 394;Start-Sleep -Milliseconds 1450;Capture 'balanced'
    Key 'J';Start-Sleep -Milliseconds 950;Capture 'warnings';Key 'J';Start-Sleep -Milliseconds 500
    ClickAt 1210 278;Start-Sleep -Milliseconds 350;ClickAt 1210 504;Start-Sleep -Milliseconds 450;ClickAt 1220 740;Start-Sleep -Milliseconds 380;ClickAt 1250 595;Start-Sleep -Milliseconds 950;Capture 'curves'
    if($Survey){
     Key 'Q';Start-Sleep -Milliseconds 3200;ClickAt 1095 24;Start-Sleep -Milliseconds 1900;Key '5';Start-Sleep -Milliseconds 400;CapturePair 'survey';MeasureWorkers 'pair'
     Key 'Z';Start-Sleep -Milliseconds 1150;CapturePair 'linked'
     Key 'S';Start-Sleep -Milliseconds 550;Key 'F';Start-Sleep -Milliseconds 600;Capture 'swap';Key 'Q';Start-Sleep -Milliseconds 950;Capture 'from-pair'
    }
    Key 'G';Start-Sleep -Milliseconds 900;Capture 'returned';ClickAt 86 $(if($Care){296}else{263});Start-Sleep -Milliseconds 600;Key 'A';Start-Sleep -Milliseconds 300;Key '3';Start-Sleep -Milliseconds 2100;Capture 'cull';MeasureWorkers 'library'
    if($Care){
      ClickAt 82 155;Start-Sleep -Milliseconds 750;Capture 'last-import'
      Key ([char]119);Start-Sleep -Milliseconds 750;ClickAt 951 280
      $limit=[DateTime]::UtcNow.AddSeconds(10)
      while(!(Test-Path "$env:PLUS2STOP_HOME/Backups/*/Plus2Stop-backup.json")){if([DateTime]::UtcNow -gt $limit){Capture 'failed-backup';throw 'Missing snapshot'};Start-Sleep -Milliseconds 150}
      Start-Sleep -Milliseconds 800;Capture 'backup'
      ClickAt 953 510;Start-Sleep -Milliseconds 2600;Capture 'checked'
      ClickAt 961 395;Start-Sleep -Milliseconds 600;Capture 'restore'
      ClickAt 866 538
      $limit=[DateTime]::UtcNow.AddSeconds(30)
      $pointerPath=Join-Path $env:PLUS2STOP_HOME 'active-catalog.json'
      while(!(Test-Path $pointerPath)){
        if([DateTime]::UtcNow -gt $limit){throw 'No catalog switch'}
        Start-Sleep -Milliseconds 150
      }
      $pointer=Get-Content $pointerPath -Raw | ConvertFrom-Json
      if($pointer.previous -ne '.' -or $pointer.active -notlike 'Recovered-*'){throw 'Not switched to recovered catalog'}
      foreach($db in 'history.sqlite','library.sqlite'){
        if(!(Test-Path "$env:PLUS2STOP_HOME/$db") -or !(Test-Path "$env:PLUS2STOP_HOME/$($pointer.active)/$db")){throw "Missing database $db"}
      }
      # A pointer alone doesn't prove that the app actually opened the copy.
      $cache=Join-Path $env:PLUS2STOP_HOME "$($pointer.active)/thumbnails"
      while(!(Test-Path $cache) -or @(Get-ChildItem $cache -File -Filter '*.jpg').Count -lt $inputs.Count){
        if([DateTime]::UtcNow -gt $limit){Capture 'failed-rebuild';throw 'Missing recovered previews'}
        Start-Sleep -Milliseconds 150
      }
      Start-Sleep -Milliseconds 750;Capture 'recovered'
      Quit; Launch @('--recover');Start-Sleep -Milliseconds 1100;Capture 'recovery-start'
    }
   }
 }
 Quit
 Get-ChildItem $Out | Select-Object Name,Length
 foreach ($number in 1..$launchNumber) {
   $log=Join-Path $Out "errors-$number.log"
   if((Get-Item $log).Length){Get-Content $log -Tail 8;throw "Unexpected stderr from launch $number"}
 }
}finally{
 try{if($proc -and !$proc.HasExited){Quit}}
 finally{[void][LFWindow]::SetThreadDpiAwarenessContext($prior);$env:PLUS2STOP_HOME=$old;$env:LUMAFORGE_HOME=$legacyHome;$env:PLUS2STOP_CLOSE_TRACE=$oldTrace;$env:PLUS2STOP_LOOK_TRACE=$oldLooks}
}
