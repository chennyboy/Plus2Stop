# Dot-sourced ONLY by capture.ps1 -CloseChecks N; use an isolated catalog and
# a copy of the Sony fixture. Never point sqlite3 at the photographer's files.
if(!$CloseChecks -or !$env:PLUS2STOP_HOME -or !(Split-Path $env:PLUS2STOP_HOME -Leaf).StartsWith('Plus2Stop-QA-') -or (Test-Path $env:PLUS2STOP_HOME)){throw 'Run via capture.ps1 -CloseChecks'}
Add-Type -Path "$PSScriptRoot/CloseObserver.cs"
$Width=1440; $Height=878
$fixture=$inputs | Where-Object {$_ -like '*.ARW'} | Select-Object -First 1
if(!$fixture){throw 'Expected Sony ARW fixture'}
$work=New-Item -ItemType Directory (Join-Path $env:TEMP ('LF-close-'+[guid]::NewGuid()))
$raw=Join-Path $work 'Autumn.ARW'
$identity=(Get-FileHash $fixture).Hash
Copy-Item -LiteralPath $fixture -Destination $raw
$lib=Join-Path $env:PLUS2STOP_HOME 'library.sqlite'
$hist=Join-Path $env:PLUS2STOP_HOME 'history.sqlite'
$csv=Join-Path $Out 'close.csv'
'Case,ExitMs,WorkersLeft,Delivered,Waiting' | Set-Content $csv
function Query($file,$sql){
 $value=sqlite3 -readonly -cmd '.timeout 2000' $file $sql
 if($LASTEXITCODE){throw "SQLite read failed: $file"}
 $value
}
function CloseSample($label,[switch]$Minimized,[switch]$Confirm){
 if($label -ne 'legacy'){
   $check=[IO.File]::Open((Join-Path $env:PLUS2STOP_HOME '.catalog.lock'),'Open','ReadWrite','ReadWrite,Delete')
   try{
     $held=$false
     try{$check.Lock(0,1)}catch [IO.IOException]{$held=$true}
     if(!$held){throw 'Expected catalog lock before close'}
   }finally{$check.Dispose()}
 }
 if($Minimized){
   [void][LFWindow]::PostMessage($h,274,61472,0)
   Start-Sleep -Milliseconds 500
   if(![LFWindow]::IsIconic($h)){throw 'Expected a minimized window'}
 }
 $timer=[CloseObserver]::new($proc.Handle,$h,$proc.Id)
 $script:closePosted=$true
 $sent=$timer.SentMs
 if($Confirm){
   Start-Sleep -Milliseconds 470
   if([LFWindow]::IsIconic($h)){throw 'Close confirmation hidden behind minimized window'}
   Capture "confirm-$label"; ClickAt 850 489
 }
 # Probe from a separate process (PowerShell) rather than relying on the
 # app's trace. Never touch database contents while it holds the lock.
 if($label -ne 'legacy'){
   $releasedAt=$null; $alive=$false
   $lock=[IO.File]::Open((Join-Path $env:PLUS2STOP_HOME '.catalog.lock'),'Open','ReadWrite','ReadWrite,Delete')
   try{
     do {
       try{$lock.Lock(0,1); $releasedAt=$timer.ElapsedMs; $alive=!$proc.HasExited; $lock.Unlock(0,1)}
       catch [IO.IOException]{if($proc.HasExited){throw}; [void]$proc.WaitForExit(20)}
     }while($null -eq $releasedAt -and $timer.ElapsedMs -lt 6000)
   }finally{$lock.Dispose()}
   "$label,$releasedAt,$alive" | Add-Content "$Out/lock.csv"
 }
 if(!$proc.WaitForExit([math]::Max(0,6000-[int]$timer.ElapsedMs))){
   MeasureWorkers "timeout-$label"
   Write-Warning "Close exceeded 6 seconds: $label"
   # Keep observing; never terminate the app to meet a deadline.
 }
 $timer.Finish()
 $ms=$timer.SignalMs
 $exit=$timer.ExitMs
 $managed=([DateTimeOffset]$proc.ExitTime).ToUnixTimeMilliseconds()
 if($managed -ne $exit){throw "Native and managed process exit timestamps disagree: $label"}
 "$label,$sent,$exit,$ms,$($timer.ElapsedMs)" | Add-Content "$Out/events.csv"
 if($proc.ExitCode -ne 0){throw "Abnormal exit $($proc.ExitCode)"}
 $left=@(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id) and Name='plus2stop_engine.exe'").Count
 $finished=Query $hist "select count(*) from exports where state='finished'"
 $waiting=Query $hist "select count(*) from exports where state='waiting'"
 "$label,$ms,$left,$finished,$waiting" | Tee-Object -FilePath $csv -Append
 if($left -or (Get-Item "$Out/errors-$launchNumber.log").Length){throw "Worker leak or stderr: $label"}
 if($label -ne 'legacy'){
   $trace=Get-Content "$Out/trace-$launchNumber.log" -Raw
   if($trace -notmatch '(?s),draining.*?,writes-done.*?,stores-closed.*?,workers-stopped\s+(\d+),catalog-released.*?,engine-stop\s.*?,engine-stopped'){throw "Incomplete shutdown trace: $label"}
   $released=[long]$Matches[1]
   $times=@{}
   foreach($line in $trace -split '\r?\n'){
     if($line -match '^(\d+),([a-z-]+)$'){$times[$Matches[2]]=[long]$Matches[1]-$sent}
   }
   $phases='wm-destroy','engine-stop','engine-stopped','wm-ncdestroy','loop-quit','com-stop','com-stopped','runner-return','crt-exit'
   foreach($phase in $phases){if(!$times.ContainsKey($phase)){throw "Missing $phase for $label"}}
   $mode=if($Minimized){'minimized'}else{'visible'}
   $values=@($label,$mode,($released-$sent),$timer.HiddenMs,$timer.GoneMs)+$times[$phases]+@(($exit-$sent),$ms)
   ($values -join ',') | Add-Content "$Out/native.csv"
   "$label,$($released-$sent),$($exit-$released),$($exit-$sent)" | Add-Content "$Out/timing.csv"
 }
 foreach($db in $lib,$hist){if((Query $db 'pragma integrity_check;') -ne 'ok'){throw 'Damaged database'}}
 if((Query $hist "select count(*) from exports where state not in ('waiting','finished')") -ne '0'){throw 'Unfinished export'}
 if((Query $lib "select count(*) from photos where rating=5 and json_extract(recipe,'$.temperature')=22") -ne '1'){throw 'Lost edit or rating'}
 if((Query $hist "select count(*) from snapshots where json_extract(recipe,'$.temperature')=22") -lt 1){throw 'Lost history'}
 $original=if(Test-Path $raw){$raw}else{"$raw.moved"}
 if((Get-FileHash $original).Hash -ne $identity){throw 'Original changed'}
 if(@(Get-ChildItem $work -Filter '*.jpg').Count -ne [int]$finished){throw 'Output count mismatch'}
}
'Case,Sent,Exit,SignalMs,ScriptMs' | Set-Content "$Out/events.csv"
'Case,Mode,LeaseMs,HiddenMs,GoneMs,DestroyMs,EngineStartMs,EngineEndMs,NcDestroyMs,QuitMs,ComStartMs,ComEndMs,ReturnMs,CrtMs,ExitMs,SignalMs' | Set-Content "$Out/native.csv"
'Case,ReleaseMs,AfterReleaseMs,ProcessMs' | Set-Content "$Out/timing.csv"
'Case,AcquiredMs,ProcessStillAlive' | Set-Content "$Out/lock.csv"
'Stage,Workers,WorkingSetMiB' | Set-Content "$Out/workers.csv"
if($LegacyBin){
 # Exercise an actual 0.4 database pair, not a hand-constructed schema.
 $candidate=$binPath; $binPath=(Resolve-Path $LegacyBin).Path
 Launch @($raw);Start-Sleep -Milliseconds 2200
 Key '5';Key 'L';Start-Sleep -Milliseconds 1400;ClickAt 141 218; Start-Sleep -Milliseconds 1200
 CloseSample 'legacy'
 if((Query $lib "select count(*) from photos where json_extract(metadata,'$.sha256') is null") -ne '1'){throw 'Expected legacy photo'}
 $binPath=$candidate
 Launch @(); Start-Sleep -Milliseconds 400;Key 'D';Start-Sleep -Milliseconds 800;Capture 'review'
 Key ([char]119);Start-Sleep -Milliseconds 700;ClickAt 951 445;Start-Sleep -Milliseconds 650;Capture 'check-legacy'
 ClickAt 953 520;Start-Sleep -Milliseconds 550;Capture 'trust';ClickAt 865 525
 Start-Sleep -Milliseconds 2300;Capture 'verified';Key ([char]27);Start-Sleep -Milliseconds 2200;Capture 'migrated'
 CloseSample 'migrated'
 if((Query $lib "select json_extract(metadata,'$.sha256') from photos") -ne $identity){throw 'Original not confirmed'}
 Launch @($raw);Start-Sleep -Milliseconds 2200;Capture 'migration-reopened';CloseSample 'reopened'
 return
}
foreach($pass in 1..$CloseChecks){
 Launch @($raw)
 Start-Sleep -Milliseconds 1700
 if($pass -eq 1){
   Key '5';Key 'L';Start-Sleep -Milliseconds 800; ClickAt 141 218;Start-Sleep -Milliseconds 450;Key 'L';Start-Sleep -Milliseconds 400
 }
 ClickAt 1239 28;Start-Sleep -Milliseconds 500;ClickAt 891 671
 $limit=[DateTime]::UtcNow.AddSeconds(30)
 while((Query $hist "select count(*) from exports where state='finished'") -ne $pass){
   if([DateTime]::UtcNow -gt $limit){Capture 'failed-export';throw 'Delivery not completed'}
   Start-Sleep -Milliseconds 120
 }
 if($pass%3 -eq 0){
   # Match the original failure: inspect queue, wait through worker expiry,
   # dismiss the dialog, then immediately request shutdown.
   ClickAt 1032 28;Start-Sleep -Milliseconds 4700;Key ([char]27);Start-Sleep -Milliseconds 350
 }
 CloseSample "delivery-$pass" -Minimized:($pass%2 -eq 0)
}
# Populate the closed QA queue with exact copies of its real export settings.
foreach($i in 1..6){
 sqlite3 $hist "insert into exports(source,recipe,settings,seq,state,note) select source,recipe,settings,$i,'waiting','' from exports where id=1;"
 if($LASTEXITCODE){throw 'Could not seed waiting jobs'}
}
Launch @();Start-Sleep -Milliseconds 400;ClickAt 1025 28;Start-Sleep -Milliseconds 500;Capture 'paused';ClickAt 850 651
$limit=[DateTime]::UtcNow.AddSeconds(8)
while((Query $hist "select count(*) from exports where state='rendering'") -ne 1){
 if([DateTime]::UtcNow -gt $limit){Capture 'failed-resume';throw 'Queue did not resume'}
 Start-Sleep -Milliseconds 70
}
CloseSample 'rendering' -Minimized -Confirm
$remaining=[int](Query $hist "select count(*) from exports where state='waiting'")
if($remaining -ne 5){throw 'Expected current export completed and remainder paused'}
Move-Item $raw "$raw.moved"
Launch @();Start-Sleep -Milliseconds 500;Key 'D';Start-Sleep -Milliseconds 900;Capture 'missing'
CloseSample 'offline'
if((Query $hist "select count(*) from exports where state='waiting'") -ne $remaining){throw 'Unexpected resume on restart'}
# Replace only the disposable path, not the moved copy. Never trust the
# replacement or modify the stored digest; retry after reconnecting the RAW.
$replacement=Get-ChildItem $work -Filter '*.jpg' | Select-Object -First 1
Copy-Item -LiteralPath $replacement.FullName -Destination $raw
Launch @();Start-Sleep -Milliseconds 500;Key 'D';Start-Sleep -Milliseconds 900;Capture 'changed'
if((Query $lib "select json_extract(metadata,'$.sha256') from photos") -ne $identity){throw 'Wrong file adopted'}
Remove-Item -LiteralPath $raw
Move-Item "$raw.moved" $raw
ClickAt 661 556;Start-Sleep -Milliseconds 2300;Capture 'retry'
CloseSample 'reconnect'
Launch @();Start-Sleep -Milliseconds 350;Key 'D';Start-Sleep -Milliseconds 80
MeasureWorkers 'preview';CloseSample 'preview'
foreach($ev in 1,3,2){
 Launch @($raw);Start-Sleep -Milliseconds 1500;ClickAt 1390 316
 Start-Sleep -Milliseconds 250
 [void][LFWindow]::PostMessage($child,258,(48+$ev),1)
 Start-Sleep -Milliseconds 300;Capture "numeric-$ev";CloseSample "numeric-$ev"
 if([double](Query $lib "select json_extract(recipe,'$.exposure') from photos where rating=5") -ne $ev){throw 'Lost focused exposure on close'}
}
# New paths ensure real import work is running at WM_CLOSE. Use hard links
# within the disposable fixture directory to keep disk use bounded.
$batch=New-Item -ItemType Directory (Join-Path $work 'batch')
foreach($i in 1..80){New-Item -ItemType HardLink (Join-Path $batch "$i.ARW") -Target $raw | Out-Null}
Launch @($batch.FullName)
CloseSample 'import' -Confirm
$count=[int](Query $lib 'select count(*) from photos')
if($count -le 1 -or $count -ge 81){throw "Expected partial import; got $count"}
Launch @();Start-Sleep -Milliseconds 300; Key 'Q';Start-Sleep -Milliseconds 300
MeasureWorkers 'survey';CloseSample 'survey'
if((Query $lib 'select count(*) from photos') -ne $count){throw 'Partial import lost on reopen'}
if([double](Query $lib "select json_extract(recipe,'$.exposure') from photos where rating=5") -ne 2){throw 'Lost focused exposure on reopen'}
Write-Output "Partial import: $($count-1)/80, persisted after reopening"
if(@(Import-Csv "$Out/native.csv" | Where-Object {[int]$_.ExitMs -gt 6000 -or [int]$_.SignalMs -gt 6000}).Count){throw 'Native close exceeded six seconds; inspect native.csv, events.csv and trace logs'}
Write-Output "Verified isolated close cycles: $csv"
