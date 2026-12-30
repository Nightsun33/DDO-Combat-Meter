@echo off
setlocal
set "DDOCM_METER=%~f0"
set "DDOCM_TEST=0"
if /i "%~1"=="test" set "DDOCM_TEST=1"
powershell.exe -NoLogo -NoProfile -STA -Command "$ErrorActionPreference='Stop'; $source=[IO.File]::ReadAllText($env:DDOCM_METER); $body=$source.Substring($source.IndexOf('# METER'+' SOURCE')); & ([scriptblock]::Create($body)) -Test:($env:DDOCM_TEST -eq '1')"
if errorlevel 1 pause
exit /b
# METER SOURCE
param([switch]$Test)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,System.Runtime.WindowsRuntime
Add-Type 'using System.Runtime.InteropServices; public static class Pixels { [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(int value); }'
[void][Pixels]::SetProcessDpiAwarenessContext(-4)
[Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime] | Out-Null
[Windows.Graphics.Imaging.BitmapDecoder,Windows.Foundation,ContentType=WindowsRuntime] | Out-Null
[Windows.Storage.Streams.InMemoryRandomAccessStream,Windows.Foundation,ContentType=WindowsRuntime] | Out-Null
$lang=[Windows.Globalization.Language,Windows.Foundation,ContentType=WindowsRuntime]::new('en-US')
$engine=[Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($lang)
if(!$engine){throw 'Install English OCR in Windows language options.'}
$bridge=[System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {$_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetGenericArguments().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'} | Select-Object -First 1
function Wait-Ocr($op,$type){
 $task=$bridge.MakeGenericMethod($type).Invoke($null,@($op))
 if(!$task.Wait(5000)){throw 'OCR timed out'}
 $task.Result
}
function Read-Image($bmp){
 $mem=[IO.MemoryStream]::new()
 $soft=$null
 try{
  $bmp.Save($mem,[Drawing.Imaging.ImageFormat]::Bmp)
  $mem.Position=0
  $stream=[System.IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($mem)
  $decoder=Wait-Ocr ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
  $soft=Wait-Ocr ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  $result=Wait-Ocr ($engine.RecognizeAsync($soft)) ([Windows.Media.Ocr.OcrResult])
  $rows=[Collections.Generic.List[object]]::new()
  $lastY=-100;$reorder=$false
  foreach($line in $result.Lines){
   foreach($word in $line.Words){$r=$word.BoundingRect;break}
   $cy=$r.Y+$r.Height/2
   if($cy -lt $lastY-6){$reorder=$true}
   $lastY=$cy
   $rows.Add([pscustomobject]@{X=$r.X;Y=$cy;H=$r.Height;Text=$line.Text})
  }
  if(!$reorder){foreach($row in $rows){$row.Text}}
  else{
   $parts=@()
   foreach($row in ($rows|Sort-Object Y)){
    if($parts.Count -and ($row.Y-$parts[0].Y) -gt [math]::Max(6.0,$row.H*0.65)){
     (($parts|Sort-Object X).Text -join ' ')
     $parts=@()
    }
    $parts+=$row
   }
   if($parts.Count){(($parts|Sort-Object X).Text -join ' ')}
  }
 }finally{if($soft){$soft.Dispose()};$mem.Dispose()}
}
$script:overlapGaps=0;$script:gaps=0
function Parse-Hit([string]$line){
 $owner='Player';$actor=''
 foreach($rule in $script:rules){
  if($line -match $rule.Pattern){
   $owner=$rule.Kind;$actor=$rule.Name
   $line='You '+$line.Substring($Matches[0].Length)
   break
  }
 }
 if($script:playerPattern){$line=$line -replace $script:playerPattern,'You '}
 if($line -match '\bfor\s+\d\s+[a-z]{3,5}\s+points?\s+of\b'){return}
 if($line -match '\bfor\s+(\d[\d,]*,\d[\d,]*)\s' -and $Matches[1] -notmatch '^\d{1,3}(?:,\d{3})+$'){return}
 $line=($line -replace '(?i)(?<=\d)\s+(?:pcunts|nints|ocints|po[il]nts|p[o0]ints?)\s+of\s+',' points of ' -replace '(?<=\d)\s+[^a-z ]?[o0]ints?\s+of\b',' points of' -replace '\s+',' ' -replace '(?<=\d)\s*[, ]\s*(?=\d{3}\b)','' -replace '\bY[0o]u\b','You' -replace '\bh[1il]t\b','hit' -replace '\b[ft][0o]r\b','for' -replace 'darnage','damage').Trim()
 if($line -notmatch '\b(?:you|your [a-z ''-]{1,55})\s+(?:(?:critically|successfully|sneak)\s+)*(?:hits?|strikes?|crits?|score a critical hit on|attacks?|deals?|do|inflict|cause|blast|shoot)\b'){return}
 $out=$line.Substring($line.IndexOf($Matches[0]))
 if($out -match '\b(?:hits?|strikes?) (?:you|your)\b|\bheal(?:ing)?\b|\brepair\b|\b(?:missed|misses|miss)\b'){return}
 if($out -notmatch '(?:\bfor|\bdeals?|\bdo|\binflict|\bcause)\s*[:+]?\s*(?<amount>[0-9OlI]{1,8})\s*(?:points?\s*(?:of)?\s*)?(?<kind>[a-z -]{0,38}?)\s*(?:damage|dmg)\b'){
  if($out -notmatch '\bfor\s+(?<amount>\d{1,8})\s+(?:points?\s+of\s+)?(?<kind>pierc(?:ing|e)|slash(?:ing)?|bludgeon(?:ing)?|fire|acid|cold|electric(?:ity)?|sonic|force|light|poison|bleed)\s*[.!]?$'){return}
 }
 $digits=$Matches.amount
 $kind=$Matches.kind.Trim().ToLowerInvariant() -replace '^(?:merce|p[il]erce)$','pierce' -replace '^(?:nints|pcunts|oints|p[oi]ints) of ','' -replace '^c (pierce|slash|bludgeon)$','$1' -replace '^poisc$','poison' -replace '^legative$','negative' -replace '^of ',''

 if($digits -notmatch '\d'){return}
 $amount=[long]($digits -replace 'O','0' -replace '[Il]','1')
 if(!$amount){return}
 if($kind -match '^(?:poir |points? of )?pos(?:i?tive|itiv|itve|itive energy)?$' -or ($kind -eq 'pc' -and $out -match '\b(?:skeleton|zombie|wight|ghost|undead|vampire|lich|wraith|mummy|ghoul|spectre|shadow)\b')){$kind='positive'}
 if($kind -in 'fi','fir'){$kind='fire'}
 if($kind -in 'goc','goo'){$kind='good'}
 if($kind -in 'sli','sla','slas'){$kind='slash'}
 if($kind -in 'lil','lig','ligh'){$kind='light'}
 if($kind -in 'posii','posit','positi','positiv','pc positive'){$kind='positive'}
 $group=switch -Regex ($kind){
 '^positive$' {'Positive';break}
 'pierc|slash|bludgeon|physical|missile|puncture' {'Physical';break}
 'fire|electric|lightning|acid|cold|frost|sonic' {'Elemental';break}
 default {'Other'}
 }
 [pscustomobject]@{Source=$owner;Actor=$actor;Damage=$amount;Type=$kind;Group=$group;Critical=($line -match '\bcrit(?:ical(?:ly)?)?\b')}
}
function Get-Recovery([string]$message){
 $line=($message -replace '(?<=\d)[, ]+(?=\d{3}\b)','' -replace '\bY0u\b','You' -replace '\bhea[1I]\b','heal' -replace '\b(?:30ints|p0ints|oints)\b','points' -replace '\s+',' ').Trim()
 if($line -notmatch '\byou (?:heal|repair|regain|recover|are (?:healed|repaired)|were (?:healed|repaired)|receive)\b|\b(?:heals|repairs) you\b'){return}
 if($line -match '\b(?:prevented|absorbed|failed|unable|would|cannot|can|penalty|overheal)\b'){return}
 if($line -notmatch '\b(?:you (?:heal|repair|regain|recover|are (?:healed|repaired)|were (?:healed|repaired)|receive)|(?:heals|repairs) you)\s+(?:(?:yourself|for|by)\s+){0,2}(?<amount>\d{1,8})\s+(?:points? of (?:[\w-]+ ){0,3}(?:damage|healing|repair)|(?:hit points?|hp|health|damage|healing))\b'){return}
 $value=[long]$Matches.amount
 if(!$value){return}
 if($line -match '\byou receive\b' -and $line -notmatch '\b(?:healing|repair|hit points?|hp|health)\b'){return}
 $kind=if($line -match '\b(?:repair(?:s|ed|ing)?|reconstruct(?:ion)?|mass repair)\b'){'Repair'}
 elseif($line -match '\b(?:negative[ -](?:energy|damage|healing)|death aura|negative burst|inflict (?:light|moderate|serious|critical) wounds|harm)\b'){'Negative'}
 else{'Healing'}
 [pscustomobject]@{Damage=$value;Type=$kind;Group='Healing';Critical=$false;Message=$message;Source='Player';Evidence='Recovery'}
}
function Merge-Recovery($lines){
 $buf=''
 foreach($raw in $lines){
  $s=$raw.Trim().TrimEnd([char]92).Trim()
  if(!$s){continue}
  if($buf){
   if($s -notmatch '^(?:[\[(]?combat\b|you\s|your\s|\S+ (?:hits?|attacks?)\b)' -and $buf.Length -lt 200 -and $buf -notmatch '[.!]$'){
    $buf+=' '+$s
    if($buf -match '[.!]$'){ $buf; $buf='' }
    continue
   }
   $buf;$buf=''
  }
  if($s -match '\b(?:was|were|is|are) (?:healed|repaired) by\b|\by[o0]u (?:hea[l1i]|repair|regain|recover|are (?:healed|repaired)|were (?:healed|repaired)|receive)\b|\b(?:heals|repairs) you\b'){$buf=$s}
  else{$s}
 }
 if($buf -and $buf -notmatch '\b(?:from|by|with)\s*$'){$buf}
}
function Normalize-Roll([string]$v){
 ($v -replace '\broll a g(?=\s+\(\+\d+\)[:.,]?\s*critical hit)','roll a 9' -replace '\by[0o]u\b','you' -replace '\br[o0][l1i][l1i]\b','roll' -replace '\bconf[i1l]r(?:m|rn|n)\b','confirm' -replace '\bcr[i1l]t[i1l]ca[l1i]\b','critical' -replace '\bh[il1]t\b','hit' -replace '\s+',' ').Trim()
}
function Target-Key([string]$text){($text.ToLowerInvariant() -replace '\b(?:vv|yv)(?=[a-z]{4})','w' -replace '\bgreen abish\.\s+intruder\b','green abishai intruder' -replace '[^\p{L}\p{N}]','')}
function Is-Restoration([string]$name){
 return $name -match '\b(?:death aura|vigor|healing|heal|cure|repair|reconstruct|restoration|inflict|harm|negative energy burst|regeneration|renewal|lay on hands)\b'
}
function Can-Damage($name,$entry){
 if($name -match '\b(?:close wounds|heal|cure|healing|lay on hands)\b'){return $entry.Type -eq 'positive'}
 if($name -match '\b(?:death aura|inflict|harm|negative energy burst)\b'){
  return $entry.Type -match '^negative(?: energy)?$'
 }
 return !(Is-Restoration $name)
}
function Same-Target([string]$a,[string]$b){
 if(!$a -or !$b){return $false}
 if($a -eq $b){return $true}
 # Compare long OCR names only. Do not merge numbered monsters.
 if($a.Length -ne $b.Length -or $a.Length -lt 9 -or $a -match '\d' -or $b -match '\d'){return $false}
 $diff=0
 for($k=0;$k -lt $a.Length;$k++){
  if($a[$k] -ne $b[$k]){
   if(('0o','il1','vwn','od','ce','rn','uv','wn','bd','ae','iy'|Where-Object {$_.Contains($a[$k]) -and $_.Contains($b[$k])}).Count -eq 0){return $false}
   $diff++
  }
 }
 return ($diff -le 2)
}
function Frame-Key($h){
 if($h.Group -in 'Confirmation','Resisted'){
  $dice=([regex]::Matches(($h.Message -replace '\b[Il][OQ]\b','10'),'\d+')|ForEach-Object {$_.Value}) -join '/'
  return "$($h.Group)|$dice"
 }
 if($h.Group -eq 'Healing'){return "HP|$($h.Damage)"}
 if($h.Group -eq 'Outgoing'){return "OUT|$($h.Recipient)|$($h.Given)|$($h.Ability)"}
 return "$($h.Source)|$($h.Actor)|$($h.Damage)|$($h.Sneak)"
}
function Repair-Overlap($old,$new){
 # Align at least two different ordered observations across a noisy frame.
 $best=0;$rank=0
 for($i=0;$i -lt $new.Count;$i++){
  for($j=0;$j -lt $old.Count;$j++){
   if($old[$j] -ne $new[$i]){continue}
   $x=$i;$y=$j;$count=0;$errors=0;$different=$false
   while($x -lt $new.Count -and $y -lt $old.Count){
    if($old[$y] -eq $new[$x]){
     if($new[$x] -ne $new[$i]){$different=$true}
     $count++;$last=$x+1;$x++;$y++;continue
    }
    if($errors -ge 2){break}
    $errors++
    if($x+1 -lt $new.Count -and $new[$x+1] -eq $old[$y]){$x++}
    elseif($y+1 -lt $old.Count -and $old[$y+1] -eq $new[$x]){$y++}
    else{$x++;$y++}
   }
   if(!$different -or $count -lt 2 -or $count -le $errors -or ($y -lt $old.Count -and $x -lt $new.Count)){continue}
   $score=4*$count-$errors
   if($score -gt $rank){$best=$last;$rank=$score}
  }
 }
 return $best
}
function Set-RecoveryCrit($entry,$name,$banner){
 if(!$name -or !$entry -or $entry.Group -ne 'Healing'){return}
 $effect=($name -replace '^cantrip:\s*','' -replace '[^a-zA-Z0-9]','').ToLowerInvariant()
 $source=($entry.Message -replace '[^a-zA-Z0-9]','').ToLowerInvariant()
 if($effect.Length -lt 4 -or (!$source.Contains($effect) -and ($entry.Message -match '\bfrom\b' -or !(Is-Restoration $name)))){return}
 $entry.Critical=$true;$entry.Evidence='Inferred recovery from Spell Crit'
 $entry|Add-Member -NotePropertyName Spell -NotePropertyValue $name -Force
 $entry|Add-Member -NotePropertyName SpellNotice -NotePropertyValue $banner -Force
}
function Read-Hits($lines){
 if($lines -match '^\s*\(Combat\)\s*:\s*$'){
  $lines=@((($lines -join [char]10) -replace '(?im)^\(Combat\) *: *\n(?=\S)','(Combat): ') -split '\n')
 }
 $spellNotice=''
 $block=$false;$script:tailBlock=$false;$originalRoll=''
 $statusLines=0;$skipStatus=$false
 $spellName='';$spellHeader='';$spellHit=$false
 $target=''
 $confirmation=''
 $pending=''
 foreach($raw in (Merge-Recovery $lines)){
  if($raw -match "^\s*(?:[\[(]?Combat[)\]]?\s*:\s*)?([A-Za-z][\w '\u2019-]{0,50}?)\s+(?:was|were|is|are)\s+(healed|repaired)\s+by\s+(.+?)['\u2019]s\s+(.+?)\s+for\s+([\d,]+)\s+points?\b"){
   $recipient=$Matches[1].Trim();$action=$Matches[2];$caster=$Matches[3].Trim();$ability=$Matches[4];$amount=[long]($Matches[5] -replace ',','')
   if($recipient -ne 'You'){
    if($who.Text.Trim() -and $caster -eq $who.Text.Trim() -and $recipient -ne $caster -and $amount -gt 0){
     $kind='Other'
     foreach($rule in $rules){if($recipient -eq $rule.Name){$kind=$rule.Kind;break}}
     [pscustomobject]@{Group='Outgoing';Damage=0L;Given=$amount;Recipient=$recipient;RecipientKind=$kind;Ability=$ability;Actor=$caster;Source='Player';Type=$action;Message=$raw;Critical=$false;Evidence='Named healer';Block=$true}
    }
    $spellName='';$spellHeader='';$pending='';$confirmation='';$block=$true;continue
   }
  }
  if($spellName -and !$spellHit){
   $bodyText=($raw -replace '^\s*[\[(]?(?:combat|effects)\s*[\])]?\s*:\s*','').Trim()
   $newEntry=$raw -match '^\s*[\[(]?(?:combat|effects)\b'
   if($newEntry){$skipStatus=$false}
   if($bodyText -match '^(?:you (?:hit|strike|attack|deal|inflict|heal|repair|killed|cast|gain|miss|roll)\b|spell crit\b)' -or $bodyText -match '\b(?:hits?|deals?|attacks?)\b.*\bfor\s+\d'){$skipStatus=$false}
   elseif($bodyText -match '^(?:you (?:are (?:hit by|affected by)|receive a penalty|smell blood)\b|.{1,90}\beffect(?: has been removed.*)?$|(?:-+\s*)?penalt\w*\b|[+-]\s*\d+)' -or $raw -match '^\s*[\[(]?effects\b'){$skipStatus=$true}
   if($skipStatus){
    $statusLines++
    if($statusLines -le 22){continue}
    $spellName='';$skipStatus=$false
   }
  }
  if($raw -match 'heal|hea1|heai|repair|recover|regain|receive'){
   $restored=Get-Recovery $raw
   if($restored){Set-RecoveryCrit $restored $spellName $spellNotice;$block=$true;$target='';$spellName='';$spellHeader='';$spellHit=$false;$restored;$pending='';$confirmation='';continue}
  }
  foreach($part in ($raw -split '(?i)(?<=\S)(?<!:)\s+(?=\(?combat\b|you\s+(?:hit|critically|deal)\b)')){
   $piece=$part.Trim().TrimEnd([char]92).Trim()
   if(!$piece){continue}
   $clean=Normalize-Roll $piece
   if($clean -match '\byou (?:attack|killed|roll to confirm|miss|cast|heal|repair)\b|\bspell crit\b|\broll (?:a )?\d+.*:\s*you (?:hit|miss)'){
    $block=$true;$target='';$confirmation=''
   }
   if($piece -match '\bSpe[l1i]{2}\s+cr[i1l]t[t1il]?[^\w\s]{0,3}\s*y[o0]ur\s+(.+)$'){
    $spellNotice=$piece;$statusLines=0;$skipStatus=$false;$spellHeader=$Matches[1];$spellName='';$spellHit=$false;$confirmation='';$target='';$pending=''
   }elseif($spellHeader){
    if($piece -match '\bcombat\b|^you\b'){$spellHeader=''}
    else{$spellHeader+=' '+$piece;$spellNotice+=' '+$piece}
   }
   if($spellHeader){
    if($spellHeader -match '^(.{1,95}?)\s+has\b'){
     $spellName=$Matches[1].Trim();$spellHeader=''
    }elseif($spellHeader.Length -gt 110){$spellHeader=''}
    continue
   }
   if($spellName){
    if($piece -match '^(?:[\[(]?Combat\)?\s*:\s*)?y[o0]u\s+(?:h[i1l]t|deal|inflict|strike)\b'){
     if($spellHit){$spellName=''}
     $spellHit=$true
    }elseif($piece -match '\bcombat\b|^(?:you|your)\b' -or (!$spellHit -and $piece -notmatch '^(?:\S*reater\s+)?\S{0,4}fect[!.]?$')){
     $spellName='';$spellHit=$false
    }elseif(!$spellHit){continue}
   }
   if($piece -match '\byou (?:attack|killed|roll to confirm|miss)\b|\broll (?:a )?\d+.*:\s*you (?:hit|miss)'){$target=''}
   if($clean -match '\byou roll to confirm\b'){
    $originalRoll=$piece;$confirmation=$clean
   }elseif($confirmation){
    if($clean -match '\bcombat\b|\byou (?:hit|attack|heal|sneak)\b'){$confirmation=''}
    else{$confirmation+=' '+$clean;$originalRoll+=' '+$piece}
   }
   if($confirmation){
    if($confirmation -match '\byou roll to confirm (?:a )?critical (?:on|against) (.+?)\s+you roll .*critical hit resisted\b'){
     [pscustomobject]@{Damage=0L;Evidence='Critical hit resisted';Type='Resisted roll';Group='Resisted';Critical=$false;Message=$originalRoll;RollTarget=(Target-Key $Matches[1]);Block=$true}
     $confirmation='';$pending='';$block=$true;continue
    }
    if($confirmation -match '\byou roll to confirm (?:a )?critical (?:on|against) (.+?)\s+you roll (?:a )?(?:\d{1,2}|[Il][OQ]|(?=\(\+\d+\)))\s*(?:\([^)]{1,16}\))?\s*[:;,.]?\s*critical(?: hit)?[!. ]*$'){
     $target=Target-Key $Matches[1]
     [pscustomobject]@{Damage=0L;Evidence='Confirmation roll';Type='Critical confirmation';Group='Confirmation';Critical=$true;Message=$originalRoll;RollTarget=$target;Block=$true}
     $confirmation='';$pending='';$block=$false
    }elseif($confirmation.Length -gt 230){$confirmation=''}
    continue
   }
   if($piece -match '\b(?:combat|y[0o]u|your)\b'){$pending=''}
   $pending=($pending+' '+$piece).Trim()
   $pending=$pending -replace '(?i)(\bfor \d{1,3} points? of )sla(?:s)?[.,]?\z','$1slash' -replace '(?i)(\bfor \d{1,3} points? of )pierc?[.,]?\z','$1pierce' -replace '(?i)(\bfor \d{1,3} points? of )bludg(?:e|eo)?[.,]?\z','$1bludgeon'
   $hit=Parse-Hit $pending
   if($hit){
    if($hit.Source -eq 'Player' -and $pending -match "\byour ([a-z][a-z ':,-]{1,52}?) (?:hits|strikes|deals)\b"){
     $hit|Add-Member -NotePropertyName Ability -NotePropertyValue $Matches[1].Trim()
    }
    $proof=if($hit.Critical){'Explicit damage'}else{''}
    if($spellName -and $spellHit -and $hit.Source -eq 'Player' -and (Can-Damage $spellName $hit)){
     $hit|Add-Member -NotePropertyName SpellNotice -NotePropertyValue $spellNotice
     $hit.Critical=$true
     $proof='Inferred from Spell Crit'
     $hit|Add-Member -NotePropertyName Spell -NotePropertyValue $spellName
    }
    $spellName='';$spellHit=$false
    $victim=''
    if($hit.Source -eq 'Player' -and $hit.Type -match '^(?:pierce|piercing|slash|slashing|bludgeon|bludgeoning)$' -and (Normalize-Roll $pending) -match '\byou (?:critically )?(?:hit|sneak attack|strike) (.+?) for\b'){
     $victim=Target-Key $Matches[1]
     $target=''
    }
    $hit|Add-Member -NotePropertyName Victim -NotePropertyValue $victim
    $hit|Add-Member -NotePropertyName Block -NotePropertyValue $block
    $block=$false
    $hit|Add-Member -NotePropertyName Evidence -NotePropertyValue $proof
    $hit|Add-Member -NotePropertyName Message -NotePropertyValue $pending;$hit;$pending=''}
   elseif($pending.Length -gt 220 -or $pending -match '(?:damage|dmg)[.!]?$'){$pending=''}
  }
 }
 $script:unfinishedRoll=if($confirmation -and $confirmation -notmatch 'failure|failed|miss|not a critical'){$originalRoll}else{''}
 $script:tailBlock=$block
 $script:tailNotice=$spellNotice
 $script:tailSpell=$spellName
}
$script:incidents=[Collections.Generic.List[object]]::new();$script:statusCounts=@{};$script:seenStatus=@{};$script:statusFrame=0;
$events=[Collections.Generic.List[object]]::new()
$clock=[Diagnostics.Stopwatch]::new()
function Record-Component($event,$hit,$time){
 if($event.Group -eq 'Confirmation'){
  $script:attack=$event;$script:primary=$null;$script:components=@();$script:chain=@($event)
  $event.AttackId=$events.Count
  return
 }
 if(!$attack){return}
 if($hit.Block -or $event.Group -in 'Resisted','Healing','Outgoing' -or $event.Spell -or $event.Source -ne 'Player' -or $chain.Count -gt 12 -or ($time-$attack.Seconds -gt 1 -and !$event.WeaponRoll)){
  $script:attack=$null;return
 }
 $target=$hit.Victim
 if(!$target -and $event.Message -match '\byou (?:critically )?(?:hit|strike|sneak attack) (.+?) for\b'){$target=Target-Key $Matches[1]}
 if($event.Group -ne 'Physical' -and !$event.WeaponRoll -and $target -ne $attack.RollTarget){return}
 if(!$target -or !(Same-Target $target $attack.RollTarget)){$script:attack=$null;return}
 $event.AttackId=$attack.AttackId;$script:chain+=$event
 if($event.WeaponRoll){$script:primary=$event}
 if($event.Group -ne 'Physical'){return}
 $script:components+=@($event.Damage)
 $label=$components -join ' + '
 foreach($row in $chain){$row.PhysicalCandidates=$label}
 if($components.Count -gt 1 -and $primary){
  if($primary.Confidence -ne 'Low' -and $primary.Confidence -ne 'Ambiguous' -and $metrics.pos -ge $primary.EventIndex){$metrics.low++}
  $primary.Confidence='Ambiguous'
  $attack.Confidence='Ambiguous'
 }
}
function Attack-Report {
 foreach($roll in $events){
  if($roll.Group -ne 'Confirmation'){continue}
  $parts=@()
  for($ix=$roll.AttackId;$ix -lt $events.Count -and $events[$ix].AttackId -eq $roll.AttackId;$ix++){
   $e=$events[$ix]
   $parts+="$($e.Damage) $($e.Type)$(if($e.SneakAttack){' (sneak)'})"
  }
  [pscustomobject]@{Id=$roll.AttackId;Seconds=$roll.Seconds;Roll=$roll.Message;Assigned=$roll.MatchedDamage;Candidates=$roll.PhysicalCandidates;Ambiguous=($roll.Confidence -eq 'Ambiguous');Sequence=($parts -join ' > ')}
 }
}
function Reset-Turns {
 $script:clipWarnings=0;$script:lastShort=-100;$script:warnUntil=-1
 $script:turns=[Collections.Generic.List[object]]::new()
 $script:turnKeys=@{};$script:turnMissing=0;$script:skipTurns=@{}
 $script:divine=@{Uses=0;Cowered=0;CowerTurns=0;KillTurns=0;Affected=0;BestAffected=0;AverageAffected=0;CowerEnemies=@{};Successful=0;Unknown=0;Destroyed=0;Best=0;Average=0;MaxHD=0;Capacity=0;Enemies=@{}}
}
Reset-Turns
function Update-TurnTotals {
 $d=$script:divine
 $d.Uses=$turns.Count;$d.Successful=0;$d.Destroyed=0;$d.Best=0;$d.Enemies=@{}
 $d.Cowered=0;$d.CowerTurns=0;$d.KillTurns=0;$d.CowerEnemies=@{};$d.BestAffected=0
 foreach($cast in $turns){
  $cast.Affected=$cast.Destroyed+$cast.Cowered
  $cast.Outcome=if($cast.Destroyed -and $cast.Cowered){'Mixed'}elseif($cast.Destroyed){'Destroyed'}elseif($cast.Cowered){'Cowered'}else{'Unconfirmed'}
  if($cast.Affected){$d.Successful++}
  if($cast.Destroyed){$d.KillTurns++}
  if($cast.Cowered){$d.CowerTurns++}
  $d.Destroyed+=$cast.Destroyed;$d.Cowered+=$cast.Cowered
  $d.Best=[math]::Max($d.Best,$cast.Destroyed)
  $d.BestAffected=[math]::Max($d.BestAffected,$cast.Affected)
  $d.MaxHD=[math]::Max($d.MaxHD,$cast.MaxHD)
  $d.Capacity=[math]::Max($d.Capacity,[int]$cast.Capacity)
  foreach($enemy in $cast.Targets){$d.Enemies[$enemy]++}
  foreach($enemy in $cast.CowerTargets){$d.CowerEnemies[$enemy]++}
 }
 $d.Unknown=$d.Uses-$d.Successful
 $d.Affected=$d.Destroyed+$d.Cowered
 $d.Average=[math]::Round($d.Destroyed/[math]::Max(1,$d.Uses),2)
 $d.AverageAffected=[math]::Round($d.Affected/[math]::Max(1,$d.Uses),2)
}
function Check-Edges([string]$text,[double]$time){
 $shortRoll=$text -match '\bturning damage.{0,24}?roll a [0-9ilo]{1,2}\s*[:;.,]?\s*\d{1,3}\s+(?:t(?:o(?:t(?:a)?)?)?\s+)?hit dice of enemies'
 $short=[regex]::Matches($text,'(?i)\bpoints? of (?:fi|goc|goo|sli|sla|slas|lil|lig|p|i|pc|pos|posii|posit|positi|positiv|pier|elec)\s+damage\b').Count
 if($shortRoll -or $short -ge 2 -or ($short -and $time-$script:lastShort -le 4)){
  if($time -gt $script:warnUntil){$script:clipWarnings++}
  $script:warnUntil=$time+8
 }
 if($short){$script:lastShort=$time}
}
function Scan-Turns([string]$text,[double]$at){
 if($text -notmatch 'foes up to|turning damage|turn undead|destroy undead|cower undead'){
  $script:turnMissing++
  if($turnMissing -ge 3){$script:turnKeys=@{};$script:skipTurns=@{}}
  return
 }
 $script:turnMissing=0
 $flat=($text -replace '\s+',' ' -replace '\bY[0o]u\b','You' -replace '\bkil[li1]ed\b','killed' -replace '\bh[i1l]t\b','hit')
 $rolls=[regex]::Matches($flat,'(?i)\byou roll a ([0-9ilo]{1,2})\s*[:;.,]?\s*you hit foes up to (\d{1,3}) hit dice.{0,60}?turning damage.{0,15}?you roll a ([0-9ilo]{1,2})\s*[:;.,]?\s*(\d{1,3}) (?:total hit dice|(?:t(?:o(?:t(?:a)?)?)?[,.;]? )?hit dice of enemies)')
 for($j=0;$j -lt $rolls.Count;$j++){
  $m=$rolls[$j]
  $roll=[int]($m.Groups[1].Value -replace '[il]','1' -replace 'o','0')
  $hd=[int]$m.Groups[2].Value
  $power=[int]($m.Groups[3].Value -replace '[il]','1' -replace 'o','0')
  $cap=[int]$m.Groups[4].Value
  if(!$roll -or $roll -gt 20 -or !$hd -or !$power -or !$cap){continue}
  if($cap -lt 10 -and $hd -ge 10 -and $m.Value -notmatch 'total hit dice'){$cap=$null}
  $key="$roll/$hd/$power"
  if(!$replay -and $null -eq $script:previous){$skipTurns[$key]=$true}
  if($skipTurns[$key]){continue}
  $cast=$turnKeys[$key]
  if($cast -and !$cast.Capacity -and $cap){$cast.Capacity=$cap;$cast.Message=$m.Value;Update-TurnTotals}
  if(!$cast){
   $cast=[pscustomobject]@{Seconds=[math]::Round($at,3);TurnId=$turns.Count+1;EffectivenessRoll=$roll;MaxHD=$hd;TurningRoll=$power;Capacity=$cap;Targets=@();CowerTargets=@();Cowered=0;Affected=0;Destroyed=0;DestroyHits=0;Outcome='Unconfirmed';Message=$m.Value}
   $turns.Add($cast);$turnKeys[$key]=$cast
   Update-TurnTotals
  }
  $start=$m.Index+$m.Length
  $end=if($j+1 -lt $rolls.Count){$rolls[$j+1].Index}else{$flat.Length}
  $section=($flat.Substring($start,$end-$start) -split '(?i)\byou (?:attack|roll to see|hit [^()]{1,60} for \d|cast|heal)\b|\bspell crit\b')[0]
  $cowers=@(foreach($h in [regex]::Matches($section,"(?i)\byou hit ([a-z0-9 '-]{2,60}?) with cower undead\b")){$h.Groups[1].Value.Trim()})
  if($cowers.Count -gt $cast.Cowered){
   $cast.CowerTargets=$cowers;$cast.Cowered=$cowers.Count
   Update-TurnTotals
  }
  $pending=@{};$targets=@();$n=0
  foreach($h in [regex]::Matches($section,"(?i)\byou (?:hit ([a-z0-9 '-]{2,60}?) with destroy undead\b|killed ([a-z0-9 '-]{2,60}?)(?=[.!?,]|\s*\(|$))")){
   if($h.Groups[1].Success){$n++;$pending[$h.Groups[1].Value.Trim()]++;continue}
   $name=$h.Groups[2].Value.Trim()
   if($pending[$name] -gt 0){$pending[$name]--;$targets+=$name}
  }
  $cast.DestroyHits=[Math]::Max($cast.DestroyHits,$n)
  if($targets.Count -gt $cast.Destroyed){
   $cast.Targets=$targets;$cast.Destroyed=$targets.Count;$cast.Outcome='Destroyed'
   Update-TurnTotals
  }
 }
}
function Turn-Export {
 foreach($c in $turns){
  [pscustomobject]@{Seconds=$c.Seconds;Damage=0;Group='Divine';Type='Turn Undead';Source='Player';Actor=$who.Text;Ability='Turn Undead';Critical=$false;Evidence=$c.Outcome;TurnId=$c.TurnId;EffectivenessRoll=$c.EffectivenessRoll;MaxHD=$c.MaxHD;TurningRoll=$c.TurningRoll;Capacity=$c.Capacity;DestroyHits=$c.DestroyHits;Destroyed=$c.Destroyed;Cowered=$c.Cowered;Affected=$c.Affected;CowerTargets=($c.CowerTargets -join ' | ');Outcome=$c.Outcome;TurnTargets=($c.Targets -join ' | ');Message=$c.Message}
 }
}
function Divine-Report {
 $d=$divine
 'DIVINE ABILITIES'
 "Turn Undead   $($d.Uses) uses    /    $($d.Successful) confirmed    /    $($d.Unknown) unconfirmed"
 "Cowered $($d.Cowered) in $($d.CowerTurns) turns    /    Turns with kills $($d.KillTurns)"
 "Affected $($d.Affected)    /    Best $($d.BestAffected)    /    Average $($d.AverageAffected)"
 "Destroyed   $($d.Destroyed)    /    Best $($d.Best)    /    Average $($d.Average)"
 "Max individual HD   $($d.MaxHD)    /    Highest total HD capacity   $($d.Capacity)"
 "Positive damage   $([long]$metrics.types['positive'])    /    Positive healing received   $($metrics.restored.Healing)"
 "Positive damage crits   $($metrics.posCrit)    /    Healing crits   $($metrics.hpCount.Healing)"
 foreach($name in ($d.CowerEnemies.Keys|Sort-Object)){"$name    $($d.CowerEnemies[$name]) cowered"}
 foreach($name in ($d.Enemies.Keys|Sort-Object)){"$name    $($d.Enemies[$name]) destroyed"}
 foreach($c in $turns){"$($c.Seconds)s   Roll $($c.EffectivenessRoll) / $($c.MaxHD) HD   Turning $($c.TurningRoll) / $($c.Capacity) HD   $($c.Outcome)   $($c.Cowered) cowered / $($c.Destroyed) kills"}
 ''
}
function Scan-Status([string]$text,[double]$at){
 $script:statusFrame++
 $found=@{}
 $rx='(?i)\byou\s+(?:were|are|have been)\s+(?<state>incapacitated|killed|resurrected|revived|raised|no longer incapacitated)\b|\byou\s+(?:died|regain consciousness)\b|\byou\s+(?:attack|roll to see if your)\b|\byou roll\s+(?:an?\s+)?(?<roll>[0-9Il]{1,3})\s*[:.,;! ]*\s*arcane\s+s[a-z1]{3,6}\s+failure'
 foreach($m in [regex]::Matches($text,$rx)){
  $kind='Action'
  $key='';$msg=$m.Value
  if($m.Groups['roll'].Success){
   $kind='Arcane failure';$key=$m.Groups['roll'].Value -replace '[Il]','1'
  }elseif($msg -match 'no longer|regain consciousness|raised|revived|resurrected'){$kind='Recovered'}
  elseif($msg -match 'incapacitated'){$kind='Incapacitated'}
  elseif($msg -match 'killed|died'){$kind='Death'}
  $token="$kind/$key"
  $found[$token]++
  $id="$token/$($found[$token])"
  $prior=$seenStatus[$id]
  $seenStatus[$id]=@($statusFrame,$at)
  if(($null -ne $prior -and ($statusFrame-$prior[0] -le 2 -or $at-$prior[1] -lt 1.5)) -or ($null -eq $script:previous -and !$replay)){continue}
  if($kind -eq 'Action'){
   if($null -eq $script:downAt){continue}
   $kind='Activity resumed'
  }
  if($kind -in 'Recovered','Activity resumed'){
   if($null -eq $script:downAt){continue}
   $script:downAt=$null
  }elseif($kind -in 'Death','Incapacitated'){
   if($null -ne $script:downAt -and ($kind -eq 'Incapacitated' -or $downKind -eq 'Death')){continue}
   if($null -eq $script:downAt){$script:downAt=$at}
   $script:downKind=$kind
  }
  $statusCounts[$kind]++
  $incidents.Add([pscustomobject]@{Seconds=[Math]::Round($at,3);Group='Status';Type=$kind;Message=$msg;Source='Player';Actor=$who.Text;Damage=0;Critical=$false;Evidence='Log text'})
 }
}
function Update-Uptime([double]$until){
 $activeTime=0.0;$stopAt=0.0;$idx=0;$down=$false
 foreach($row in $events){
  if($row.Group -notin 'Physical','Elemental','Other','Positive' -or !$row.Damage){continue}
  while($idx -lt $incidents.Count -and $incidents[$idx].Seconds -le $row.Seconds){
   $flag=$incidents[$idx++]
   if($flag.Type -in 'Incapacitated','Death'){$down=$true}
   if($flag.Type -in 'Recovered','Activity resumed'){$down=$false}
  }
  if($down){continue}
  $start=[Math]::Max([double]$row.Seconds,$stopAt)
  $end=[Math]::Min($until,($row.Seconds+5.0))
  for($z=$idx;$z -lt $incidents.Count -and $incidents[$z].Seconds -lt $end;$z++){
   if($incidents[$z].Type -in 'Incapacitated','Death'){$end=$incidents[$z].Seconds;break}
  }
  $activeTime+=[Math]::Max(0.0,($end-$start));$stopAt=$end
 }
 $script:upSeconds=[Math]::Round($activeTime,2)
}
function Add-Frame($lines,[double]$time){
 if($null -eq $script:previous){$script:rollFragment=$null}
 if($rollFragment -and $lines.Count -and $time -ge $rollFragment.At -and ($time-$rollFragment.At) -le 1){
  $first=Normalize-Roll $lines[0]
  if($first -notmatch '\bcombat\b|you roll to confirm' -and $first -match '^(?:.{1,75}?[.!]?\s+)?you roll (?:a )?\d|^critical(?: hit)?[!.]?$'){
   $lines=@($rollFragment.Text)+@($lines)
  }
 }
 $lines=$lines -replace '(?i)(\b(?:for|roll a)\s+\d{1,6})B(?=\s+(?:points?\b|\())','${1}8'
 # Join a clipped outgoing line only to an unlabelled continuation.
 $lines=@($lines -replace '\by[\u00d6\u00f6]u\b','You' -replace 'confirm\s+\.a\b','confirm a' -replace 'critical hit[l1i][.!]?$','Critical Hit!' -replace '[\u00b7\u2022]',' ')
 $lines=@($lines -replace '(?i)(?<=[a-z])\.for (?=\d)',' for ' -replace 'points?[.\u2022 ]+of\b','points of' -replace '^\s*[\[\{]Combat\)\s*[:.,]','(Combat):' -replace '^\s*[30O8\)]f\s+','of ' -replace '^\s*[3\)\]pP][0oO]ints?\s+','points ' -replace '^\s*[3\)\]pP][0oO]ints?\s+of\s+','points of ' -replace '^\s*[\)D]ierce damage','pierce damage' -replace '^\s*[\)3]egative damage','negative damage' -replace '^\s*[\)3]oison damage','poison damage')
 $lines=@($lines -replace '(?<=\d)\s+(?:[dp][o0][i1l]nt[5s]|prmnts|potnts|polntg)\s+of\b',' points of' -replace '\bdamaqe\b','damage' -replace '\bneaative damage','negative damage' -replace 'Death Aljra','Death Aura' -replace 'Lecser Death','Lesser Death' -replace 'Negative Enerqy Burst','Negative Energy Burst' -replace '(\bfor\s+)[Il]([IlO0])(?=\s+points?\s+of\s+(?:negative|fire|cold|acid|evil|slash|pierce|bludgeon)\b)','$1!1$2' -replace 'for\s+!1','for 1')
 $lead=($lines -join ' ').Trim()
 Check-Edges $lead $time
 Scan-Turns $lead $time
 Scan-Status $lead $time
 if($null -ne $script:previous -and $partialHit -and $time -ge $partialAt -and $time-$partialAt -lt 0.65 -and $lead -match '^(?:points?\s+)?(?:of\s+)?(?:acid|negative|sonic|poison|pierce|slash|bludgeon|electric|fire|cold|force|light)\s+damage\b'){
  $lines=@($partialHit)+@($lines);$script:joined++
 }
 $script:partialHit=''
 if($lead -match '(?i)(\byou (?:hit|sneak attack) [^:]{1,55}? for [\d,]+(?: points?(?: of)?)?)$'){$script:partialHit=$Matches[1];$script:partialAt=$time}
 $hits=@(Read-Hits $lines)
 $splitCrit=$lines -match '^\s*\(Combat\)\s*:\s*$'
 if($unfinishedRoll -and $null -ne $script:previous){
  if(!$rollFragment -or $rollFragment.Text -ne $unfinishedRoll){$script:rollFragment=[pscustomobject]@{At=$time;Text=$unfinishedRoll}}
 }else{$script:rollFragment=$null}
 if($weaponRoll -and $time-$weaponRoll.Seconds -gt 1.0){
  $same=$false
  foreach($row in $hits){
   if($row.Group -eq 'Confirmation'){$same=($row.Message -eq $weaponRoll.Message -and $row.RollTarget -eq $weaponRoll.RollTarget);continue}
   if($row.Block -or $row.Spell -or $row.Group -in 'Healing','Outgoing'){$same=$false}
   if($row.Victim){$same=($same -and (Same-Target $row.Victim $weaponRoll.RollTarget));break}
  }
  if(!$same -or $time-$weaponRoll.Seconds -gt 12){$script:weaponRoll=$null}
 }
 if($null -eq $script:previous -or ($weaponRoll -and $time -lt $weaponRoll.Seconds)){$script:weaponRoll=$null}
 try{
 $carry=$script:waitingSpell
 $flat=$lines -join ' '
 $hasBanner=$flat -match '\bspe[l1i]{2}\s+cr[i1l]t[t1il]?\b'
 $barrier=$flat -match '\byou\s+(?:attack|miss|roll|gain|killed|cast|heal|repair|are healed|are repaired)\b'
 if($null -eq $script:previous -or ($hasBanner -and (!$tailSpell -or $tailSpell -ne $script:lastBanner)) -or ($barrier -and !$tailSpell -and !($hits.Count -and $hits[0].Group -eq 'Healing')) -or ($carry -and ($time-$carry.At -gt 1.0 -or $time -lt $carry.At))){
  $carry=$null;$script:waitingSpell=$null
 }
 if($tailSpell -and $hasBanner -and $tailSpell -ne $script:lastBanner -and $null -ne $script:previous){
  $script:waitingSpell=[pscustomobject]@{Name=$tailSpell;Notice=$tailNotice;At=$time}
 }
 if($hasBanner){$carry=$null}
 $script:lastBanner=$tailSpell
 $petTarget=''
 foreach($h in $hits){
  $sneaking=($h.Source -eq 'Player' -and $h.Group -notin 'Healing','Confirmation' -and $h.Message -match '\by[0o]u\s+(?:critically\s+)?sneak\s+attack\b')
  $h|Add-Member -NotePropertyName Sneak -NotePropertyValue $sneaking
  $flag=$false
  if($h.Message -match '\b(?:hits?|strikes?)\s+(.+?)\s+for\s+'){
   $victim=$Matches[1].Trim()
   if($h.Source -eq 'Pet'){$petTarget=$victim}
   elseif($petTarget -and $victim -eq $petTarget -and $h.Source -eq 'Player' -and $h.Message -match '\byou hit\b' -and $h.Type -in 'fire','cold','acid','poison','electric','electricity','lightning'){$flag=$true}
   else{$petTarget=''}
  }else{$petTarget=''}
  $h|Add-Member -NotePropertyName MantleCandidate -NotePropertyValue $flag
 }
 $script:visibleCrit=0;$script:visibleCount=0;$script:visibleSum=0L;$script:visibleHeal=0L
 foreach($item in $hits){if($item.Group -in 'Outgoing','Resisted'){continue};if($item.Group -eq "Confirmation"){$script:visibleCrit++;continue};if($item.Group -eq 'Healing'){$script:visibleHeal+=$item.Damage}else{$script:visibleCount++;$script:visibleSum+=$item.Damage}}
 if(!$hits.Count){return}
 if($null -eq $votes){$script:votes=@{}}
 $keys=@(foreach($h in $hits){Frame-Key $h})
 if($null -ne $script:previous){
  # Recover missed banners on an overlapping frame, even behind newer hits.
  if($events.Count -and $previous.Count){
   foreach($seen in $hits){
    if(!$seen.Spell){continue}
    $key=Frame-Key $seen
    if([array]::IndexOf($previous,$key) -lt 0 -or [array]::IndexOf($keys,$key) -ne [array]::LastIndexOf($keys,$key)){continue}
    $pickIndex=-1
    for($k=$events.Count-1;$k -ge 0 -and $time-$events[$k].Seconds -le 2;$k--){
     if($events[$k].Damage -eq $seen.Damage -and ($events[$k].Message -eq $seen.Message -or ($events[$k].Group -eq 'Healing' -and $seen.Group -eq 'Healing' -and $events[$k].Type -eq $seen.Type -and $time-$events[$k].Seconds -lt .8))){
      if($pickIndex -ge 0){$pickIndex=-1;break}
      $pickIndex=$k
     }
    }
    if($pickIndex -lt 0){continue}
    $last=$events[$pickIndex]
    if(!$last.Spell -and !$last.Critical){
     if($last.Damage -gt 0){$script:recoveredCrits++}
     $last.SpellNotice=$seen.SpellNotice;$last.Spell=$seen.Spell;$last.Critical=$true;$last.Evidence=$seen.Evidence
     Reset-Metrics;$script:tot=$null
    }
   }
  }
  # Reconcile a flickering digit only with independent reads bounded by
  # the same neighboring events. Never rewrite confirmed or healing rows.
  if($events.Count -ge 3 -and $keys.Count -ge 3){
   for($vi=1;$vi -lt $hits.Count-1;$vi++){
    $vh=$hits[$vi]
    if($vh.Group -in 'Healing','Outgoing','Resisted','Confirmation' -or $vh.Critical -or !$vh.Type -or $vh.Damage -lt 10){continue}
    for($vj=$events.Count-2;$vj -ge [math]::Max(1,$events.Count-12);$vj--){
     $oldHit=$events[$vj]
     if($time-$oldHit.Seconds -gt 0.8){break}
     if($oldHit.Damage -eq $vh.Damage -or $oldHit.Critical -or $oldHit.Type -ne $vh.Type -or $oldHit.Source -ne $vh.Source -or $oldHit.SneakAttack -ne $vh.Sneak){continue}
     if(!$hits[$vi-1].Damage -or !$hits[$vi+1].Damage -or $events[$vj-1].Damage -ne $hits[$vi-1].Damage -or $events[$vj+1].Damage -ne $hits[$vi+1].Damage){continue}
     $lhs=[string]$oldHit.Damage;$rhs=[string]$vh.Damage
     if($lhs.Length -ne $rhs.Length){continue}
     $different=0
     for($di=0;$di -lt $lhs.Length;$di++){if($lhs[$di] -ne $rhs[$di]){$different++}}
     if($different -ne 1){continue}
     $voteKey="$vj/$rhs"
     if($votes[$voteKey] -ne $time){$votes[$voteKey]=$time;$votes["c$voteKey"]++}
     if($votes["c$voteKey"] -ge 3){
      $oldHit.Damage=$vh.Damage;$oldHit.Message=$vh.Message;$oldHit.Evidence="OCR consensus (first read $lhs)"
      $oldHit.Confidence='Rechecked';$script:corrected++;Reset-Metrics;$script:tot=$null
     }
     break
    }
   }
  }
  if($votes.Count -gt 128){$votes.Clear()}
  if($keys.Count -ge 3 -and $previous.Count -gt $keys.Count -and $keys[-1] -like 'HP|*' -and $time-$lastKeyTime -lt 0.6){
   $seq0=$keys[-3];$seq1=$keys[-2]
   for($si=2;$si -lt $previous.Count-1;$si++){
    if($previous[$si] -like 'HP|*' -and $previous[$si-2] -eq $seq0 -and $previous[$si-1] -eq $seq1){$script:suppressed++;return}
   }
  }
  # Ignore a short-lived interior crop only if its complete ordered sequence
  # already occurred in the preceding frame. Never discard a new suffix.
  if($keys.Count -ge 2 -and $keys.Count -lt $previous.Count -and $time-$lastKeyTime -le 0.75 -and $keys[0] -ne $keys[-1]){
   for($offset=1;$offset -lt $previous.Count-$keys.Count;$offset++){
    if($previous[$offset] -eq $keys[0] -and ($previous[$offset..($offset+$keys.Count-1)] -join ';') -eq ($keys -join ';')){
     foreach($row in $hits){if($row.Group -in 'Physical','Positive','Other','Elemental'){$script:duplicateCandidates++}}
     $script:suppressed+=$keys.Count;return
    }
   }
  }
  # Re-anchor clipped rows to a recent suffix, allowing one noisy digit.
  if($previous.Count -and $recentKeys.Count -ge 3 -and $keys.Count -ge 3 -and $time-$lastKeyTime -le 0.9){
   for($u=2;$u -lt $keys.Count;$u++){
    if($keys[$u-1] -ne $recentKeys[-2] -or $keys[$u-2] -ne $recentKeys[-3] -or $keys[$u] -eq $recentKeys[-1]){continue}
    $lhs=$recentKeys[-1].Split('|');$rhs=$keys[$u].Split('|')
    if($lhs.Count -ne 4 -or $rhs.Count -ne 4 -or $lhs[0] -ne $rhs[0] -or $lhs[1] -ne $rhs[1] -or $lhs[3] -ne $rhs[3] -or $lhs[2].Length -lt 3 -or $lhs[2].Length -ne $rhs[2].Length){continue}
    $numDiff=0
    for($d=0;$d -lt $lhs[2].Length;$d++){if($lhs[2][$d] -ne $rhs[2][$d]){$numDiff++}}
    if($numDiff -eq 1 -and $events.Count -and $events[-1].Type -eq $hits[$u].Type){
     $keys[$u]=$recentKeys[-1];$script:suppressed++
    }
   }
  }
  # Don't replay a stationary screen because one recovery amount flickered.
  if($previous.Count -ge 2 -and $previous.Count -eq $keys.Count -and $time-$lastKeyTime -lt 0.7){
   $changes=@(for($z=0;$z -lt $keys.Count;$z++){if($previous[$z] -ne $keys[$z]){$z}})
   if($changes.Count -eq 1 -and $keys[$changes[0]] -like 'HP|*' -and $previous[$changes[0]] -like 'HP|*' -and $changes[0] -lt $keys.Count-1){$script:suppressed++;return}
  }
  if($keys.Count -eq $previous.Count -and ($keys -join ";") -eq ($previous -join ";")){return}
  if($keys.Count -lt $previous.Count -and ($previous[0..($keys.Count-1)] -join ';') -eq ($keys -join ';')){return}
  $n=[math]::Min($previous.Count,$keys.Count)
  for(;$n -gt 0;$n--){
   if(($previous[($previous.Count-$n)..($previous.Count-1)] -join ';') -eq ($keys[0..($n-1)] -join ';')){break}
  }
  if($n -eq 1 -and $previous.Count -gt 1 -and $keys.Count -gt 1 -and $hits[0].Group -notin "Confirmation","Resisted" -and $hits[0].Message -match "^.{0,15}You (?:hit|sneak attack)" -and $lead -match "(?i)you attack .{1,65}?you roll" -and $lead.IndexOf($hits[0].Message) -gt 0 -and ($lead.Substring(0,$lead.IndexOf($hits[0].Message)) -match "(?i)you attack .{1,65}?you roll") -and $time-$lastKeyTime -gt 1.5){$n=0;$previous=@()}
  if(!$n -and $previous.Count){
   # Recover overlap if a partly clipped or misread earlier row changed.
   $n=Repair-Overlap $previous $keys
   if(!$n -and $recentKeys.Count -and $time-$lastKeyTime -le 1.5){$n=Repair-Overlap $recentKeys $keys}
   if($n){
    $script:suppressed+=$n;$script:repairs++
    for($z=0;$z -lt $n;$z++){if($hits[$z].Group -eq 'Confirmation'){$script:duplicateRolls++}}
   }else{
    $end=[array]::IndexOf($keys,$previous[-1])
    if($end -ge 0){$n=$end+1}else{$script:overlapGaps++;$script:gaps++}
   }
  }
  if(!$previous.Count){$script:recentKeys=@()}
  if($n -lt $keys.Count){
   $script:recentKeys=@((@($recentKeys)+@($keys[$n..($keys.Count-1)]))|Select-Object -Last 18)
   $script:lastKeyTime=$time
  }
  for($i=$n;$i -lt $hits.Count;$i++){
   $h=$hits[$i]
   if($carry){
    if($h.Group -eq 'Healing'){Set-RecoveryCrit $h $carry.Name $carry.Notice}
    elseif((Can-Damage $carry.Name $h) -and $h.Source -eq 'Player' -and $h.Group -notin 'Healing','Confirmation' -and !$h.Critical -and $h.Message -match '\byou (?:hit|deal|inflict)\b'){
     $h|Add-Member -NotePropertyName Spell -NotePropertyValue $carry.Name -Force
     $h|Add-Member -NotePropertyName SpellNotice -NotePropertyValue $carry.Notice -Force
     $h.Critical=$true;$h.Evidence='Inferred from previous frame Spell Crit'
    }
    $script:waitingSpell=$null;$carry=$null
   }
   $linked=''
   if($h.Block -or $h.Spell -or $h.Group -eq 'Healing'){$script:weaponRoll=$null}
   # Prefer a regular physical hit over incidental damage in the same attack.
   $defer=$false
   if($weaponRoll -and $h.Victim -and (Same-Target $h.Victim $weaponRoll.RollTarget) -and ($h.Sneak -or $h.Damage -le 5)){
    for($j=$i+1;$j -lt [math]::Min($hits.Count,($i+7));$j++){
     $next=$hits[$j]
     if($next.Block -or $next.Spell -or $next.Group -in 'Healing','Confirmation','Outgoing'){break}
     if($next.Victim){
      if($next.Victim -eq $h.Victim -and !$next.Sneak -and $next.Damage -gt 5){
       $defer=$true
       $next|Add-Member -NotePropertyName Review -NotePropertyValue $true -Force
      }
      break
     }
    }
   }
   if($h.Victim -and $weaponRoll -and !$defer){
    if((Same-Target $h.Victim $weaponRoll.RollTarget) -and !$h.Spell){
     if($h.Victim -ne $weaponRoll.RollTarget -or $time-$weaponRoll.Seconds -gt 1.0){$h|Add-Member -NotePropertyName Review -NotePropertyValue $true -Force}
     $linked=$weaponRoll.Message
     $weaponRoll.RollMatched=$true
     $weaponRoll.MatchedDamage=$h.Damage
     if(!$h.Critical){
      $h.Critical=$true
      $h.Evidence=if($time-$weaponRoll.Seconds -gt 0.001){'Inferred from previous frame weapon roll'}else{'Inferred from same-target roll'}
     }
    }
    $script:weaponRoll=$null
   }
   if(!$linked -and !$h.Critical -and $h.Damage -ge 1000 -and $h.Message -match '\bhit (.+?) for [\d,]+ .*?after ([\d,]+) were'){
    $whoHit=Target-Key $Matches[1];$blockedAmount=$Matches[2];$sameReading=$false
    for($ri=$events.Count-1;$ri -ge 0 -and $time-$events[$ri].Seconds -le .15;$ri--){
     $prior=$events[$ri]
     if($prior.Group -eq 'Confirmation'){break}
     if($prior.Seconds -lt [math]::Round($time,3) -and $prior.Critical -and $prior.Damage -eq $h.Damage -and $prior.Source -eq $h.Source -and $prior.Message -match '\bhit (.+?) for [\d,]+ .*?after ([\d,]+) were' -and $Matches[2] -eq $blockedAmount -and (Target-Key $Matches[1]) -eq $whoHit){$sameReading=$true;break}
    }
    if($sameReading){$script:suppressed++;continue}
   }
   if($h.Spell -and $h.Critical -and $h.Group -ne 'Healing' -and $splitCrit -and $h.SpellNotice){
    $plain=($h.SpellNotice -replace '^.*?Spell','Spell').Trim()
    if($plain -and ($lines -join [char]10) -match ('(?im)^\(Combat\) *: *\n'+[regex]::Escape(($plain -split ' has ')[0]))){$script:recoveredCrits++}
   }
   $events.Add([pscustomobject]@{AuraWindow=$false;EventIndex=($events.Count+1);AttackId=0;PhysicalCandidates="";Recipient=$h.Recipient;RecipientKind=$h.RecipientKind;OutgoingHP=$h.Given;Ability=$h.Ability;Confidence=$(if($linked){if($h.Sneak -or $h.Damage -le 5 -or $h.Review){'Low'}else{'Same target'}}elseif($h.Critical -and $h.Spell){'Spell inferred'});SneakAttack=$h.Sneak;RollTarget=$h.RollTarget;RollMatched=$false;MatchedDamage=0L;WeaponRoll=$linked;Seconds=[math]::Round($time,3);PossibleMantle=$h.MantleCandidate;MantleCandidate=($mantle.Checked -and $h.MantleCandidate);Source=$(if($h.Source){$h.Source}else{'Player'});Actor=$(if($h.Actor){$h.Actor}else{$who.Text});Damage=$h.Damage;Type=$h.Type;Group=$h.Group;Critical=$h.Critical;Spell=$h.Spell;SpellNotice=$h.SpellNotice;Evidence=$h.Evidence;Message=$h.Message})
   $rowNow=$events[-1]
   if($rowNow.Type -match '^negative' -and $rowNow.Source -eq 'Player'){
    for($ix=$events.Count-2;$ix -ge 0 -and $rowNow.Seconds-$events[$ix].Seconds -le .25;$ix--){
     $priorRow=$events[$ix]
     if($priorRow.Source -ne 'Player' -or $priorRow.Type -notmatch '^negative' -or (($rowNow.Group -eq 'Healing') -eq ($priorRow.Group -eq 'Healing'))){continue}
     $healRow=if($rowNow.Group -eq 'Healing'){$rowNow}else{$priorRow}
     if($healRow.Message -match 'death aura' -and ($healRow -eq $priorRow -or $rowNow.Seconds -eq $priorRow.Seconds)){
      $rowNow.AuraWindow=$true;$priorRow.AuraWindow=$true
     }
    }
   }
   Record-Component $events[-1] $h $time
   if($h.Group -eq 'Confirmation'){$script:weaponRoll=$events[-1]}
  }
 }
 $script:previous=$keys
 }finally{if($script:tailBlock){$script:weaponRoll=$null;$script:attack=$null}}
}
function Get-Rate($now,$span){
 $sum=0L
 for($j=$events.Count-1;$j -ge 0 -and $events[$j].Seconds -gt ($now-$span);$j--){if($events[$j].Group -ne 'Healing'){$sum+=$events[$j].Damage}}
 $sum/[math]::Min([double]$span,[math]::Max(1.0,[double]$now))
}
$sample=@('You hit Kobold for 1,250 points of pierce damage.','You critically hit Kobold for 4200 points of fire damage.','Kobold hits you for 900 points of fire damage.')
if($Test){
 $script:overlapGaps=0;$script:gaps=0
 $b=[Drawing.Bitmap]::new(1300,155)
 $g=[Drawing.Graphics]::FromImage($b)
 $g.Clear([Drawing.Color]::Black)
 for($i=0;$i -lt 3;$i++){$g.DrawString($sample[$i],[Drawing.Font]::new('Arial',24),[Drawing.Brushes]::White,5,45*$i)}
 $g.Dispose()
 $lines=@(Read-Image $b);$b.Dispose();$lines
 $script:previous=@()
 Add-Frame $lines 1
 Add-Frame $lines 2
 Add-Frame @($sample[1],$sample[0]) 15
 if($events.Count -ne 3 -or (Get-Rate 20 10) -ne 125 -or (Get-Rate 20 30) -ne 335 -or !$events[1].Critical -or $events[0].Group -ne 'Physical' -or $events[1].Group -ne 'Elemental'){throw 'Meter test failed'}
 'OCR and rolling tests passed'
}
Add-Type -ReferencedAssemblies System.Drawing,System.Windows.Forms -TypeDefinition @'
using System;
using System.Drawing;
using System.Windows.Forms;
public sealed class MeterSelection : Form {
 Point start;
 Rectangle selection;
 bool dragging;
 public Rectangle Selected {get;private set;}
 public MeterSelection(){
  FormBorderStyle=FormBorderStyle.None; StartPosition=FormStartPosition.Manual;
  AutoScaleMode=AutoScaleMode.None; Bounds=SystemInformation.VirtualScreen;
  TopMost=true; ShowInTaskbar=false; BackColor=Color.Black; Opacity=.42;
  Cursor=Cursors.Cross; KeyPreview=true; DoubleBuffered=true;
 }
 protected override void OnKeyDown(KeyEventArgs e){
  if(e.KeyCode==Keys.Escape)DialogResult=DialogResult.Cancel;
 }
 protected override void OnMouseDown(MouseEventArgs e){
  if(e.Button==MouseButtons.Right){DialogResult=DialogResult.Cancel;return;}
  if(e.Button!=MouseButtons.Left)return;
  start=e.Location;dragging=true;Capture=true;selection=Rectangle.Empty;
 }
 void UpdateBox(Point p){
  selection=Rectangle.FromLTRB(Math.Min(p.X,start.X),Math.Min(p.Y,start.Y),Math.Max(p.X,start.X),Math.Max(p.Y,start.Y));
 }
 protected override void OnMouseMove(MouseEventArgs e){
  if(!dragging)return;
  UpdateBox(e.Location);Invalidate();
 }
 protected override void OnPaint(PaintEventArgs e){
  if(selection.Width<1||selection.Height<1)return;
  using(var pen=new Pen(Color.Cyan,3)) e.Graphics.DrawRectangle(pen,selection);
 }
 protected override void OnMouseUp(MouseEventArgs e){
  if(!dragging||e.Button!=MouseButtons.Left)return;
  dragging=false;Capture=false;UpdateBox(e.Location);
  if(selection.Width<60||selection.Height<14){DialogResult=DialogResult.Cancel;return;}
  Selected=RectangleToScreen(selection);DialogResult=DialogResult.OK;
 }
 public static bool Check(){
  using(var w=new MeterSelection()){
   w.OnMouseDown(new MouseEventArgs(MouseButtons.Left,1,110,88,0));
   w.OnMouseMove(new MouseEventArgs(MouseButtons.Left,0,15,15,0));
   using(var b=new Bitmap(140,100))
   using(var g=Graphics.FromImage(b))
   using(var e=new PaintEventArgs(g,new Rectangle(0,0,140,100))){
    w.OnPaint(e);if(b.GetPixel(15,15).G<100)return false;
   }
   w.OnMouseUp(new MouseEventArgs(MouseButtons.Left,1,10,8,0));
   if(w.Selected.Width!=100||w.Selected.Height!=80)return false;
  }
  using(var w=new MeterSelection()){
   w.OnMouseDown(new MouseEventArgs(MouseButtons.Left,1,0,0,0));
   w.OnMouseUp(new MouseEventArgs(MouseButtons.Left,1,1,1,0));
   return w.DialogResult==DialogResult.Cancel;
  }
 }
}
'@
function Select-Region {
 $script:pick=$null
 $pickerWindow=$null
 try{
  $pickerWindow=[MeterSelection]::new()
  if($pickerWindow.ShowDialog() -eq 'OK'){
   $script:pick=$pickerWindow.Selected
   $script:region=$pick
  }
 }catch{$state.Text="Selection error: $($_.Exception.GetBaseException().Message)"}
 finally{if($pickerWindow){$pickerWindow.Dispose()}}
}
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Threading;
using System.Diagnostics;
using System.Collections.Generic;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class QuestPanel {
 [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h,out Rectangle r);
 [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h,ref Point p);
 [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
 public static Rectangle Client(IntPtr h){
  Rectangle r;Point p=new Point();
  if(h==IntPtr.Zero||IsIconic(h)||!GetClientRect(h,out r)||!ClientToScreen(h,ref p))return Rectangle.Empty;
  return new Rectangle(p,r.Size);
 }
 static bool Gold(byte[] a,int n){return a[n+2]>145&&a[n+1]>125;}
 public static Rectangle Find(Bitmap b){
  int w=b.Width,h=b.Height;
  if(w<315||h<26)return Rectangle.Empty;
  var d=b.LockBits(new Rectangle(0,0,w,h),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
  int stride=d.Stride;
  var a=new byte[stride*h];
  try{Marshal.Copy(d.Scan0,a,0,a.Length);}finally{b.UnlockBits(d);}
  for(int y=8;y<h-16;y++)for(int x=w-16;x>=311;x--){
   int k=y*stride+x*4;
   if(!Gold(a,k)||!Gold(a,k+56)||!Gold(a,k+stride*8))continue;
   int red=0,edge=0,inner=0;
   for(int i=0;i<15;i++){
    if(Gold(a,k+i*4))edge++;
    if(i<13&&Gold(a,k+i*stride))edge++;
    int j=k+3*stride+i*4;
    if(a[j+2]>a[j+1]+35)red++;
    if(Gold(a,k+stride+i*4))inner++;
   }
   if(edge<23||red<6||inner>3)continue;
   int curve=0;
   for(int j=5;j<=11;j++){
    int p=k+(j*stride)-310*4+Math.Max(0,j-6)*4;
    if(Gold(a,p)||Gold(a,p-4)||Gold(a,p+4))curve++;
   }
   if(curve<5)continue;
   int whites=0;
   for(int j=y-3;j<=y+12;j++)for(int i=x-292;i<x-10;i++){
    int n=j*stride+i*4;
    if(a[n]>165&&a[n+1]>165&&a[n+2]>165)whites++;
   }
   if(whites>=22)return new Rectangle(x-292,y-6,282,22);
  }
  return Rectangle.Empty;
 }
}
public sealed class LogFrame {
 public double Time; public Bitmap Image;
}
public sealed class OcrWindow {
 class Hit {
  public string Target,Raw,Value,Kind;public int Index,Start;
 }
 static readonly System.Text.RegularExpressions.Regex amount=new System.Text.RegularExpressions.Regex(
  @"\b(?:you|y0u)\s+(?:hit|sneak attack|strike)\s+([^:]{1,60}?)\s+for\s+(\d[\d,]{0,11})(?=\s)",System.Text.RegularExpressions.RegexOptions.IgnoreCase);
 readonly List<Hit> hits=new List<Hit>();
 public readonly double Time;
 readonly string[] lines;
 public int Repairs;
 public OcrWindow(string[] input,double t){
  lines=input;Time=t;
  for(int i=0;i<input.Length;i++){
   foreach(System.Text.RegularExpressions.Match m in amount.Matches(input[i]+" ")){
    string raw=m.Groups[2].Value,who=m.Groups[1].Value.ToLowerInvariant();
    string tail=input[i].Substring(m.Groups[2].Index+raw.Length)+(i+1<input.Length?" "+input[i+1]:"");
    string kind=System.Text.RegularExpressions.Regex.Match(tail.ToLowerInvariant(),@"\b(slash|pierce|acid|fire|cold|electric|negative|poison|sonic|light|force|bludgeon)\b").Value;
    hits.Add(new Hit{Target=who,Raw=raw,Value=raw.Replace(",",""),Index=i,Start=m.Groups[2].Index,Kind=kind});
   }
  }
 }
 static bool Near(string a,string b){
  if(a.Length==b.Length){
   int n=0;for(int i=0;i<a.Length;i++)if(a[i]!=b[i])n++;
   return n==1;
  }
  return a.Length==b.Length+1 && b.Length>=4 && a.Remove(a.Length-4,1)==b;
 }
 static bool Anchor(List<Hit> a,int i,List<Hit> b,int j){
  return i>=0 && j>=0 && i<a.Count && j<b.Count && a[i].Value==b[j].Value;
 }
 public string[] Review(OcrWindow[] context){
  string[] output=(string[])lines.Clone();Repairs=0;
  for(int i=hits.Count-1;i>=0;i--){
   Hit h=hits[i];if(h.Value.Length<2)continue;
   Dictionary<string,int> counts=new Dictionary<string,int>();
   int original=1,high=0;string pick=null;
   foreach(var other in context){
    if(other==this||Math.Abs(other.Time-Time)>0.65)continue;
    var source=other.hits;
    for(int j=0;j<source.Count;j++){
     Hit p=source[j];
     if(p.Target!=h.Target || (p.Kind!="" && h.Kind!="" && p.Kind!=h.Kind))continue;
     bool left=Anchor(hits,i-1,source,j-1),right=Anchor(hits,i+1,source,j+1);
     if(!left&&!right)continue;
     if(p.Value==h.Value){original++;break;}
     if(!Near(h.Value,p.Value))continue;
     if(p.Value.Length!=h.Value.Length){
      if(!System.Text.RegularExpressions.Regex.IsMatch(p.Raw,@"^\d{1,3},\d{3}$") || h.Raw.Contains(","))continue;
     }else if(!(left&&right || left&&Anchor(hits,i-2,source,j-2) || right&&Anchor(hits,i+2,source,j+2)))continue;
     int count;counts.TryGetValue(p.Raw,out count);counts[p.Raw]=++count;
     if(count>high){high=count;pick=p.Raw;}
     break;
    }
   }
   if(high>=2 && (high>=original*2 || (high>original && pick.Contains(",") && h.Raw.Contains(",")))){
    output[h.Index]=output[h.Index].Remove(h.Start,h.Raw.Length).Insert(h.Start,pick);Repairs++;
   }
  }
  for(int line=0;line<output.Length;line++){
   var bad=System.Text.RegularExpressions.Regex.Match(output[line],@"(?i)\bfor[\s\u2022\u00b7]+(\d{5,7})(?=\s|$)");
   if(!bad.Success)continue;
   string digits=bad.Groups[1].Value;
   string window=output[line]+(line+1<output.Length?" "+output[line+1]:"");
   string block=System.Text.RegularExpressions.Regex.Match(window,@"(?i)after\s+([\d,]+)").Groups[1].Value;
   string winner=null;bool conflict=false;
   foreach(var other in context){
    if(other==this||Math.Abs(other.Time-Time)>.65)continue;
    for(int k=0;k<other.lines.Length;k++){
     var match=System.Text.RegularExpressions.Regex.Match(other.lines[k],@"(?i)\bfor[\s\u2022\u00b7]+(\d{1,3}),(\d{3})(?=\s|$)");
     if(!match.Success)continue;
     string x=match.Groups[1].Value,y=match.Groups[2].Value;
     if(x+y==digits){conflict=true;break;}
     if(!digits.StartsWith(x)||digits.Length<=x.Length+3)continue;
     string near=other.lines[k]+(k+1<other.lines.Length?" "+other.lines[k+1]:"");
     if(!digits.EndsWith(y) && !(digits.Length>=6 && block.Length>=3 && near.Contains("after "+block+" ") && digits.EndsWith(y.Substring(1))))continue;
     string value=x+","+y;
     if(winner!=null && winner!=value)conflict=true;
     winner=value;
    }
   }
   if(winner!=null&&!conflict){output[line]=output[line].Remove(bad.Groups[1].Index,digits.Length).Insert(bad.Groups[1].Index,winner);Repairs++;}
  }
  return output;
 }
}
public class CachedMask {
 public int W,H,Trim; public int[] Rows; public double Time; public byte[] Bits,Light;
 public Bitmap Restore(){return Restore(false);}
 public Bitmap Restore(bool alternate){var src=alternate?Light:Bits;
  var b=new Bitmap(W,H,PixelFormat.Format32bppArgb);
  var d=b.LockBits(new Rectangle(0,0,W,H),ImageLockMode.WriteOnly,b.PixelFormat);
  try{
   int[] pixels=new int[W*H];
   for(int i=0;i<pixels.Length;i++) pixels[i]=(src[i>>3]&(1<<(i&7)))!=0?-1:-16777216;
   Marshal.Copy(pixels,0,d.Scan0,pixels.Length);
  }finally{b.UnlockBits(d);}
  return b;
 }
}
// DCM1: changed OCR masks only. One independently compressed block per frame.
public sealed class DiagnosticWriter : IDisposable {
 class Entry {public CachedMask Frame;public bool Major;}
 readonly Queue<Entry> q=new Queue<Entry>();
 readonly System.IO.BinaryWriter output;
 readonly Thread thread;
 readonly double origin;
 double duration; long queued;
 bool ending;
 public volatile string Error;
 public volatile int Skipped,Written;
 long byteCount;
 public long Bytes{get{return Interlocked.Read(ref byteCount);}}
 public readonly string Path;
 public DiagnosticWriter(string path,double start){
  Path=path;origin=start;
  output=new System.IO.BinaryWriter(new System.IO.FileStream(path,System.IO.FileMode.CreateNew,System.IO.FileAccess.Write,System.IO.FileShare.Read,65536));
  try{
   output.Write(0x314d4344);
   thread=new Thread(WriteLoop);thread.IsBackground=true;thread.Priority=ThreadPriority.BelowNormal;thread.Start();
  }catch{output.Dispose();throw;}
 }
 public void Offer(CachedMask frame,bool major){
  if(Error!=null)return;
  lock(q){
   int size=frame.Bits.Length*2;
   if(ending)return;
   if(q.Count>=64 || queued+size>4194304){Skipped++;return;}
   queued+=size;q.Enqueue(new Entry{Frame=frame,Major=major});Monitor.Pulse(q);
  }
 }
 void WriteLoop(){
  try{
   double last=0;
   using(var buf=new System.IO.MemoryStream()){
    while(true){
     Entry e;
     lock(q){
      while(q.Count==0&&!ending)Monitor.Wait(q);
      if(q.Count==0)break;
      e=q.Dequeue();queued-=e.Frame.Bits.Length*2;
     }
     var m=e.Frame;buf.SetLength(0);
     using(var zip=new System.IO.Compression.DeflateStream(buf,System.IO.Compression.CompressionLevel.Fastest,true)){
      zip.Write(m.Bits,0,m.Bits.Length);zip.Write(m.Light,0,m.Light.Length);
     }
     if(output.BaseStream.Position+buf.Length+64>268435456){Error="256 MiB recording limit reached";break;}
     output.Write(e.Major?(byte)1:(byte)2);output.Write(Math.Max(0,m.Time-origin));output.Write(m.W);output.Write(m.H);
     output.Write((int)buf.Length);output.Write(buf.GetBuffer(),0,(int)buf.Length);
     last=Math.Max(0,m.Time-origin);Written++;System.Threading.Interlocked.Exchange(ref byteCount,output.BaseStream.Position);
    }
   }
   output.Write((byte)0);output.Write(Error==null?Math.Max(last,duration):last);output.Write(Error==null?Skipped:-1);
  }catch(Exception ex){Error=ex.Message;}
  finally{try{output.Dispose();}catch(Exception ex){Error=ex.Message;}lock(q){q.Clear();}}
 }
 public void Finish(double end){
  lock(q){if(!ending){duration=end-origin;ending=true;Monitor.Pulse(q);}}
  thread.Join();
 }
 public void Dispose(){Finish(origin);}
}
public sealed class DiagnosticReader : IDisposable {
 readonly System.IO.BinaryReader r;
 public bool Major;
 public int Skipped;
 public bool Limited;
 public double Duration;
 int w,h,count;
 long decoded;
 public DiagnosticReader(string path){
  r=new System.IO.BinaryReader(System.IO.File.OpenRead(path));
  try{if(r.BaseStream.Length>268435456 || r.ReadInt32()!=0x314d4344)throw new System.IO.InvalidDataException("Invalid DDO diagnostic header.");}
  catch{r.Dispose();throw;}
 }
 static void Fill(System.IO.Stream z,byte[] dst){
  int i=0;while(i<dst.Length){int n=z.Read(dst,i,dst.Length-i);if(n<=0)throw new System.IO.InvalidDataException("Incomplete mask.");i+=n;}
 }
 public CachedMask Read(){
  int tag=r.ReadByte();double t=r.ReadDouble();
  if(!(t>=Duration && t<=604800))throw new System.IO.InvalidDataException("Invalid timestamp.");
  Duration=t;
  if(tag==0){
   Skipped=r.ReadInt32();
   Limited=Skipped==-1;if(Limited)Skipped=0;
   if(Skipped<0 || r.BaseStream.Position!=r.BaseStream.Length)throw new System.IO.InvalidDataException("Incomplete diagnostic recording.");
   return null;
  }
  int x=r.ReadInt32(),y=r.ReadInt32(),n=r.ReadInt32();
  if((tag!=1&&tag!=2)||x<1||y<1||x>8192||y>8192||x*y>1600000||(w!=0&&(w!=x||h!=y))||n<1||n>410000||++count>500000)
   throw new System.IO.InvalidDataException("Invalid diagnostic frame.");
  w=x;h=y;Major=tag==1;int size=(w*h+7)/8;
  if((decoded+=2*size)>16000000000L)throw new System.IO.InvalidDataException("Recording too large.");
  byte[] data=r.ReadBytes(n);
  if(data.Length!=n)throw new System.IO.EndOfStreamException();
  var m=new CachedMask{W=w,H=h,Time=t,Bits=new byte[size],Light=new byte[size]};
  using(var z=new System.IO.Compression.DeflateStream(new System.IO.MemoryStream(data),System.IO.Compression.CompressionMode.Decompress)){
   Fill(z,m.Bits);Fill(z,m.Light);if(z.ReadByte()!=-1)throw new System.IO.InvalidDataException("Invalid mask length.");
  }
  return m;
 }
 public void Dispose(){r.Dispose();}
}
public class MaskCache {
 public DiagnosticWriter Recorder;
 readonly Queue<CachedMask> ring=new Queue<CachedMask>();
 readonly Queue<CachedMask> pending=new Queue<CachedMask>();
 byte[] prev,buf; long memory;
 public static int Seconds=10,Rate=30; public int Dropped,Sampled,Changed,Peak;
 public int Count{get{lock(ring)return pending.Count;}}
 public void Push(Bitmap b,double t,bool simulation){
  int w=b.Width,h=b.Height;
  if(buf==null||buf.Length!=w*h*4)buf=new byte[w*h*4];
  var d=b.LockBits(new Rectangle(0,0,w,h),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
  try{Marshal.Copy(d.Scan0,buf,0,buf.Length);}finally{b.UnlockBits(d);}
  var bits=new byte[(w*h+7)/8];var light=new byte[bits.Length];
  int diff=0;
  for(int j=0;j<w*h;j++){
   int i=j*4;
   bool red=buf[i+2]>=135 && buf[i+2]>buf[i+1]*2+50 && buf[i+2]>buf[i]*2+50;
   bool ink=red||buf[i+1]*2+buf[i+2]>510;
   int flag=1<<(j&7);
   if(red||buf[i+1]*2+buf[i+2]>435)light[j>>3]|=(byte)flag;
   if(ink)bits[j>>3]|=(byte)flag;
   if(prev!=null && ink!=((prev[j>>3]&flag)!=0))diff++;
  }
  Sampled++;
  if(prev!=null && diff<10)return;
  bool major=prev==null || simulation || diff>=Math.Max(24,Math.Min(105,w*h/1450));
  if(major)
  prev=bits;
  if(Live && !major && Count>4){Thinned++;return;}
  var item=new CachedMask{W=w,H=h,Bits=bits,Light=light,Time=t};
  if(Live){
   item.Rows=new int[h];
   for(int y=0,j=0;y<h;y++)for(int x=0;x<w;x++,j++)item.Rows[y]+=(bits[j>>3]>>(j&7))&1;
  }
  if(Recorder!=null)Recorder.Offer(item,major);
  Insert(item,major);
 }
 public void Insert(CachedMask item,bool major){
  var bits=item.Bits;double t=item.Time;
  lock(ring){
   Changed++;ring.Enqueue(item);if(major)pending.Enqueue(item);memory+=bits.Length*2;Peak=Math.Max(Peak,pending.Count);
   while(ring.Count>1 && (t-ring.Peek().Time>Seconds || memory>64000000 || ring.Count>Seconds*60+5)){
    var old=ring.Dequeue();memory-=old.Bits.Length*2;
    if(pending.Count>0 && pending.Peek()==old){pending.Dequeue();Dropped++;}
   }
  }
 }
 public static bool Raid=false;
 public bool Live;
 public int Merged,Scrolls,Thinned;
 public volatile int Effective;
 public double Worst;
 public readonly List<double[]> Delays=new List<double[]>();
 double begin=-1,peak,checkAt; int lossAt;
 CachedMask lastRead;
 public double Age(double t){lock(ring)return pending.Count==0?0:Math.Max(0,t-pending.Peek().Time);}
 public int Pace(double t,int target){
  if(Effective==0)Effective=target;
  double age=Age(t); Worst=Math.Max(Worst,age);
  if(age>=.5){
   if(begin<0){begin=t;lossAt=Dropped;}
   peak=Math.Max(peak,age);
  }else if(age<.2)CloseDelay(t);
  if(t>=checkAt){
   int depth=Count;
   checkAt=t+.10;
   if(age>=.55 || depth>=6)Effective=3;
   else if(age>=.25 || depth>=4)Effective=Math.Min(Effective,5);
   else if(depth>=3 || age>=.16)Effective=Math.Min(Effective,Raid?7:9);
   else if(depth<=1 && age<.08)Effective=Math.Min(target,Effective+2);
  }
  return Effective;
 }
 public void CloseDelay(double t){
  if(begin<0)return;
  Delays.Add(new double[]{Math.Round(begin,3),Math.Round(t-begin,3),Math.Round(peak,3),Dropped-lossAt});
  begin=-1;peak=0;
 }
 // Compare text projections first, then verify matching foreground pixels.
 static int Scroll(CachedMask a,CachedMask b){
  if(a==null||a.W!=b.W||a.H!=b.H||a.H<100)return -1;
  int w=a.W,h=a.H,limit=h/3;
  int best=-1;double score=.12;
  for(int dy=0;dy<=limit;dy++){
   int err=0,ink=0;
   for(int y=3;y<h-dy-3;y+=2){
    int m=a.Rows[y+dy],n=b.Rows[y];ink+=m+n;err+=Math.Abs(m-n);
   }
   if(ink>300 && err<score*ink){score=(double)err/ink;best=dy;}
  }
  if(best<0)return -1;
  int delta=best*w,diff=0,total=0;
  for(int i=w*3;i<(h-best-3)*w;i+=3){
   int j=i+delta,x=(a.Bits[j>>3]>>(j&7))&1,z=(b.Bits[i>>3]>>(i&7))&1;
   total+=x+z;diff+=x^z;
  }
  return total>250 && diff<total*(best==0?.016:.075)?best:-1;
 }
 public CachedMask Take(){
  lock(ring){
   if(pending.Count==0)return null;
   CachedMask item=pending.Dequeue();
   if(Live && lastRead!=null && (Raid||pending.Count>=5)){
    while(pending.Count>0){
     CachedMask next=pending.Peek();
     if(next.Time-item.Time>.28 || next.Time-lastRead.Time>.45)break;
     int shift=Scroll(lastRead,next);
     if(shift<0 || Scroll(item,next)<0)break;
     item=pending.Dequeue();Merged++;
    }
    int scroll=Scroll(lastRead,item);
    if(scroll>0){
     Scrolls++;
     if(Raid && item.H>=300)item.Trim=Math.Max(0,item.H-scroll-210);
    }
   }
   lastRead=item;
   return item;
  }
 }
 public CachedMask[] Between(double left,double right){
  lock(ring){
   var a=new List<CachedMask>();
   foreach(var p in ring)if(p.Time>left && p.Time<right)a.Add(p);
   return a.ToArray();
  }
 }
}
public class MovieReader:IDisposable{
 Process p; System.IO.BinaryReader input;
 public MovieReader(string exe,string video){
  p=new Process();
  p.StartInfo=new ProcessStartInfo(exe,"-nostdin -loglevel error -protocol_whitelist file -i \""+video+"\" -an -vf fps=30 -c:v bmp -pix_fmt bgr24 -f image2pipe pipe:1");
  p.StartInfo.UseShellExecute=false;p.StartInfo.CreateNoWindow=true;p.StartInfo.RedirectStandardOutput=true;
  p.Start();input=new System.IO.BinaryReader(p.StandardOutput.BaseStream);
 }
 public Bitmap Read(){
  var head=input.ReadBytes(6);
  if(head.Length==0){p.WaitForExit();if(p.ExitCode!=0)throw new Exception("Video decode failed");return null;}
  int n=BitConverter.ToInt32(head,2);if(n<54||n>32000000)throw new Exception("Please crop video to combat log.");
  using(var m=new System.IO.MemoryStream()){
   m.Write(head,0,6);var rest=input.ReadBytes(n-6);m.Write(rest,0,rest.Length);m.Position=0;
   using(var b=new Bitmap(m))return new Bitmap(b);
  }
 }
 public void Dispose(){input.Dispose();if(!p.HasExited)p.Kill();p.Dispose();}
}
public sealed class LogCapture : IDisposable {
 public MaskCache Cache=new MaskCache();
 volatile bool stop;
 Thread worker;

 public volatile string Error;
 public static void Clean(Bitmap b,int threshold){
 var data=b.LockBits(new Rectangle(Point.Empty,b.Size),ImageLockMode.ReadWrite,PixelFormat.Format32bppArgb);
 try{
 byte[] v=new byte[data.Stride*b.Height];
 Marshal.Copy(data.Scan0,v,0,v.Length);
 for(int i=0;i<v.Length;i+=4){
 int l=(v[i+1]*2+v[i+2])/3;
 byte x=(byte)(l>threshold?0:255);
 v[i]=v[i+1]=v[i+2]=x;v[i+3]=255;
 }
 Marshal.Copy(v,0,data.Scan0,v.Length);
 }finally{b.UnlockBits(data);}
}
 public int Dropped {get{return Cache.Dropped;}}
 public int Count{get{return Cache.Count;}}
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode)]
 static extern IntPtr CreateWaitableTimerExW(IntPtr attr,string name,uint flags,uint access);
 [DllImport("kernel32.dll")] static extern bool SetWaitableTimer(IntPtr timer,ref long time,int period,IntPtr cb,IntPtr arg,bool resume);
 [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h,uint ms);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 public int Late; public Stopwatch Runtime=new Stopwatch();
 public long DrawTicks,MaskTicks;
 public volatile bool Precise;
 public LogCapture(Rectangle r, Stopwatch clock,bool simulation):this(r,clock,simulation,simulation?12.5:MaskCache.Rate){}
 public LogCapture(Rectangle r, Stopwatch clock,bool simulation,double rate):this(r,clock,simulation,rate,null){}
 public LogCapture(Rectangle r, Stopwatch clock,bool simulation,double rate,DiagnosticWriter recorder){
  endClock=clock;Cache.Recorder=recorder;
  Cache.Live=true;worker=new Thread(delegate(){
   IntPtr timer=IntPtr.Zero;
   try{
    try{timer=CreateWaitableTimerExW(IntPtr.Zero,null,2,0x100002);}catch(EntryPointNotFoundException){}
    Precise=timer!=IntPtr.Zero;
    int index=0;
    using(Bitmap b=new Bitmap(r.Width,r.Height,PixelFormat.Format32bppRgb))
    using(Graphics g=Graphics.FromImage(b)){
     double step=1.0/rate,due=clock.Elapsed.TotalSeconds;
     Runtime.Start();while(!stop){
      double t=clock.Elapsed.TotalSeconds;
      long a=Stopwatch.GetTimestamp();
      if(simulation){
       g.Clear(Color.Black);
       using(Font font=new Font("Arial",16)){
        for(int k=0;k<3;k++)g.DrawString("You hit Ogre for "+(100+index+k)+" points of fire damage.",font,Brushes.White,4,4+k*30);
       }
       index++;
      } else g.CopyFromScreen(r.Location,Point.Empty,r.Size);
      long m=Stopwatch.GetTimestamp();
      Cache.Push(b,t,simulation);
      DrawTicks+=m-a;MaskTicks+=Stopwatch.GetTimestamp()-m;
      if(!simulation)step=1.0/Cache.Pace(t,(int)rate);due+=step;
      double now=clock.Elapsed.TotalSeconds;
      if(now>=due){Late++;due=now;Thread.Yield();continue;}
      double delay=due-now;
      long ticks=-(long)Math.Max(1,delay*10000000);
      if(Precise && SetWaitableTimer(timer,ref ticks,0,IntPtr.Zero,IntPtr.Zero,false)){
       if(WaitForSingleObject(timer,500)!=0)Precise=false;
      }else{Precise=false;Thread.Sleep(Math.Max(1,(int)(delay*1000)));}
     }
    }
   }catch(Exception ex){Error=ex.Message;}
   finally{Runtime.Stop();Cache.CloseDelay(clock.Elapsed.TotalSeconds);if(timer!=IntPtr.Zero)CloseHandle(timer);}
  });
  worker.IsBackground=true;worker.Start();
 }
 public LogFrame Next(){var m=Cache.Take();return m==null?null:new LogFrame{Time=m.Time,Image=m.Restore()};}
 public void Stop(){stop=true;worker.Join();if(Cache.Recorder!=null)Cache.Recorder.Finish(endClock.Elapsed.TotalSeconds);}
 readonly Stopwatch endClock;
 public void Dispose(){Stop();while(Count>0)Cache.Take();}
}
'@
$script:capture=$null
$script:dropped=0
function Read-Bitmap($b){
 if(!$readingTitle){[LogCapture]::Clean($b,170)}
 $factor=if($readingTitle -or $Test){2.0}else{1.5}
 $scale=[math]::Min($factor,4000.0/[math]::Max($b.Width,$b.Height))
 $big=[Drawing.Bitmap]::new($b,[int]($b.Width*$scale),[int]($b.Height*$scale))
 try{Read-Image $big}finally{$big.Dispose()}
}
function Consume-Frame($packet){
 try{$script:lastLines=@(Read-Bitmap $packet.Image)}finally{$packet.Image.Dispose()}
 Add-Frame $lastLines $packet.Time
}
$ocrSource=@'
function Wait-Ocr($op,$type){
 $task=$bridge.MakeGenericMethod($type).Invoke($null,@($op))
 if(!$task.Wait(5000)){throw 'OCR timed out'}
 $task.Result
}
function Read-Image($bmp){
 $mem=[IO.MemoryStream]::new()
 $soft=$null
 try{
  $bmp.Save($mem,[Drawing.Imaging.ImageFormat]::Bmp)
  $mem.Position=0
  $stream=[System.IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($mem)
  $decoder=Wait-Ocr ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
  $soft=Wait-Ocr ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  $result=Wait-Ocr ($engine.RecognizeAsync($soft)) ([Windows.Media.Ocr.OcrResult])
  $rows=[Collections.Generic.List[object]]::new()
  $lastY=-100;$reorder=$false
  foreach($line in $result.Lines){
   foreach($word in $line.Words){$r=$word.BoundingRect;break}
   $cy=$r.Y+$r.Height/2
   if($cy -lt $lastY-6){$reorder=$true}
   $lastY=$cy
   $rows.Add([pscustomobject]@{X=$r.X;Y=$cy;H=$r.Height;Text=$line.Text})
  }
  if(!$reorder){foreach($row in $rows){$row.Text}}
  else{
   $parts=@()
   foreach($row in ($rows|Sort-Object Y)){
    if($parts.Count -and ($row.Y-$parts[0].Y) -gt [math]::Max(6.0,$row.H*0.65)){
     (($parts|Sort-Object X).Text -join ' ')
     $parts=@()
    }
    $parts+=$row
   }
   if($parts.Count){(($parts|Sort-Object X).Text -join ' ')}
  }
 }finally{if($soft){$soft.Dispose()};$mem.Dispose()}
}
function Read-Mask($mask,[double]$factor,[int]$trim=0){
 $b=$mask.Restore(($factor -lt 0));$factor=[math]::Abs($factor)
 try{
  if($trim -gt 0){
   $slice=$b.Clone([Drawing.Rectangle]::new(0,$trim,$b.Width,($b.Height-$trim)),$b.PixelFormat)
   $b.Dispose();$b=$slice
  }
  [LogCapture]::Clean($b,170)
  $scale=[math]::Min($factor,4000.0/[math]::Max($b.Width,$b.Height))

  $big=[Drawing.Bitmap]::new($b,[int]($b.Width*$scale),[int]($b.Height*$scale))
  try{Read-Image $big}finally{$big.Dispose()}
 }finally{$b.Dispose()}
}
function Anchors($lines){
 foreach($x in [regex]::Matches(($lines -join ' '),'(?i)\bfor\s+([\d,]+)\s+(?:point|damage|of)')){$x.Groups[1].Value}
}
function Read-Score($text){
 $x=($text -join ' ') -replace '(?i)\b[30)]f\s+','of ' -replace '(?i)\b[3)n][0o]ints?\s+','points '
 5*[regex]::Matches($x,'(?i)\byou (?:hit|sneak attack) [^:]{1,62}? for [\d,]+ points? (?:of )?(?:[a-z]+ )?damage\b').Count+4*[regex]::Matches($x,'(?i)\b(?:critical hit|spell crit|you heal [\d,]+ points?)\b').Count+ [regex]::Matches($x,'(?i)\bcombat\b').Count
}
function Analyze-Mask($item,$cache,$context){
 $extra=0
 if($item.Trim -gt 0 -and $context.last){
  $lines=@(Read-Mask $item 1.5 $item.Trim)
  $seen=@(Anchors $lines)
  if($context.last -notin $seen -or $seen.Count -lt 2){$extra++;$lines=@(Read-Mask $item 1.5)}
 }else{$lines=@(Read-Mask $item 1.5)}
 if($context.movie -and (($lines -join " ") -match "(?i)\b(?:3f|0f|oamage|merce|nints|po[li]nts|[0-9]oints|neapons|vveapons)\b|[^\(]Combat\)|\bpoints\s+[^a-z ]" -or ($lines -join " ") -match "(?i)roll to confirm") -and ($lines -join ' ') -match '(?i)\b(?:hit|heal|crit|damage|points|attack)\b'){
  $other=@(Read-Mask $item -2.0);$extra++
  if((Read-Score $other) -gt (Read-Score $lines)+2){$lines=$other}
 }
 $lines=$lines -replace '(?i)(\bfor\s+\d{1,6})B(?=\s+points?\b)','${1}8'
 $ambiguous='(?i)\bfor\s+[Il][SB]\s+points?\b'
 if(($lines -join ' ') -match $ambiguous){
  $extra++
  $alt=@(Read-Mask $item 2.2) -replace '(?i)(\bfor\s+\d{1,6})B(?=\s+points?\b)','${1}8'
  $all=[regex]::Matches(($alt -join ' '),'(?i)\bfor\s+(\d+)\s+points?\b')
  $numbers=@([regex]::Matches(($lines -join " "),"(?i)\bfor\s+(\d+|[Il][SB])\s+points?\b")|ForEach-Object {$_.Groups[1].Value})
  $aligned=$numbers.Count -eq $all.Count
  for($v=0;$v -lt $numbers.Count -and $aligned;$v++){if($numbers[$v] -match "^\d+$" -and $numbers[$v] -ne $all[$v].Groups[1].Value){$aligned=$false}}
  $pos=0
  for($k=0;$k -lt $lines.Count;$k++){
   if($lines[$k] -match $ambiguous){
    $pos=[regex]::Matches(($lines[0..$k] -join ' '),'(?i)\bfor\s+\d+\s+points?\b').Count
    if($aligned -and $pos -lt $all.Count -and $all[$pos].Groups[1].Value -match '^1\d$' -and $all.Count -eq (1+[regex]::Matches(($lines -join ' '),'(?i)\bfor\s+\d+\s+points?\b').Count)){
     $lines[$k]=$lines[$k] -replace $ambiguous,('for '+$all[$pos].Groups[1].Value+' points')
    }
   }
  }
 }
 $a=@(Anchors $lines)
 $last=$context.last
 $retry=$extra;$isBridge=$false
 if($last -and $a.Count -and $last -notin $a){
  $tail=@($context.tail|Select-Object -Last 3)
  $between=@($cache.Between($context.at,$item.Time))
  if($between.Count -gt 2){$between=@($between[[int][math]::Floor($between.Count/2)],$between[-1])}
  foreach($mid in $between){
   if($retry -ge 2){break}
   $retry++
   $more=@(Read-Mask $mid 1.5)
   $b=@(Anchors $more)
   if($b.Count -ge 2 -and ($last -in $b -or @($tail|Where-Object {$_ -in $b}).Count -ge 2) -and $b[-1] -in $a -and $b[-1] -notin $tail){
    [pscustomobject]@{Time=$mid.Time;Lines=[string[]]$more;Retries=0;Bridge=$false}
    $isBridge=$true;break
   }
  }
  if(!$isBridge){
   $retry++
   $alt=@(Read-Mask $item 2.00)
   $b=@(Anchors $alt)
   if($last -in $b -and $b.Count -gt $a.Count -and $b[-1] -eq $a[-1]){
    $lines=$alt;$a=$b;$isBridge=$true
   }
  }
 }
 if($a.Count){$context.tail=$a;$context.last=$a[-1];$context.at=$item.Time}
 [pscustomobject]@{Time=$item.Time;Lines=[string[]]$lines;Retries=$retry;Bridge=$isBridge}
}
'@
. ([scriptblock]::Create($ocrSource))
function Flush-Window([double]$now){
 while($pendingFrames.Count -and $pendingFrames.Peek().Time -le $now){
  $packet=$pendingFrames.Dequeue()
  $raw=$packet.Source
  $raw.Lines=$packet.Window.Review($nearby.ToArray())
  $script:numberChecks+=$packet.Window.Repairs
  Accept-Result $raw
  if($replay -and $null -eq $script:previous){$script:previous=@()}
  while($nearby.Count -and $nearby.Peek().Time -lt $packet.Time-0.66){[void]$nearby.Dequeue()}
 }
}
function Review-Frame($result){
 $win=[OcrWindow]::new([string[]]$result.Lines,[double]$result.Time)
 $nearby.Enqueue($win)
 $pendingFrames.Enqueue([pscustomobject]@{Time=$result.Time;Window=$win;Source=$result})
 if($replay){Flush-Window ($result.Time-0.66)}else{Flush-Window $result.Time}
}
function Accept-Result($result){
 $script:lastLines=$result.Lines
 $script:retryCount+=$result.Retries
 $before=$script:overlapGaps
 Add-Frame $lastLines $result.Time
 if($result.Bridge -and $before -eq $script:overlapGaps){$script:bridged++}
}
function Begin-Ocr {
 $script:pipe=[powershell]::Create()
 $script:ready=[Collections.Concurrent.ConcurrentQueue[object]]::new()
 $script:control=[hashtable]::Synchronized(@{done=$false;error=''})
 $src='param($cache,$ready,$control,$bridge);$ErrorActionPreference="Stop";try{'+[Environment]::NewLine
 $src+='$lang=[Windows.Globalization.Language,Windows.Foundation,ContentType=WindowsRuntime]::new("en-US");$engine=[Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]::TryCreateFromLanguage($lang);[Windows.Graphics.Imaging.BitmapDecoder,Windows.Foundation,ContentType=WindowsRuntime]|Out-Null;'
 $src+=$ocrSource+[Environment]::NewLine
 $src+='$ctx=@{};while(!$control.done -or $cache.Count){$p=$cache.Take();if(!$p){[threading.thread]::Sleep(8);continue};foreach($r in (Analyze-Mask $p $cache $ctx)){$ready.Enqueue($r)}}}catch{$control.error=$_.Exception.Message+" "+$_.ScriptStackTrace}'
 [void]$pipe.AddScript($src).AddArgument($capture.Cache).AddArgument($ready).AddArgument($control).AddArgument($bridge)
 $script:async=$pipe.BeginInvoke()
}
function Drain-Ocr {
 $res=$null
 while($ready.TryDequeue([ref]$res)){Review-Frame $res}
 if($control.error){throw $control.error}
}
function Finish-Ocr {
 $control.done=$true
 try{[void]$pipe.EndInvoke($async);Drain-Ocr}finally{$pipe.Dispose();$script:pipe=$null}
}
function Poll-Log {
 if($form.Visible -and $form.Bounds.IntersectsWith($region) -and $form.WindowState -ne 'Minimized'){throw 'Move the meter outside the selected log.'}
 if($capture.Error){throw $capture.Error}
 if($capture.Cache.Recorder){
  $rec=$capture.Cache.Recorder
  $diagLabel.Text=if($rec.Error){"REC stopped: $($rec.Error)"}else{"REC  $([math]::Round($rec.Bytes/1MB,1)) MiB   /   $($rec.Written) masks   /   $($rec.Skipped) skipped"}
 }
 if($ready.Count -or $control.error -or $async.IsCompleted){
  Drain-Ocr
  if($async.IsCompleted){throw "OCR worker stopped"}
  $view.Lines=[string[]]$lastLines
  $view.SelectionStart=$view.TextLength;$view.ScrollToCaret()
  $visible.Text="{0} hits  /  {1:N0} dmg  /  {2:N0} HP  /  $visibleCrit confirms" -f $visibleCount,$visibleSum,$visibleHeal
 }
 $now=$clock.Elapsed.TotalSeconds
 $lag=$capture.Cache.Age($now)
 $loss=$dropped+$capture.Dropped
 if($loss -gt $lastDrop){$script:lastDrop=$loss;$script:redUntil=$now+3}
 $script:health=if($lag -ge 2 -or $now -lt $redUntil){'RED'}elseif($lag -ge .5){'AMBER'}else{'GREEN'}
 $state.ForeColor=if($health -eq 'RED'){'Salmon'}elseif($health -eq 'AMBER'){'Gold'}else{'Aquamarine'}
 $fps=[math]::Round(($samples+$capture.Cache.Sampled)/[math]::Max(0.1,($runtimeSec+$capture.Runtime.Elapsed.TotalSeconds)),1)
 $state.Text="$health  $($capture.Cache.Effective) FPS target / $([math]::Round($lag,1))s / $loss drops`r`n$($capture.Count+$ready.Count) queued / $gaps gaps / $fps avg FPS"
 if($warnUntil -ge $now){$state.Text="Possible clipped text. Pause and widen Select log."+[Environment]::NewLine+"$health / $fps FPS / $gaps gaps"}
 Show-Stats
}
function Read-Region {
 $b=[Drawing.Bitmap]::new($region.Width,$region.Height)
 $g=[Drawing.Graphics]::FromImage($b)
 try{
  $g.CopyFromScreen($region.Location,[Drawing.Point]::Empty,$region.Size)
  Read-Bitmap $b
 }finally{$g.Dispose();$b.Dispose()}
}
function Save-Run($path){
 (@($events.ToArray())+@($incidents.ToArray())+@(Turn-Export)) | Sort-Object Seconds,EventIndex | Select-Object Seconds,@{Name='Damage';Expression={if($_.Group -eq 'Healing'){0}else{$_.Damage}}},@{Name='Healing';Expression={if($_.Group -eq 'Healing'){$_.Damage}else{0}}},@{Name='RecoveryType';Expression={if($_.Group -eq 'Healing'){$_.Type}}},Type,Group,Recipient,RecipientKind,OutgoingHP,Ability,Confidence,SneakAttack,Critical,Spell,SpellNotice,Evidence,Source,Actor,MantleCandidate,WeaponRoll,RollMatched,MatchedDamage,AttackId,PhysicalCandidates,AuraWindow,TurnId,EffectivenessRoll,MaxHD,TurningRoll,Capacity,DestroyHits,Destroyed,TurnTargets,Cowered,CowerTargets,Affected,Outcome,Message | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
}
[Windows.Forms.Application]::EnableVisualStyles()
$form=[Windows.Forms.Form]::new()
$form.Add_FormClosed({if($capture){$capture.Dispose()}})
$form.Text='DDO Combat Meter 4.30.4'
$form.ClientSize=[Drawing.Size]::new(816,738)
$form.FormBorderStyle='FixedSingle';$form.MaximizeBox=$false
$form.TopMost=$true;$form.BackColor='#101923';$form.ForeColor='White'
$form.StartPosition='Manual';$form.Location=[Drawing.Point]::new(30,60)
function Ui($type,$title,$x,$y,$w,$height,$size,$color='White'){
 $c=New-Object "Windows.Forms.$type"
 $c.Text=$title;$c.SetBounds($x,$y,$w,$height)
 $c.Font=[Drawing.Font]::new('Segoe UI',$size)
 $c.ForeColor=$color
 if($type -eq 'Button'){$c.FlatStyle='Flat';$c.FlatAppearance.BorderSize=0;$c.BackColor='#24384B';$c.Cursor='Hand'}
 $form.Controls.Add($c);$c
}
$mint='#60E6C0';$dim='#ACC2D3'
$heading=Ui Button 'Overlay' 16 9 124 29 9
$main=Ui Label '0' 12 32 350 58 32
$hint=Ui Label 'Current  /  last 3 seconds' 16 88 382 36 9 $dim
$rates=@()
foreach($i in 0..2){
 $x=16+117*$i
 $null=Ui Label (@('10 SEC','30 SEC','60 SEC')[$i]) $x 125 110 20 9 $dim
 $rates+=Ui Label '0' $x 146 116 36 15
}
$stats=Ui Label '' 16 183 377 113 10
$state=Ui Label 'Select the visible Combat text, then start.' 16 297 370 44 10 $mint
$choose=Ui Button 'Select log' 16 346 100 36 10
$run=Ui Button 'Start' 122 346 75 36 10 '#101923'
$run.BackColor=$mint
$reset=Ui Button 'Reset' 203 346 71 36 10
$save=Ui Button 'CSV' 280 346 82 36 10
$recoveryLabel=Ui Label '' 16 388 380 40 9 $mint
$hpCritBar=Ui Label '' 16 427 380 35 9 $mint
$spellBar=Ui Label 'OCR PREVIEW' 16 465 380 19 9 $dim
$view=Ui TextBox '' 16 485 366 40 9
$view.Multiline=$true;$view.Height=40;$view.ReadOnly=$true;$view.ScrollBars='Vertical';$view.BackColor='#1C2A38';$view.BorderStyle='None'
$visible=Ui Label 'Visible damage and heals will appear here.' 16 530 370 25 10 $mint
$check=Ui Button 'Check log' 16 558 112 34 10
$copy=Ui Button 'Copy preview' 136 558 120 34 10
$typesButton=Ui Button 'Types' 146 9 123 29 8
$typesButton.Add_Click({
 $info=@(foreach($cat in ($metrics.types.Keys|Sort-Object {$metrics.types[$_]} -Descending)){"{0}    {1:N0}   ({2:N2}%)" -f $cat,$metrics.types[$cat],$metrics.typePct[$cat]})
 if($divine.Uses -or $metrics.types.positive){$info=@(Divine-Report)+$info}
 $info+="Resisted rolls   $($metrics.resisted)"
 $info+="Recovered spell crits   $recoveredCrits / Suspected duplicate hits   $duplicateCandidates"
 $info+="Repaired overlaps   $repairs"
 $info+="Repeat rows skipped   $suppressed (including $duplicateRolls rolls)"
 [void][Windows.Forms.MessageBox]::Show($form,($info -join [Environment]::NewLine),'Damage types and OCR')
})
$demo=Ui Button 'Demo' 264 558 54 34 9
$movie=Ui Button 'Replay' 322 558 60 34 9
$timer=[Windows.Forms.Timer]::new();$timer.Interval=15
$compact=Ui Button 'Hide runs' 275 9 106 29 9
$compact.BringToFront()
$compact.Add_Click({
 if($form.ClientSize.Width -gt 400){$form.ClientSize=[Drawing.Size]::new(400,738);$compact.Text='Show runs'}
 else{$form.ClientSize=[Drawing.Size]::new(816,738);$compact.Text='Hide runs'}
})
function Confirm-Storage($dir){
 if(!$dir){throw 'Folder unavailable'}
 [void][IO.Directory]::CreateDirectory($dir)
 $probe=Join-Path $dir ([guid]::NewGuid().ToString()+'.tmp')
 $stream=[IO.File]::Open($probe,'CreateNew','Write','None')
 try{$stream.WriteByte(1)}finally{$stream.Dispose();[IO.File]::Delete($probe)}
 foreach($name in 'character.txt','companions.json','titles.json','capture-settings.txt','overlay.json'){
  $p=Join-Path $dir $name
  if([IO.Directory]::Exists($p)){throw 'Settings path is a directory'}
  if([IO.File]::Exists($p)){[IO.File]::Open($p,'Open','Write','ReadWrite').Dispose()}
 }
}
function Use-LocalStorage {
 Confirm-Storage $fallbackDir
 $script:root=$fallbackDir
 $script:profileFile=Join-Path (Settings-Dir) 'character.txt'
 $script:companionFile=Join-Path (Settings-Dir) 'companions.json'
 $script:knownFile=Join-Path (Settings-Dir) 'titles.json'
 $script:captureSettings=Join-Path (Settings-Dir) 'capture-settings.txt'
 $script:overlayPath=Join-Path (Settings-Dir) 'overlay.json'
 $script:storageLabel='%LOCALAPPDATA%\DDO Combat Meter'
 $form.Text='DDO Combat Meter 4.30.4  |  Saves in '+$storageLabel
}
$script:storageLabel='Documents / DDO Combat Meter'
$fallbackDir=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DDO Combat Meter'
function Remember-Folder($location,$pref){
 if(![IO.Directory]::Exists($location)){throw 'Select an existing folder.'}
 Confirm-Storage $location
 [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($pref))
 [IO.File]::WriteAllText($pref,$location)
}
function Read-Storage($pref){
 $choice=[IO.File]::ReadAllText($pref).Trim()
 if(![IO.Directory]::Exists($choice)){throw 'Saved folder is unavailable.'}
 Confirm-Storage $choice
 return $choice
}
$folderPref=Join-Path $fallbackDir 'data-folder.txt'
$script:customStorage=$false
$script:portable=$false
function Settings-Dir {
 if($portable){return (Join-Path $portableDir 'Settings')}
 return $root
}
function Open-Portable($dir){
 foreach($part in 'Settings','History','Exports','Diagnostics'){Confirm-Storage (Join-Path $dir $part)}
 return (Join-Path $dir 'History')
}
function Has-RunsOrSettings($dir){
 if(!$dir -or ![IO.Directory]::Exists($dir)){return $false}
 foreach($name in 'character.txt','titles.json','overlay.json','companions.json','capture-settings.txt'){
  if([IO.File]::Exists((Join-Path $dir $name))){return $true}
 }
 return [bool](Get-ChildItem -LiteralPath $dir -Filter 'run-*.json' -File -ErrorAction SilentlyContinue | Select-Object -First 1)
}
function Find-Storage {
 if([IO.File]::Exists($portableFlag)){return Open-Portable $portableDir}
 if([IO.File]::Exists($folderPref)){return Read-Storage $folderPref}
 if(Has-RunsOrSettings $documentsDir){
  try{Confirm-Storage $documentsDir;return $documentsDir}catch{Confirm-Storage $fallbackDir;return $fallbackDir}
 }
 if(Has-RunsOrSettings $fallbackDir){Confirm-Storage $fallbackDir;return $fallbackDir}
}
function Choose-Mode($mode,$location){
 if($mode -eq 1){
  $dest=Open-Portable $portableDir
  if(![IO.File]::Exists($portableFlag)){[IO.File]::WriteAllText($portableFlag,'DDO Combat Meter portable storage')}
  return $dest
 }
 if($mode -eq 0){$location=$documentsDir;Confirm-Storage $location}
 Remember-Folder $location $folderPref
 if([IO.File]::Exists($portableFlag)){[IO.File]::Delete($portableFlag)}
 return $location
}
function Pick-Storage($current,$owner){
 $win=[Windows.Forms.Form]::new()
 try{
  $win.Text='DDO Combat Meter  |  Save folder'
  $win.StartPosition='CenterScreen';$win.ClientSize=[Drawing.Size]::new(516,298)
  $win.FormBorderStyle='FixedDialog';$win.MaximizeBox=$false;$win.MinimizeBox=$false
  $win.Font=[Drawing.Font]::new('Segoe UI',10)
  $info=[Windows.Forms.Label]::new();$info.SetBounds(16,12,484,48)
  $info.Text=if($current){"Current history folder: $current"}else{'Choose where to keep your runs and settings. You can change this later using Save folder.'}
  $win.Controls.Add($info)
  $options=@()
  $labels=@('Documents (default)','Application folder (portable)','Custom folder...')
  $paths=@($documentsDir,$portableDir,'Select an existing folder on any drive.')
  foreach($k in 0..2){
   $r=[Windows.Forms.RadioButton]::new();$r.Text=$labels[$k];$r.SetBounds(16,(60+54*$k),480,24)
   $win.Controls.Add($r);$options+=$r
   $line=[Windows.Forms.Label]::new();$line.SetBounds(36,(84+54*$k),460,23);$line.AutoEllipsis=$true;$line.Text=$paths[$k];$win.Controls.Add($line)
  }
  $idx=if(!$current -or $current -eq $documentsDir){0}elseif($portable){1}else{2}
  $options[$idx].Checked=$true
  $note=[Windows.Forms.Label]::new();$note.SetBounds(16,222,486,24);$note.Text='Existing files stay in their original folder.';$win.Controls.Add($note)
  $ok=[Windows.Forms.Button]::new();$ok.Text='Continue';$ok.SetBounds(286,252,102,33);$ok.DialogResult='OK'
  $cancel=[Windows.Forms.Button]::new();$cancel.Text='Cancel';$cancel.SetBounds(396,252,102,33);$cancel.DialogResult='Cancel'
  $win.Controls.AddRange(@($ok,$cancel));$win.AcceptButton=$ok;$win.CancelButton=$cancel
  while($win.ShowDialog($owner) -eq 'OK'){
   try{
    if($options[0].Checked){return Choose-Mode 0 ''}
    if($options[1].Checked){return Choose-Mode 1 ''}
    $pick=[Windows.Forms.FolderBrowserDialog]::new()
    try{
     $pick.Description='Choose a dedicated meter folder.'
     if($current){$pick.SelectedPath=$current}
     if($pick.ShowDialog($owner) -eq 'OK'){return Choose-Mode 2 $pick.SelectedPath}
    }finally{$pick.Dispose()}
   }catch{[void][Windows.Forms.MessageBox]::Show("Cannot use that folder. Choose a different location. "+$_.Exception.GetBaseException().Message,'Save folder')}
  }
 }finally{$win.Dispose()}
}
if($Test){
 $script:root=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
 $fallbackDir=Join-Path $root 'fallback'
 Confirm-Storage $root
}else{
 $portableDir=Join-Path ([IO.Path]::GetDirectoryName($env:DDOCM_METER)) 'Data'
 $portableFlag=Join-Path $portableDir 'ddocm-portable.txt'
 $docsBase=[Environment]::GetFolderPath('MyDocuments')
 $documentsDir=if($docsBase){Join-Path $docsBase 'DDO Combat Meter'}else{''}
 try{$script:root=Find-Storage}
 catch{
  if([Windows.Forms.MessageBox]::Show('Saved folder unavailable. Reconnect the drive and restart, or choose another location now. Choose another folder?','DDO Combat Meter','YesNo') -ne 'Yes'){return}
  $script:root=$null
 }
 if(!$root){$script:root=Pick-Storage '' $null}
 if(!$root){return}
 $script:portable=[IO.File]::Exists($portableFlag)
 $script:customStorage=$portable -or $root -ne $documentsDir
 $script:storageLabel=$root
 $form.Text='DDO Combat Meter 4.30.4  |  Saves in '+$root
}

$script:captureSettings=Join-Path (Settings-Dir) 'capture-settings.txt'
if(!$Test -and (Test-Path -LiteralPath $captureSettings)){
 $pref=[IO.File]::ReadAllText($captureSettings)
 if($pref -match '^(30|45|60),(5|10|15)(?:,(True|False))?$'){[MaskCache]::Rate=[int]$Matches[1];[MaskCache]::Seconds=[int]$Matches[2];[MaskCache]::Raid=$Matches[3] -eq "True"}
}
$script:knownFile=Join-Path (Settings-Dir) 'titles.json'
$script:known=@()
if(Test-Path -LiteralPath $knownFile){$script:known=@(Get-Content -LiteralPath $knownFile -Raw | ConvertFrom-Json)}
$script:manualTitle=$false;$script:fixedGame=$null;$script:hudStatus='';$script:watch=$null;$script:candidate='';$script:reads=0;$script:due=0
function Key-Title([string]$value){($value.ToLowerInvariant() -replace '[^a-z0-9]','')}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;
public static class QuestIndex{
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)]static extern int sqlite3_open_v2(byte[] file,out IntPtr db,int flags,IntPtr vfs);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)]static extern int sqlite3_prepare16_v2(IntPtr db,[MarshalAs(UnmanagedType.LPWStr)]string sql,int n,out IntPtr statement,IntPtr tail);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)]static extern int sqlite3_step(IntPtr s);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)]static extern IntPtr sqlite3_column_text16(IntPtr s,int i);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)]static extern int sqlite3_finalize(IntPtr s);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)]static extern int sqlite3_close(IntPtr db);
 public static string[] Load(string path){
  var names=new List<string>();IntPtr db=IntPtr.Zero,st=IntPtr.Zero;
  try{
   if(sqlite3_open_v2(System.Text.Encoding.UTF8.GetBytes(path+"\0"),out db,1,IntPtr.Zero)==0 &&
      sqlite3_prepare16_v2(db,"SELECT DISTINCT name FROM quests WHERE is_dungeon_quest=1 AND length(name) BETWEEN 4 AND 100 LIMIT 4000",-1,out st,IntPtr.Zero)==0)
    while(sqlite3_step(st)==100)names.Add(Marshal.PtrToStringUni(sqlite3_column_text16(st,0)));
  }finally{if(st!=IntPtr.Zero)sqlite3_finalize(st);if(db!=IntPtr.Zero)sqlite3_close(db);}
  return names.ToArray();
 }
 static int Distance(string a,string b){
  int[] d=new int[b.Length+1];for(int j=0;j<=b.Length;j++)d[j]=j;
  for(int i=1;i<=a.Length;i++){int prev=d[0];d[0]=i;
   for(int j=1;j<=b.Length;j++){int old=d[j];d[j]=Math.Min(Math.Min(old+1,d[j-1]+1),prev+(a[i-1]==b[j-1]?0:1));prev=old;}}
  return d[b.Length];
 }
 public static string Near(string id,string[] keys){
  int bound=Math.Min(3,id.Length/8),best=bound+1;string result=null;
  if(bound==0)return null;
  foreach(string key in keys){if(Math.Abs(key.Length-id.Length)>bound)continue;
   int n=Distance(id,key);if(n<best){best=n;result=key;}else if(n==best)result=null;}
  return result;
 }
}
'@
$catalog=@{}
$destinations=@{
 'onthetrailofthemanuscript'='Paper Trail'
 'onthetrailofthemysteriouslight'='A Light in the Attic'
 'perpetualbondstudentloanoffice'='The Devils to Pay'
 'hallofthearcanearts'='Party 101'
}
foreach($key in $destinations.Keys){$catalog[$key]=$destinations[$key]}
foreach($label in $destinations.Values){$catalog[(Key-Title $label)]=$label}
$localData=Join-Path $env:USERPROFILE 'AppData\Local\DungeonHelperData'
try{
 $cache=Get-ChildItem (Join-Path $localData 'dat-cache') -Filter 'export-*.db' -File -ErrorAction Stop|Sort-Object LastWriteTime -Descending|Select-Object -First 1
 if($cache){foreach($name in [QuestIndex]::Load($cache.FullName)){$catalog[(Key-Title $name)]=$name}}
}catch{}
function Match-Quest([string]$text){
 $key=Key-Title $text
 $saved=$known|Where-Object {$_.Key -eq $key -and $_.Name -ne $text}|Select-Object -First 1
 if($saved){return $saved.Name}
 $id=Key-Title ($text -replace '\bdie\b','the')
 if($id -match '^onthetrailofthe$'){return ''}
 if($id -match '^perpetualbond(?:s[ao0u]?[il1t]?dent|student(?:loan(?:office)?)?)?$'){return 'The Devils to Pay'}
 if($id -eq 'hallofthearcane'){return 'Party 101'}
 if($catalog[$id]){return $catalog[$id]}
 if($text -match '\.\.\.|\u2026'){return ''}
 $lookup=$catalog.Clone()
 foreach($k in $known){if($k.Key -and $k.Name){$lookup[$k.Key]=$k.Name}}
 $near=[QuestIndex]::Near($id,[string[]]$lookup.Keys)
 if($near){return $lookup[$near]}
 return $text
}
function Resolve-OldRun($record,$stamp){
 if(!$record.Quest){return}
 $fixed=Match-Quest $record.Quest
 if(!$fixed -and $stamp){
  try{
   $end=[datetime]::ParseExact($stamp,'yyyyMMdd-HHmmss-fffffff',[cultureinfo]::InvariantCulture)
   $start=$end.AddSeconds(-[double]$record.Seconds)
   $possibilities=@{'0x70039655'='Paper Trail';'0x7003C6BC'='A Light in the Attic'}
   $areas=Join-Path $localData 'plugins\Mapster\collector\areas'
   $found=@(foreach($dir in $possibilities.Keys){
    $file=Get-ChildItem (Join-Path $areas $dir) -File -Filter '*.json' -ErrorAction SilentlyContinue | Where-Object {$_.LastWriteTime -ge $start.AddMinutes(-3) -and $_.LastWriteTime -le $end}|Select-Object -First 1
    if($file){$possibilities[$dir]}
   })
   if($found.Count -eq 1){$fixed=$found[0]}
  }catch{}
 }
 if($fixed -and $fixed -ne $record.Quest -and ($destinations.Values -contains $fixed)){
  $record|Add-Member -NotePropertyName OriginalTitle -NotePropertyValue $record.Quest -Force
  $record.Quest=$fixed
 }
}
function Get-RunName($record,[string]$stamp){
 $name=([string]$record.Character -replace '[^\p{L}\p{M}\p{N} _-]','_').Trim()
 $quest=([string]$record.Quest -replace '[^\p{L}\p{M}\p{N} _-]','_').Trim()
 'run-'+$name.Substring(0,[math]::Min(36,$name.Length))+' - '+$quest.Substring(0,[math]::Min(50,$quest.Length))+' - '+$stamp+'.json'
}
function Get-RunStamp([string]$filename){
 if($filename -match '^run-(?:.+ - )?(\d{8}-\d{6}-\d{7})\.json$'){return $Matches[1]}
}
function Read-HistoryFiles($folder){
 foreach($f in (Get-ChildItem -LiteralPath $folder -File -Filter '*.json')){
  $stamp=Get-RunStamp $f.Name
  if(!$stamp -and $f.Name -ne 'titles.json'){continue}
  try{$data=Get-Content -LiteralPath $f.FullName -Raw|ConvertFrom-Json -ErrorAction Stop}catch{continue}
  if(!$stamp){
   if(!$data -or @($data|Where-Object {!$_.Key -or !$_.Name}).Count){continue}
   $label='Registered quest titles'
  }else{
   if(!$data.Character -or !$data.Quest -or $null -eq $data.QuestDPS){continue}
   Resolve-OldRun $data $stamp
   $label="{0}    |    {1}    |    {2}    |    {3:N0} DPS" -f $data.Character,$data.Quest,$data.Date,$data.QuestDPS
  }
  [pscustomobject]@{File=$f;Data=$data;Stamp=$stamp;Label=$label}
 }
}
$script:history=@()
foreach($file in (Get-ChildItem -LiteralPath $root -Filter 'run-*.json' | Sort-Object {Get-RunStamp $_.Name} -Descending)){
 try{$record=Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -ErrorAction Stop;Resolve-OldRun $record (Get-RunStamp $file.Name);$script:history+=$record}catch{continue}
}
$null=Ui Label 'QUEST TRACKING' 414 12 340 21 10 $mint
$null=Ui Label 'Character' 414 42 151 19 9 $dim
$null=Ui Label 'Quest or wilderness' 574 42 212 19 9 $dim
$who=Ui TextBox '' 414 63 150 29 11
$area=Ui TextBox 'Unassigned' 574 63 222 29 11
foreach($field in @($who,$area)){$field.BackColor='#24384B';$field.MaxLength=96;$field.BorderStyle='FixedSingle'}
$pickTitle=Ui Button 'Select title' 414 101 116 33 10
$learn=Ui Button 'Remember title' 538 101 139 33 10
$finish=Ui Button 'End run' 685 101 111 33 10
$auto=Ui CheckBox 'Auto switch' 414 140 126 27 10
$strict=Ui CheckBox 'Known titles only' 554 140 230 27 10
$strict.Checked=$true
$notice=Ui Label 'Keep the objectives heading visible.' 414 174 385 47 10 $dim
$null=Ui Label 'THIS RUN     /     DPS' 414 224 380 22 10 $mint
$summary=Ui Label '' 414 244 385 77 9
$comparison=Ui Label '' 414 320 380 49 10 $mint
$null=Ui Label 'HISTORY     /     NEWEST FIRST' 414 376 270 23 10 $dim
$filter=Ui CheckBox 'All runs' 697 372 100 25 9
$list=Ui ListBox '' 414 404 382 116 9
$list.HorizontalScrollbar=$true;$list.BackColor='#1C2A38';$list.BorderStyle='None';$list.IntegralHeight=$false
$detail=Ui Label '' 414 531 384 77 9 $dim

$null=Ui Label 'Pet name' 16 660 146 20 9 $dim
$null=Ui Label 'Summons (comma separated)' 171 660 225 20 9 $dim
$petName=Ui TextBox '' 16 682 145 30 10
$summonNames=Ui TextBox '' 171 682 215 30 10
foreach($box in @($petName,$summonNames)){$box.BackColor='#24384B';$box.BorderStyle='FixedSingle'}
$mantle=Ui CheckBox 'Shared Mantle  OFF' 186 613 200 36 10
$mantle.Appearance='Button';$mantle.FlatStyle='Flat';$mantle.TextAlign='MiddleCenter'
$mantle.BackColor='#24384B';$mantle.FlatAppearance.CheckedBackColor='#60E6C0'
$mantle.FlatAppearance.BorderSize=0
$breakdown=Ui Label '' 414 652 398 85 9 $mint
$script:companionFile=Join-Path (Settings-Dir) 'companions.json'
$script:profiles=@()
if(Test-Path -LiteralPath $companionFile){$script:profiles=@(Get-Content -LiteralPath $companionFile -Raw|ConvertFrom-Json)}
function Update-Names {
 $script:rules=@()
 foreach($kind in 'Pet','Summon'){
  $names=if($kind -eq 'Pet'){$petName.Text}else{$summonNames.Text -split ','}
  foreach($entry in $names){
   $name=([string]$entry).Trim()
   if(!$name -or $name -eq $who.Text.Trim() -or $name -in 'you','your'){continue}
   $rx='^\s*(?:[\[(]?Combat\)?\s*:\s*)?(?:your\s+(?:(?:pet|summon)\s+)?)?'+[regex]::Escape($name)+'\s+(?=(?:critically\s+|sneak\s+)?(?:hits?|attacks?|strikes?|deals?|crits?)\b)'
   $script:rules+=[pscustomobject]@{Name=$name;Kind=$kind;Pattern=$rx}
  }
 }
}
$petName.Add_TextChanged({Update-Names})
$summonNames.Add_TextChanged({Update-Names})
function Reset-Metrics {
 $script:metrics=@{posCrit=0;knownDamage=@{};spells=@{};resisted=0;types=@{};given=0L;recipients=@{};outKinds=@{Pet=0L;Summon=0L;Other=0L};low=0;sneakHits=0;sneakTotal=0L;sneakBest=0L;sneakCrits=0;hpCrit=@{Healing=0L;Repair=0L;Negative=0L};hpCount=@{Healing=0;Repair=0;Negative=0};hpBest=0L;weaponBest=0L;weaponCount=0;weaponTotal=0L;rolls=0;linked=0;otherTop=0L;otherInferred=$false;topSpellName="";spellCount=0;spellDamage=0L;spellTop=0L;restored=@{Healing=0L;Repair=0L;Negative=0L};mantle=0L;bySource=@{Player=0L;Pet=0L;Summon=0L};pos=0;last=-10.0;active=0.0;damage=0L;peak=0.0;best=0.0;left3=0;left30=0;sum3=0L;sum30=0L}
}
Reset-Metrics
function Measure-Run([double]$testTime=-1) {
 $m=$script:metrics
 while($m.pos -lt $events.Count){
  $e=$events[$m.pos];$m.pos++
  if($e.Group -eq 'Outgoing'){
   $m.given+=$e.OutgoingHP;$m.recipients[$e.Recipient]+=$e.OutgoingHP;$m.outKinds[$e.RecipientKind]+=$e.OutgoingHP
   continue
  }
  if($e.Group -ne 'Confirmation' -and $e.Confidence -in 'Low','Ambiguous'){$m.low++}
  if($e.Group -eq 'Healing'){
   $m.restored[$e.Type]+=$e.Damage
   if($e.Critical){$m.hpCount[$e.Type]++;$m.hpCrit[$e.Type]+=$e.Damage;$m.hpBest=[math]::Max([long]$m.hpBest,[long]$e.Damage)}
   continue
  }
  if($e.Group -eq 'Resisted'){$m.resisted++;continue}
  if($e.Group -eq 'Confirmation'){$m.rolls++;continue}
  if($e.WeaponRoll){$m.linked++}
  if(!$e.Spell -and $e.Critical -and $e.Group -eq 'Physical'){$m.weaponBest=[math]::Max([long]$m.weaponBest,[long]$e.Damage);$m.weaponCount++;$m.weaponTotal+=$e.Damage}
  if($e.MantleCandidate){$m.mantle+=$e.Damage}
  $m.bySource[$e.Source]+=$e.Damage
  $ability=if($e.Spell){$e.Spell}else{$e.Ability}
  if($ability){$m.knownDamage[$ability]+=$e.Damage}
  if($e.Spell){
   if(!$m.spells[$e.Spell]){$m.spells[$e.Spell]=[pscustomobject]@{Count=0;Damage=0L;Best=0L}}
   $sp=$m.spells[$e.Spell];$sp.Count++;$sp.Damage+=$e.Damage;$sp.Best=[math]::Max([long]$sp.Best,[long]$e.Damage)
   if($e.Damage -gt $m.spellTop){$m.topSpellName=$e.Spell};$m.spellCount++;$m.spellDamage+=$e.Damage;$m.spellTop=[math]::Max([long]$m.spellTop,[long]$e.Damage)}
  elseif($e.Critical -and $e.Damage -gt $m.otherTop){
   $m.otherTop=$e.Damage;$m.otherInferred=($e.Evidence -like 'Inferred*')
  }
  if($e.SneakAttack){
   $m.sneakHits++;$m.sneakTotal+=$e.Damage
   $m.sneakBest=[math]::Max([long]$m.sneakBest,[long]$e.Damage)
   if($e.Critical){$m.sneakCrits++}
  }
  $category=if($e.Type){$e.Type}else{"Unknown"};$m.types[$category]+=$e.Damage
  if($e.Group -eq 'Positive' -and $e.Critical){$m.posCrit++}
  $m.damage+=$e.Damage
  $m.active+=[math]::Min(5.0,[math]::Max(0.0,($e.Seconds-$m.last)))
  $m.last=$e.Seconds
  foreach($w in 3,30){
   $l="left$w";$k="sum$w";$m[$k]+=$e.Damage
   while($events[$m[$l]].Seconds -le ($e.Seconds-$w)){
    $old=$events[$m[$l]];if($old.Group -ne 'Healing'){$m[$k]-=$old.Damage};$m[$l]++
   }
  }
  $m.peak=[math]::Max($m.peak,($m.sum3/3.0));$m.best=[math]::Max($m.best,($m.sum30/30.0))
 }
 $t=if($replay){$movieTime}else{$clock.Elapsed.TotalSeconds}
 if($Test -and $testTime -ge 0){$t=$testTime}
 $active=if($m.damage){[math]::Max(1.0,($m.active-5+[math]::Min(5.0,[math]::Max(0.0,($t-$m.last)))))}else{1.0}
 $script:crit=[math]::Max([long]$m.spellTop,[long]$m.otherTop)
 $script:spellWins=($m.spellTop -gt 0 -and $m.spellTop -eq $script:crit)
 $script:inferred=$spellWins -or $m.otherInferred
 $script:overall=$m.damage/[math]::Max(1.0,$t)
 $script:fighting=$m.damage/$active
 $script:sustain=if($t -ge 30){'{0:N0}' -f $m.best}else{'--'}
 $duration=[math]::Max(1.0,$t)
 $m.sneakDPS=$m.sneakTotal/$duration
 $m.share=100.0*$m.sneakTotal/[math]::Max(1L,[long]$m.damage)
 $hint.Text="Last 3s    /    Sneak {0:N0} ({5:N1}%)   {1:N1} DPS`r`n{2} sneak hits   /   {3} linked crits   /   Best {4:N0}" -f $m.sneakTotal,$m.sneakDPS,$m.sneakHits,$m.sneakCrits,$m.sneakBest,$m.share
 $hp=$m.restored
 $m.hpTotal=$hp.Healing+$hp.Repair+$hp.Negative
 $recoveryLabel.Text="HP restored  {0:N0}   /   {1:N1} per sec`r`nHeals  {2:N0}    Repairs  {3:N0}    Negative  {4:N0}" -f $m.hpTotal,($m.hpTotal/$duration),$hp.Healing,$hp.Repair,$hp.Negative
 $hc=$m.hpCount;$hv=$m.hpCrit
 $hpCritBar.Text="Crit HP: Heal {0}/{1:N0}   Repair {2}/{3:N0}   Neg {4}/{5:N0}`r`nBest recovery crit  {6:N0}   (count / HP)" -f $hc.Healing,$hv.Healing,$hc.Repair,$hv.Repair,$hc.Negative,$hv.Negative,$m.hpBest
 $m.sourcePct=@{};$m.typePct=@{}
 foreach($cat in $m.types.Keys){$m.typePct[$cat]=[math]::Round(100.0*$m.types[$cat]/[math]::Max(1L,[long]$m.damage),2)}
 foreach($cat in $m.bySource.Keys){$m.sourcePct[$cat]=[math]::Round(100.0*$m.bySource[$cat]/[math]::Max(1L,[long]$m.damage),2)}
 $breakdown.Text=(@(foreach($key in 'Player','Pet','Summon'){"{0}   {1:N0} dmg ({3:N1}%)   /   {2:N1} DPS" -f $key,$m.bySource[$key],($m.bySource[$key]/$duration),$m.sourcePct[$key]}) -join [Environment]::NewLine)
 if($mantle.Checked -or $m.mantle){$breakdown.Text+="`r`nPossible mantle  {0:N0}    /    Pet incl. est.  {1:N1} DPS" -f $m.mantle,(($m.bySource.Pet+$m.mantle)/$duration)}
 $summary.Text="Quest  {0:N0}     /     Active  {1:N0}`r`nPeak 3s  {2:N0}     /     Best 30s  {3}" -f $overall,$fighting,$m.peak,$sustain
 $typesButton.Text=if($divine.Uses){"Turns $($divine.Uses) / C $($divine.Cowered) K $($divine.Destroyed)"}elseif($m.types.positive){"Divine / Types"}else{"Types / $($m.resisted) resisted"}
 $spellBar.Text="OCR   /   Spell crits {0}   /   {1:N0} dmg   /   Best {2:N0}" -f $m.spellCount,$m.spellDamage,$m.spellTop
 $summary.Text+="`r`nSpell crits  {0}   /   {1:N0} dmg   /   Best {2:N0}" -f $m.spellCount,$m.spellDamage,$m.spellTop
 $summary.Text+="`r`nWeapon crits {0} / {1:N0} dmg / Best {2:N0} / Review {3}" -f $m.weaponCount,$m.weaponTotal,$m.weaponBest,$m.low
 $comparison.Text=if($replay){'Replay only. CSV available. Reset for live capture.'}elseif($demoMode){'Demo excluded from history'}elseif($previousRun){
 "Previous  {0:N0} DPS    /    Change  {1:+#,0;-#,0;0}`r`nBest previous  {2:N0} DPS" -f $previousRun.QuestDPS,($overall-$previousRun.QuestDPS),$bestPrior
 }else{'No prior run for this character and area.'}
}
function Show-Detail {
 $i=$list.SelectedIndex
 if($i -lt 0){$detail.Text='History saves in '+$storageLabel;return}
 $r=$rows[$i]
 $detail.Text="{0}   /   {1:N0} dmg in {2:N1}s`r`nQuest {3:N0}   Active {4:N0}   Peak {5:N0}   Best 30s {6}`r`n{7} gaps   /   {8} dropped   /   {9}" -f $r.Character,$r.Damage,$r.Seconds,$r.QuestDPS,$r.ActiveDPS,$r.Peak,$r.Sustained,$r.Gaps,$r.Dropped,$r.Reason
 if($r.Divine.Uses){$detail.Text+="  Turns $($r.Divine.Uses) / C $([int]$r.Divine.Cowered) K $($r.Divine.Destroyed)"}
 if($r.OutgoingHP){$detail.Text+="  Given $($r.OutgoingHP)"}
 if($r.SneakAttackHits){$detail.Text+="   /   Sneak {0:N0}" -f $r.SneakAttackDamage}
 elseif($r.SpellCritCount){$detail.Text+="   /   {0} spell crits ({1:N0})" -f $r.SpellCritCount,$r.SpellCritDamage}
 if($r.Recovery){$detail.Text+="`r`nHeals {0:N0}   Repairs {1:N0}   Negative {2:N0}" -f $r.Recovery.Healing,$r.Recovery.Repair,$r.Recovery.Negative}
}
function Refresh-Runs {
 $matchRuns=@($history | Where-Object {$_.Character -eq $who.Text.Trim() -and $_.Quest -eq $area.Text.Trim()})
 $script:previousRun=$matchRuns[0]
 $script:bestPrior=($matchRuns|Measure-Object QuestDPS -Maximum).Maximum
 $script:rows=$matchRuns
 if($filter.Checked){$script:rows=$history}
 $list.Items.Clear()
 foreach($r in $rows){[void]$list.Items.Add(("{0}   |   {1}   |   {2:N0} DPS   |   {3}" -f $r.Character,$r.Quest,$r.QuestDPS,$r.Date))}
 if($rows.Count){$list.SelectedIndex=0}
 Show-Detail
 Measure-Run
}
function Archive-Run($reason){
 if((!$events.Count -and !$incidents.Count -and !$turns.Count) -or $demoMode -or $replay){return}
 Measure-Run
 $largest=$events | Where-Object {$_.Group -notin 'Healing','Confirmation','Outgoing','Resisted'} | Sort-Object Damage,Critical -Descending | Select-Object -First 1
 Update-Uptime $clock.Elapsed.TotalSeconds
 $r=[pscustomobject]@{DiagnosticFiles=@($script:diagRuns);RecoveredCrits=$recoveredCrits;DuplicateCandidates=$duplicateCandidates;ClipWarnings=$clipWarnings;Divine=$divine;TurnUndead=$turns.ToArray();PositiveDamage=[long]$metrics.types.positive;PositiveHealing=$metrics.restored.Healing;PositiveCrits=$metrics.posCrit;CombatUptimeSeconds=$upSeconds;ArcaneFailures=[int]$statusCounts['Arcane failure'];Incapacitations=[int]$statusCounts.Incapacitated;Deaths=[int]$statusCounts.Death;StatusEvents=$incidents.ToArray();AuraWindowHits=@($events|Where-Object {$_.AuraWindow -and $_.Group -ne 'Healing'}).Count;OutgoingHP=$metrics.given;HealingByRecipient=$metrics.recipients;OutgoingByKind=$metrics.outKinds;SneakPercent=$metrics.share;ReviewWeaponLinks=$metrics.low;AttributedDamage=$metrics.knownDamage;SpellCritBreakdown=$metrics.spells;RaidMode=[MaskCache]::Raid;LagPeriods=$lagLog;MaxLagSeconds=[math]::Round($maxDelay,3);MergedFrames=$merged;ScrollMatches=$scrollCount;MinorSkipped=$trimmed;CaptureSeconds=$runtimeSec;FramesSampled=$samples;AchievedFPS=[math]::Round($samples/[math]::Max(0.01,$runtimeSec),2);LateFrames=$late;CopyMs=[math]::Round(1000.0*$drawTicks/[Diagnostics.Stopwatch]::Frequency/[math]::Max(1,$samples),3);MaskMs=[math]::Round(1000.0*$maskTicks/[Diagnostics.Stopwatch]::Frequency/[math]::Max(1,$samples),3);WeaponSequences=@(Attack-Report);NumericChecks=$numberChecks;PeakQueue=$queuePeak;JoinedLines=$joined;DigitCorrections=$corrected;CaptureFPS=[MaskCache]::Rate;CacheSeconds=[MaskCache]::Seconds;DamageByType=$metrics.types;SourcePercent=$metrics.sourcePct;TypePercent=$metrics.typePct;ResistedRolls=$metrics.resisted;SequenceRepairs=$repairs;SuppressedRows=$suppressed;SuppressedRolls=$duplicateRolls;OverlapGaps=$script:overlapGaps;Bridged=$bridged;OcrRetries=$retryCount;HighestHitMessage=$largest.Message;HighestHitSpell=$largest.Spell;HighestHitEvidence=$largest.Evidence;HighestHitCritical=[bool]$largest.Critical;Character=$who.Text.Trim();Quest=$area.Text.Trim();Date=(Get-Date -Format 'yyyy-MM-dd HH:mm');Seconds=$clock.Elapsed.TotalSeconds;Damage=$metrics.damage;QuestDPS=$overall;ActiveDPS=$fighting;Peak=$metrics.peak;Sustained=$sustain;Gaps=$gaps;Dropped=$dropped;SpellCritCount=$metrics.spellCount;SpellCritDamage=$metrics.spellDamage;TopSpellCrit=$metrics.spellTop;RecoveryCriticalCounts=$metrics.hpCount;RecoveryCriticalAmounts=$metrics.hpCrit;TopRecoveryCrit=$metrics.hpBest;Recovery=$metrics.restored;HPRecovered=$metrics.hpTotal;MantleEstimate=$metrics.mantle;Sources=$metrics.bySource;PetName=$petName.Text;Summons=$summonNames.Text;HighestHit=$highest;Confirmations=$confirms;SneakAttackHits=$metrics.sneakHits;SneakAttackDamage=$metrics.sneakTotal;SneakAttackDPS=$metrics.sneakDPS;TopSneakAttack=$metrics.sneakBest;SneakAttackCrits=$metrics.sneakCrits;WeaponCritCount=$metrics.weaponCount;WeaponCritDamage=$metrics.weaponTotal;TopWeaponCrit=$metrics.weaponBest;UnmatchedRolls=($metrics.rolls-$metrics.linked);TopCrit=$script:crit;TopCritInferred=$script:inferred;TopSpellName=$metrics.topSpellName;Reason=$reason}
 $file=Join-Path $root (Get-RunName $r (Get-Date -Format yyyyMMdd-HHmmss-fffffff))
 $r|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $file -Encoding UTF8 -ErrorAction Stop
 $script:history=@($r)+$history
}
$list.Add_SelectedIndexChanged({Show-Detail})
$filter.Add_CheckedChanged({Refresh-Runs})
$area.Add_TextChanged({Refresh-Runs})
function Save-Companions {
 $script:profiles=@($profiles|Where-Object {$_.Character -ne $who.Text.Trim()})+@([pscustomobject]@{Character=$who.Text.Trim();Pet=$petName.Text;Mantle=$mantle.Checked;Summons=$summonNames.Text})
 ConvertTo-Json -InputObject $profiles | Set-Content -LiteralPath $companionFile -Encoding UTF8
}
$mantle.Add_CheckedChanged({
 try{
  $mantle.Text=if($mantle.Checked){'Shared Mantle  ON'}else{'Shared Mantle  OFF'}
  $mantle.ForeColor=if($mantle.Checked){'#101923'}else{'White'}
  foreach($evt in $events){$evt.MantleCandidate=($mantle.Checked -and $evt.PossibleMantle)}
  Reset-Metrics
  Measure-Run
  if($clock.IsRunning){Save-Companions}
 }catch{$state.Text=$_.Exception.Message}
})
$who.Add_TextChanged({
 $pref=$profiles | Where-Object {$_.Character -eq $who.Text.Trim()}|Select-Object -First 1
 $mantle.Checked=[bool]$pref.Mantle;$petName.Text=[string]$pref.Pet;$summonNames.Text=[string]$pref.Summons
 Update-Names
 $script:playerPattern=if($who.Text.Trim()){'(?i)(?:^|\(Combat\):\s*)'+[regex]::Escape($who.Text.Trim())+'\s+(?=hits?\b|attacks?\b|critically\b|deals?\b)'}else{''}
 Refresh-Runs
})
$script:profileFile=Join-Path (Settings-Dir) 'character.txt'
if($Test){$who.Text='Test Ranger'}elseif(Test-Path -LiteralPath $profileFile){$who.Text=([IO.File]::ReadAllText($profileFile)).Trim()}
function Show-Stats {
 Measure-Run
 $t=if($replay){$movieTime}else{$clock.Elapsed.TotalSeconds}
 if($t -ge $nextUptime){Update-Uptime $t;$script:nextUptime=$t+1}
 $main.Text='{0:N0}' -f (Get-Rate $t 3)
 foreach($i in 0..2){$rates[$i].Text='{0:N0}' -f (Get-Rate $t (@(10,30,60)[$i]))}
 if(!$script:tot -or $events.Count -lt $script:tallied){$script:tot=@{Physical=0L;Elemental=0L;Positive=0L;Other=0L;Healing=0L};$script:confirms=0;$script:highest=0L;$script:hitCount=0;$script:tallied=0}
 while($script:tallied -lt $events.Count){$e=$events[$script:tallied];$script:tallied++;if($e.Group -in 'Outgoing','Resisted'){continue};if($e.Group -eq "Confirmation"){$script:confirms++;continue};if($e.Group -ne "Healing"){if($e.Damage -gt $highest){$script:highest=$e.Damage};$script:hitCount++};$tot[$e.Group]+=$e.Damage}
 $count=$script:hitCount
 $sum=$tot.Physical+$tot.Elemental+$tot.Other+$tot.Positive
 $stats.Text=("Total  {0:N0}    /    {1:N1} s`r`nPhysical  {2:N0}    Elemental  {3:N0}`r`nOther {4:N0}   Pos $($tot.Positive)   Top crit  {5}`r`n{6} hits   /   {8:N0} HP restored   /   {7} gaps`r`nHigh {9:N0}   /   Rolls {10}   /   Unmatched {11}" -f $sum,$t,$tot.Physical,$tot.Elemental,$tot.Other,$(if($script:crit){if($spellWins){'~{0:N0} (spell)' -f $metrics.spellTop}elseif($inferred){'~{0:N0}' -f $crit}else{'{0:N0}' -f $crit}}else{'--'}),$count,$gaps,$tot.Healing,$highest,$confirms,($metrics.rolls-$metrics.linked))
 $stats.Text+="`r`nHP given {0:N0}  /  Pets+summons {1:N0}  /  Others {2:N0}" -f $metrics.given,($metrics.outKinds.Pet+$metrics.outKinds.Summon),$metrics.outKinds.Other
}
function Stop-Run {
 $timer.Stop();$clock.Stop();$state.ForeColor="Aquamarine"
 if($capture){
  $capture.Stop()
  if($capture.Cache.Recorder){
   $rlog=$capture.Cache.Recorder
   $script:lastDiag=if($rlog.Error){"Recording error: $($rlog.Error)"}else{"$($rlog.Written) masks, $($rlog.Skipped) skipped, $([math]::Round($rlog.Bytes/1MB,2)) MiB"}
   $diagLabel.Text="REC ended / $lastDiag"
  }
  $script:runtimeSec+=$capture.Runtime.Elapsed.TotalSeconds
  $script:merged+=$capture.Cache.Merged;$script:scrollCount+=$capture.Cache.Scrolls;$script:trimmed+=$capture.Cache.Thinned
  $script:maxDelay=[math]::Max($maxDelay,$capture.Cache.Worst)
  foreach($period in $capture.Cache.Delays){
   $script:lagLog+=[pscustomobject]@{StartSeconds=$period[0];Duration=$period[1];PeakAge=$period[2];Dropped=$period[3]}
  }
  $script:late+=$capture.Late;$script:drawTicks+=$capture.DrawTicks;$script:maskTicks+=$capture.MaskTicks;$script:samples+=$capture.Cache.Sampled;$script:queuePeak=[math]::Max([int]$queuePeak,$capture.Cache.Peak)
  $script:dropped+=$capture.Dropped
  try{if($pipe){Finish-Ocr}}catch{$script:gaps++;throw}
  finally{$capture.Dispose();$script:capture=$null}
  Show-Stats
 }
 $mantle.Enabled=$true;$petName.ReadOnly=$false;$summonNames.ReadOnly=$false;$who.ReadOnly=$false;$area.ReadOnly=$false;$pickTitle.Enabled=$true
 $script:attack=$null;$run.Text='Start';$choose.Enabled=$true;$script:previous=$null;$script:weaponRoll=$null;$script:rollFragment=$null;$script:waitingSpell=$null;$script:lastBanner=""
}
function Clear-Run {
 $script:duplicateCandidates=0;$script:recoveredCrits=0
 Stop-Run;$script:diagRuns=@();Reset-Turns;$script:incidents=[Collections.Generic.List[object]]::new();$script:statusCounts=@{};$script:statusFrame=0;$script:seenStatus=@{};$script:downAt=$null;$script:upSeconds=0;$script:nextUptime=0;$script:runtimeSec=0.0;$script:lagLog=@();$script:merged=0;$script:scrollCount=0;$script:trimmed=0;$script:maxDelay=0.0;$script:health='Ready';$script:lastDrop=0;$script:redUntil=0;$script:votes=@{};$script:corrected=0;$script:recentKeys=@();$script:repairs=0;$script:suppressed=0;$script:duplicateRolls=0;$script:partialHit="";$script:joined=0;$script:samples=0;$script:queuePeak=0;$script:late=0;$script:drawTicks=0L;$script:maskTicks=0L;$script:attack=$null;$script:primary=$null;$script:nearby=[Collections.Generic.Queue[OcrWindow]]::new();$script:pendingFrames=[Collections.Generic.Queue[object]]::new();$script:numberChecks=0;$script:retryCount=0;$script:bridged=0;$script:replay=$false;Reset-Metrics;$script:dropped=0;$events.Clear();$script:tot=$null;$clock.Reset();$script:overlapGaps=0;$script:gaps=0;$view.Clear();$visible.Text="No preview yet.";$script:demoMode=$false;Show-Stats
}
function Scan {
 if($form.Visible -and $form.Bounds.IntersectsWith($region) -and $form.WindowState -ne 'Minimized'){throw 'Move the meter outside the selected log.'}
 $lines=@(Read-Region)
 $view.Lines=[string[]]$lines
 $view.SelectionStart=$view.TextLength;$view.ScrollToCaret()
 if($null -eq $script:previous){Add-Frame $lines 0;if($null -eq $script:previous){$script:previous=@()}}
 else{Add-Frame $lines $clock.Elapsed.TotalSeconds}
 $visible.Text="{0} hits  /  {1:N0} dmg  /  {2:N0} HP  /  $visibleCrit confirms" -f $visibleCount,$visibleSum,$visibleHeal
 $state.Text=if($warnUntil -ge $clock.Elapsed.TotalSeconds){'Log may be clipped. Widen Select log to the last letter.'}elseif(!$lines.Count){'No text detected. Check the selected area.'}elseif(!$visibleCount -and $visibleHeal){'Recovery detected. Waiting for outgoing hits.'}elseif(!$visibleCount){'Text found, no outgoing hits in view.'}elseif(!$events.Count){'Existing hits ignored. Attack to start counting.'}else{'Live estimate   /   Keep Combat visible'}
 Show-Stats
}
function End-Session($reason){
 Stop-Run
 Archive-Run $reason
 Clear-Run
 Refresh-Runs
 $state.Text='Ready. Start begins a new run.'
}
function Layout-Box($gameRect,$x,$y,$width,$height){
 $sx=$gameRect.Width/1920.0;$sy=$gameRect.Height/1080.0
 [Drawing.Rectangle]::new(($gameRect.X+[int]($x*$sx)),($gameRect.Y+[int]($y*$sy)),[int]($width*$sx),[int]($height*$sy))
}
function Find-Game {
 if(!$region){return}
 foreach($proc in (Get-Process -Name 'dndclient*','ddoclient*' -ErrorAction SilentlyContinue)){
  $box=[QuestPanel]::Client($proc.MainWindowHandle)
  if($box.Width -ge 640 -and $box.Contains($region)){return $box}
 }
}
function Find-Heading($game){
 if(!$game -or $game.IsEmpty){return}
 $width=[Math]::Min($game.Width,[Math]::Max(700,[int]($game.Width*.55)))
 $height=[Math]::Min($game.Height,[Math]::Max(390,[int]($game.Height*.6)))
 $origin=[Drawing.Point]::new(($game.Right-$width),$game.Top)
 $img=[Drawing.Bitmap]::new($width,$height)
 try{
  $g=[Drawing.Graphics]::FromImage($img)
  try{$g.CopyFromScreen($origin,[Drawing.Point]::Empty,$img.Size)}finally{$g.Dispose()}
  $box=[QuestPanel]::Find($img)
  if(!$box.IsEmpty){$box.Offset($origin);return $box}
 }finally{$img.Dispose()}
}
function Update-QuestBox {
 $game=if($fixedGame){$fixedGame}else{Find-Game}
 if(!$game){$script:hudStatus='Waiting for DDO. Use DDO layout if needed.';return $false}
 $script:panelReserve=[Drawing.Rectangle]::new(($game.Right-362),$game.Top,362,240)
 $found=Find-Heading $game
 if(!$found){$script:hudStatus='Waiting for the objectives panel. Keep its heading visible.';return $false}
 $script:layoutMode=$true
 $script:hudStatus=''
 if($watch -ne $found){
  $script:watch=$found
  $script:missionBox=[Drawing.Rectangle]::new(($found.Left-20),($found.Bottom+8),315,88)
  if($floatMode){Fit-Meter}
 }
 return $true
}
function Set-Layout($gameRect){
 $script:fixedGame=$gameRect;$script:manualTitle=$false
 $script:region=Layout-Box $gameRect 6 513 395 486
 $script:watch=Layout-Box $gameRect 1594 114 282 27
 $script:missionBox=Layout-Box $gameRect 1574 148 315 88
 $script:mapBox=Layout-Box $gameRect 1389 118 149 22
 $script:townBox=Layout-Box $gameRect 1704 80 151 21
 $script:layoutMode=$true;$script:reads=0;$script:candidate=''
}
function Read-Hud($box){
 if(!$box -or ($form.WindowState -ne 'Minimized' -and $form.Visible -and $form.Bounds.IntersectsWith($box))){return ''}
 $region=$box;$readingTitle=$true
 (@(Read-Region) -join ' ').Trim()
}
function Resolve-Hud($head,$map,$objective,$town){
 $script:lastMap=if($map){$map}else{$town}
 $script:lastObjective=$objective
 $script:hudReason=''
 $key=Key-Title ($head -replace '\bdie\b','the')
 $mapKey=Key-Title ($map -replace '\bdie\b','the')
 $heading=if($key.Length -ge 4){Match-Quest $head}
 if($heading -and ($catalog[(Key-Title $heading)] -or $known.Key -contains $key)){
  $script:hudReason='Quest heading';return $heading
 }
 $zone=''
 if($objective -match '(?i)(?:slayer|rare encounters|explorer)\s*:\s*(?:the )?([a-z][a-z ''-]{3,55}?)(?:\s*\(|\s+\d|$)'){
  $zone=$Matches[1].Trim()
 }
 if($zone -and ((Key-Title $zone) -eq ($key -replace '^the','') -or ($mapKey.Length -ge 5 -and (Key-Title $zone).EndsWith($mapKey)))){
  $script:hudReason='Wilderness';return $zone
 }
 $target=$heading
 $mapName=if($mapKey.Length -ge 5 -and $map -notmatch '\.\.|\u2026'){Match-Quest $map}
 $trusted=$target -and ($catalog[(Key-Title $target)] -or $known.Key -contains $key)
 if($trusted){$script:hudReason='Quest heading';return $target}
 if($objective -match '\btalk to holtz\b' -and ($mapName -eq 'Party 101' -or $key -match '^party')){$script:hudReason='Holtz objective';return 'Party 101'}
 if($zone -and $zone -match '^(?:land of lamordia|ruins of myth drannor)$' -and !$key){$script:hudReason='Wilderness objectives';return $zone}
 if($mapName -and ($destinations[$mapKey] -or $mapKey -eq 'hallofthearcane' -or $known.Key -contains $mapKey) -and !$town){
  $script:hudReason='Mapped location';return $mapName
 }
 if($target -and !$strict.Checked -and $objective -and $head -match '^[a-zA-Z][a-zA-Z0-9 ,''!:-]{3,64}$' -and !$town){$script:hudReason='Heading with objectives';return $target}
 if($town){$script:hudReason="Map $town"}
 return ''
}
function Read-Title {
 if(!$manualTitle -and !(Update-QuestBox)){
  if(!$fixedGame){return ''}
  $fallback=Read-Hud (Layout-Box $fixedGame 1594 114 282 27)
  if(!$fallback){return ''}
  $exact=Key-Title $fallback
  if(!$catalog[$exact] -and $known.Key -notcontains $exact){return ''}
  $script:hudStatus='';$script:layoutMode=$true;$script:hudReason='Preset heading'
  return $fallback
 }
 if(!$watch){return ''}
 if($layoutMode){
  $head=Read-Hud $watch
  if(!$head){return ''}
  $match=Match-Quest $head
  if($match -and ($catalog[(Key-Title $match)] -or $known.Key -contains (Key-Title $head))){
   $script:hudReason='Quest heading';return $match
  }
  $obj=Read-Hud $missionBox
  $resolved=Resolve-Hud $head '' $obj ''
  if($resolved){return $resolved}
  if($head -match "^[a-zA-Z][a-zA-Z0-9 ,''!:-]{3,64}$"){$script:hudReason='Objective heading';return $head}
  return ''
 }
 if($form.WindowState -ne 'Minimized' -and $form.Visible -and $form.Bounds.IntersectsWith($watch)){return ''}
 $region=$watch;$readingTitle=$true
 $titleLines=@(Read-Region)
 if($titleLines.Count -ne 1){return ''}
 ($titleLines[0] -replace '\s+',' ').Trim()
}
function Observe-Title([string]$title){
 $id=Key-Title $title
 if(!$id -and $hudStatus){$script:reads=0;$notice.Text=$hudStatus;return}
 if(!$id -and $layoutMode){$script:reads=0;$notice.Text=if($lastMap){"Map $lastMap  /  Waiting for quest or wilderness."}else{'Waiting for quest or wilderness.'};return}
 if($id.Length -lt 4 -or $title.Length -gt 85 -or $title -notmatch '[a-zA-Z]' -or $title -match '^(loading|objectives|quests?|options|inventory|map|general|combat|menu|adventure compendium|quest journal|character sheet)\b'){
  $script:reads=0;$notice.Text='Waiting for a clear, single-line quest title.';return
 }
 $target=Match-Quest $title
 if(!$target -or ($title -match '\.\.\.|\u2026' -and $target -eq $title)){$script:reads=0;$notice.Text='Truncated title. Select a wider region or enter the quest manually.';return}
 $resolvedId=Key-Title $target
 $mapped=$known|Where-Object {$_.Key -eq $id -or (Key-Title $_.Name) -eq $resolvedId}|Select-Object -First 1
 if($strict.Checked -and !$mapped -and !($layoutMode -and ($catalog[$resolvedId] -or $hudReason -like 'Wilderness*'))){$script:reads=0;$notice.Text="New title   /   $target. Click Remember title to register.";return}
 $id=$resolvedId
 if($candidate -eq $id){$script:reads++}else{$script:candidate=$id;$script:reads=1}
 if($demoMode){return}
 $notice.Text="Title   /   $target   ($([math]::Min(3,[int]$reads))/3)"
 if($reads -lt 3 -or (Key-Title $area.Text) -eq (Key-Title $target)){return}
 if($area.Text -eq 'Unassigned' -or !$area.Text.Trim()){
  $area.Text=$target;$notice.Text="Current run named $target";return
 }
 End-Session 'Area change'
 $area.Text=$target
 Start-Meter
 $notice.Text="Switched to $target"
}
function New-Recording {
 if(!$script:diagnostics){return}
 if($region.Width*$region.Height -gt 1600000 -or $region.Width -gt 8192 -or $region.Height -gt 8192){throw 'Select just the combat log to record.'}
 $folder=Join-Path $(if($portable){$portableDir}else{$root}) 'Diagnostics'
 [void][IO.Directory]::CreateDirectory($folder)
 $name=($who.Text.Trim() -replace '[^a-zA-Z0-9_-]','_')
 $path=Join-Path $folder ("DDO-"+$name.Substring(0,[math]::Min(40,$name.Length))+"-"+(Get-Date -Format 'yyyyMMdd-HHmmss-fffffff')+'.dcm')
 $writer=[DiagnosticWriter]::new($path,$clock.Elapsed.TotalSeconds)
 $script:diagFile=$path
 $script:diagRuns+=@([IO.Path]::GetFileName($path))
 return $writer
}
function Start-Meter {
 if(!$who.Text.Trim() -or !$area.Text.Trim()){throw 'Enter a character and area first.'}
 try{
  [IO.File]::WriteAllText($profileFile,$who.Text.Trim())
  Save-Companions
 }catch{
  try{
   if($customStorage){throw 'Save folder unavailable. Check the drive or use Save folder and restart.'}
   Use-LocalStorage
   [IO.File]::WriteAllText($profileFile,$who.Text.Trim())
   Save-Companions
   Show-Detail
  }catch{throw 'Cannot save settings. Check Local AppData permissions and free space.'}
 }
 Update-Names
 Scan
 if(!$Test -and $auto.Checked -and !$manualTitle){
  try{[void](Update-QuestBox)}catch{$script:hudStatus='Waiting for objectives.'}
 }
 $clock.Start()
 if(!$Test){
  $writer=$null
  try{$writer=New-Recording}catch{$diagLabel.Text="Recording off: $($_.Exception.GetBaseException().Message)";$script:diagnostics=$false}
  try{$script:capture=[LogCapture]::new($region,$clock,$false,[double][MaskCache]::Rate,$writer);Begin-Ocr}
  catch{if($writer){$writer.Finish($clock.Elapsed.TotalSeconds)};throw}
 }
 $timer.Start();$run.Text='Pause';$choose.Enabled=$false
 $pickTitle.Enabled=$false;$petName.ReadOnly=$true;$summonNames.ReadOnly=$true;$who.ReadOnly=$true;$area.ReadOnly=$true
 $script:reads=0;$script:due=0
}
$pickTitle.Add_Click({
 $before=$script:region
 $form.Hide()
 try{Select-Region;if($pick){$script:watch=$pick;$script:manualTitle=$true;$script:layoutMode=$false;$script:hudStatus=''}}finally{$script:region=$before;$form.Show()}
 try{
  $title=Read-Title
  if($title){$chosenName=Match-Quest $title
   if($chosenName){$notice.Text="$title  ->  $chosenName";if(!$events.Count){$area.Text=$chosenName}}
   else{$notice.Text='Ambiguous title. Enter the quest name manually.'}
  }
  else{$notice.Text='No single title found. Select a tighter region.'}
 }catch{$notice.Text=$_.Exception.Message}
})
$learn.Add_Click({
 try{
  $title=Read-Title;$id=Key-Title $title
  if($id.Length -lt 4){throw 'Select a readable title first.'}
  $label=Match-Quest $title
  if(!$label){throw "Ambiguous title. Widen the region or enter the name manually."}
  if(!$clock.IsRunning -and !$events.Count -and $area.Text.Trim() -and $area.Text -ne 'Unassigned'){$label=$area.Text.Trim()}
  if($clock.IsRunning){$notice.Text="Registered   /   $label"}
  if(!$clock.IsRunning -and [Windows.Forms.MessageBox]::Show($form,"Remember '$title' as '$label'?",'Register area','YesNo') -ne 'Yes'){return}
  $script:known=@($known|Where-Object {$_.Key -ne $id})+@([pscustomobject]@{Key=$id;Name=$label})
  ConvertTo-Json -InputObject $known|Set-Content -LiteralPath $knownFile -Encoding UTF8
  $notice.Text="Registered   /   $label"
 }catch{$notice.Text=$_.Exception.Message}
})
$preset=Ui Button 'Use DDO layout' 16 613 162 36 10
$quality=Ui Button 'OCR settings and results' 410 613 158 36 8
function FF-Valid([string]$path){
 return ($path -match '^[a-z]:\\.+\\ffmpeg\.exe\z' -and [IO.File]::Exists($path))
}
function FF-Remember([string]$path){
 if(!(FF-Valid $path)){throw 'Select a local ffmpeg.exe file.'}
 [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($script:ffConfig))
 [IO.File]::WriteAllText($script:ffConfig,$path)
}
function FF-Resolve {
 if([IO.File]::Exists($script:ffConfig)){
  try{$saved=[IO.File]::ReadAllText($script:ffConfig).Trim();if(FF-Valid $saved){return $saved}}catch{}
 }
 $found=(Get-Command ffmpeg.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1).Source
 if(FF-Valid $found){return $found}
 $legacy=Join-Path $env:ProgramFiles 'Topaz Labs LLC\Topaz Video AI\ffmpeg.exe'
 if(FF-Valid $legacy){return $legacy}
}
function FF-Pick($parent){
 $picker=[Windows.Forms.OpenFileDialog]::new()
 try{
  $picker.Title='Choose a trusted local FFmpeg executable';$picker.Filter='FFmpeg|ffmpeg.exe'
  if($picker.ShowDialog($parent) -ne 'OK'){return}
  try{FF-Remember $picker.FileName;return $picker.FileName}
  catch{[void][Windows.Forms.MessageBox]::Show($parent,$_.Exception.Message,'FFmpeg setup')}
 }finally{$picker.Dispose()}
}
$script:ffConfig=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DDO Combat Meter\ffmpeg-path.txt'
if($portable){$script:ffConfig=Join-Path (Settings-Dir) 'ffmpeg-path.txt'}elseif($Test){$script:ffConfig=Join-Path $root 'ffmpeg-path.txt'}
$script:diagRuns=@();$script:diagnostics=$false;$script:diagFile='';$script:lastDiag=''
$diagLabel=Ui Label '' 16 593 374 19 8 $mint
$quality.Add_Click({
 $dlg=[Windows.Forms.Form]::new()
 $dlg.Text='Capture and results';$dlg.StartPosition='CenterParent';$dlg.ClientSize=[Drawing.Size]::new(540,570)
 $dlg.BackColor=$form.BackColor;$dlg.ForeColor='White';$dlg.Font=[Drawing.Font]::new('Segoe UI',10)
 $script:ffDisplay=FF-Resolve
 $freq=[Windows.Forms.ComboBox]::new();$seconds=[Windows.Forms.ComboBox]::new()
 foreach($c in $freq,$seconds){$c.DropDownStyle='DropDownList';$dlg.Controls.Add($c);$c.Enabled=!$clock.IsRunning}
 $freq.SetBounds(14,38,145,30);$seconds.SetBounds(181,38,145,30)
 $raidOption=[Windows.Forms.CheckBox]::new();$raidOption.Text='Raid mode';$raidOption.SetBounds(353,37,160,30);$raidOption.Checked=[MaskCache]::Raid;$raidOption.Enabled=!$clock.IsRunning;$dlg.Controls.Add($raidOption)
 $freq.Items.AddRange([object[]]@(30,45,60));$seconds.Items.AddRange([object[]]@(5,10,15))
 $freq.SelectedItem=[MaskCache]::Rate;$seconds.SelectedItem=[MaskCache]::Seconds
 $top=[Windows.Forms.Label]::new();$top.SetBounds(14,10,508,26);$top.Text='Live target FPS           Cache seconds          Pause to change';$dlg.Controls.Add($top)
 $diagOpt=[Windows.Forms.CheckBox]::new();$diagOpt.SetBounds(14,74,516,24);$diagOpt.Text='Save diagnostic recording (.dcm) for each live segment'
 $diagOpt.Checked=$script:diagnostics;$diagOpt.Enabled=!$clock.IsRunning;$dlg.Controls.Add($diagOpt)
 $privacy=[Windows.Forms.Label]::new();$privacy.SetBounds(14,101,512,43);$privacy.Text='Includes readable text in the selected log. Saved under '+$(if($portable){$portableDir}else{$storageLabel})+' / Diagnostics. Pause ends the file.';$dlg.Controls.Add($privacy)
 $box=[Windows.Forms.TextBox]::new();$box.Multiline=$true;$box.ReadOnly=$true;$box.ScrollBars='Vertical';$box.BackColor='#162839';$box.ForeColor='White';$box.SetBounds(14,146,512,357);$dlg.Controls.Add($box)
 $download=[Windows.Forms.Button]::new();$download.Text='Download FFmpeg';$download.SetBounds(14,515,163,38)
 $chooseFF=[Windows.Forms.Button]::new();$chooseFF.Text='Choose FFmpeg';$chooseFF.SetBounds(182,515,160,38)
 foreach($btn in $download,$chooseFF){$btn.BackColor='#24384B';$dlg.Controls.Add($btn)}
 $download.Add_Click({try{Start-Process 'https://ffmpeg.org/download.html'}catch{[void][Windows.Forms.MessageBox]::Show('Open https://ffmpeg.org/download.html in your browser.')}})
 $chooseFF.Add_Click({$picked=FF-Pick $dlg;if($picked){$script:ffDisplay=$picked;$box.Text="Saved FFmpeg    $picked"+[Environment]::NewLine+$box.Text}})
 $ok=[Windows.Forms.Button]::new();$ok.Text='Apply and close';$ok.SetBounds(348,515,178,38);$ok.DialogResult='OK';$ok.BackColor='#24384B';$dlg.Controls.Add($ok)
 $tick=[Windows.Forms.Timer]::new();$tick.Interval=750
 $refresh={
  $src=if($replay){'Replay (30 fps)'}elseif($clock.IsRunning){'Live'}else{'Paused'}
  $sample=$samples;$high=$queuePeak;$loss=$dropped;$queue=0
  if($capture){$sample+=$capture.Cache.Sampled;$high=[math]::Max([int]$high,$capture.Cache.Peak);$loss+=$capture.Dropped;$queue=$capture.Count+$ready.Count}
  $elapsed=if($replay){$movieTime}elseif($capture){$runtimeSec+$capture.Runtime.Elapsed.TotalSeconds}else{$runtimeSec}
  $rate=$sample/[math]::Max(0.01,$elapsed)
  $targetRate=if($replay){30}else{[MaskCache]::Rate}
  $lateCount=$late;$copy=$drawTicks;$maskTime=$maskTicks
  if($capture){$lateCount+=$capture.Late;$copy+=$capture.DrawTicks;$maskTime+=$capture.MaskTicks}
  $unit=1000.0/[Diagnostics.Stopwatch]::Frequency/[math]::Max(1,$sample)
  $info=@("$src    /    $sample frames    /    $([math]::Round($rate,1)) of $targetRate FPS","Copy $([math]::Round($copy*$unit,2)) ms   /   Filter $([math]::Round($maskTime*$unit,2)) ms   /   Late $lateCount","Queue $queue    /    Peak pending $high    /    Dropped $loss","OCR retries $retryCount    /    Gaps $gaps    /    Bridged $bridged","Recovered spell crits $recoveredCrits / Suspected duplicate hits $duplicateCandidates","Sequence repairs $repairs    /    Rows skipped $suppressed","Joined $joined   /   Digit corrections $corrected   /   Resisted $($metrics.resisted)","","Map    $lastMap","Objectives    $lastObjective","","ABILITY    /    Damage    /    Crits    /    Crit dmg    /    Best")
  if(!$replay){
   $detailLine=if($capture){"$health / Target now $($capture.Cache.Effective) FPS / Merged $($merged+$capture.Cache.Merged) / Scrolls $($scrollCount+$capture.Cache.Scrolls)"}else{"Peak lag $([Math]::Round($maxDelay,2))s / Merged $merged / Scrolls $scrollCount"}
   $info=@($detailLine)+$info
   foreach($lagEntry in $lagLog){$info+="Lag at $($lagEntry.StartSeconds)s for $($lagEntry.Duration)s / peak $($lagEntry.PeakAge)s"}
  }
  Update-Uptime $elapsed
  $info=@("Arcane failures $([int]$statusCounts['Arcane failure'])   /   Incapacitated $([int]$statusCounts.Incapacitated)   /   Deaths $([int]$statusCounts.Death)","Combat uptime $($upSeconds)s   /   Possible aura hits $(@($events|Where-Object {$_.AuraWindow -and $_.Group -ne 'Healing'}).Count)")+$info
  $info=@(Divine-Report)+$info
  if($clipWarnings){$info=@("Possible right-edge clipping ($clipWarnings). Widen Select log.")+$info}
  foreach($entry in $incidents){$info+="$($entry.Seconds)s   $($entry.Type)   $($entry.Message)"}
  foreach($name in ($metrics.knownDamage.Keys|Sort-Object)){$row=$metrics.spells[$name];$info+=("$name   /   $($metrics.knownDamage[$name])   /   $([int]$row.Count)   /   $([long]$row.Damage)   /   $([long]$row.Best)")}
  $info+='Only named attacks and hits linked to a spell notice are attributed.'
  $info+="Recovery crits are separate. Numeric repairs $numberChecks"
  $info+=""
  $info+="WEAPON ROLLS   /   Assigned hit   /   Damage in order"
  foreach($entry in (Attack-Report)){
   $flag=if($entry.Ambiguous){'REVIEW'}elseif(!$entry.Assigned){'UNMATCHED'}else{'Linked'}
   $info+="$($entry.Seconds)s   $flag   $($entry.Assigned)   /   $($entry.Sequence)"
  }
  if($script:diagFile){$info+="Diagnostic file    $script:diagFile";$info+=$diagLabel.Text}
  $info+="FFmpeg    $(if($script:ffDisplay){$script:ffDisplay}else{'Choose ffmpeg.exe for Replay'})"
  $value=$info -join [Environment]::NewLine
  if($box.Text -ne $value){$scroll=$box.SelectionStart;$box.Text=$value;$box.SelectionStart=[math]::Min($scroll,$box.TextLength);$box.ScrollToCaret()}
 }
 $tick.Add_Tick($refresh)
 try{
  & $refresh
  $tick.Start()
  if($dlg.ShowDialog($form) -eq 'OK' -and !$clock.IsRunning){
   $script:diagnostics=$diagOpt.Checked
   $diagLabel.Text=if($script:diagnostics){'REC enabled / starts with next live capture'}else{''}
   [MaskCache]::Rate=[int]$freq.SelectedItem;[MaskCache]::Seconds=[int]$seconds.SelectedItem;[MaskCache]::Raid=$raidOption.Checked
   if(!$Test){[IO.File]::WriteAllText($captureSettings,"$([MaskCache]::Rate),$([MaskCache]::Seconds),$([MaskCache]::Raid)")}
  }
 }finally{$tick.Dispose();$dlg.Dispose()}
})

$folderBtn=Ui Button 'Save folder' 574 613 109 36 9
$folderBtn.Add_Click({
 $next=Pick-Storage $root $form
 if($next){
  [void][Windows.Forms.MessageBox]::Show("After restarting the meter, history will be saved in:`r`n$next`r`n`r`nCurrent saves remain in:`r`n$root`r`n`r`nFinish any active run before restarting. Use Import history to copy previous runs.",'Save folder')
 }
})
$import=Ui Button 'Import history' 689 613 108 36 9
function Import-History($folder,$selected=$null){
 $seen=@{}
 foreach($existing in (Get-ChildItem -LiteralPath $root -Filter 'run-*.json')){
  $key=Get-RunStamp $existing.Name
  if($key){$seen[$key]=$true}
 }
 $added=0
 if($null -eq $selected){$selected=@(Read-HistoryFiles $folder)}
 foreach($entry in $selected){
  $data=$entry.Data
  if(!$entry.Stamp){
   if(Test-Path -LiteralPath $knownFile){continue}
   [IO.File]::Copy($entry.File.FullName,$knownFile);$script:known=@($data)
  }else{
   if($seen.ContainsKey($entry.Stamp)){continue}
   $dest=Join-Path $root (Get-RunName $data $entry.Stamp)
   [IO.File]::Copy($entry.File.FullName,$dest)
   $seen[$entry.Stamp]=$true
  }
  $added++
 }
 $script:history=@(Read-HistoryFiles $root|Where-Object Stamp|Sort-Object Stamp -Descending|ForEach-Object {$_.Data})
 Refresh-Runs
 $added
}
function Choose-History($folder){
 $entries=@(Read-HistoryFiles $folder|Sort-Object Stamp -Descending)
 if(!$entries.Count){$notice.Text='No saved runs or titles found in this folder.';return}
 $dialog=[Windows.Forms.Form]::new()
 $dialog.Text='Choose history to import';$dialog.ClientSize=[Drawing.Size]::new(720,400)
 $dialog.StartPosition='CenterParent';$dialog.Font=$form.Font
 $choices=[Windows.Forms.CheckedListBox]::new()
 $choices.SetBounds(12,12,696,325);$choices.CheckOnClick=$true;$choices.HorizontalScrollbar=$true
 foreach($entry in $entries){[void]$choices.Items.Add($entry.Label,$false)}
 $dialog.Controls.Add($choices)
 $all=[Windows.Forms.CheckBox]::new();$all.Text='Select all';$all.SetBounds(12,348,110,36)
 $all.Add_CheckedChanged({for($i=0;$i -lt $choices.Items.Count;$i++){$choices.SetItemChecked($i,$all.Checked)}})
 $dialog.Controls.Add($all)
 $go=[Windows.Forms.Button]::new();$go.Text='Import selected';$go.SetBounds(420,348,155,36);$go.DialogResult='OK'
 $cancel=[Windows.Forms.Button]::new();$cancel.Text='Cancel';$cancel.SetBounds(585,348,123,36);$cancel.DialogResult='Cancel'
 $dialog.Controls.Add($go);$dialog.Controls.Add($cancel);$dialog.CancelButton=$cancel
 try{
  if($dialog.ShowDialog($form) -eq 'OK'){
   $chosen=@(foreach($index in $choices.CheckedIndices){$entries[$index]})
   $n=Import-History $folder $chosen
   $notice.Text="Imported $n files. Existing saves skipped."
  }
 }finally{$dialog.Dispose()}
}
$import.Add_Click({
 if($clock.IsRunning){$state.Text='Pause before importing.';return}
 $picker=[Windows.Forms.FolderBrowserDialog]::new()
 $picker.Description='Select a previous meter history folder'
 $picker.ShowNewFolderButton=$false
 try{if($picker.ShowDialog($form) -eq 'OK'){
  Choose-History $picker.SelectedPath
  
 }}catch{$notice.Text=$_.Exception.Message}finally{$picker.Dispose()}
})
$preset.Add_Click({
 if($clock.IsRunning){$state.Text='Pause first, then select the game image.';return}
 $before=$script:region
 $form.Hide()
 try{Select-Region}finally{$form.Show();$script:region=$before}
 if(!$pick -or $pick.Width -lt 800 -or $pick.Height -lt 500){$state.Text='Drag around the whole game, excluding borders.';return}
 Set-Layout $pick
 $auto.Checked=$true
 try{
  $title=Read-Title
  if($title){
   $resolved=Match-Quest $title
   if(!$resolved){$notice.Text='Ambiguous title. Enter the quest name manually.';return}
   $notice.Text="Detected $resolved. Auto switch confirms after three readings."
  }else{$notice.Text='Layout set. Keep the objectives heading visible.'}
  $state.Text='Regions set. Use Check log to verify OCR.'
 }catch{$notice.Text=$_.Exception.Message}
})
$auto.Add_CheckedChanged({$script:reads=0;if($auto.Checked -and !$manualTitle){$notice.Text='Automatic objectives scan when tracking starts.'}})
if(!$Test){$auto.Checked=$true}
$finish.Add_Click({try{End-Session 'End run'}catch{$state.Text="Save failed. $($_.Exception.Message)"}})
$form.Add_FormClosing({
 if($busyMovie){$script:cancelMovie=$true;$_.Cancel=$true;return}
 if($Test){return}
 try{Stop-Run;Archive-Run 'Closed'}catch{$_.Cancel=$true;$state.Text='History save failed. Run retained.'}
})
Refresh-Runs
$copy.Add_Click({
 try{if($view.Text){[Windows.Forms.Clipboard]::SetText($view.Text);$state.Text='Preview copied. Paste it into chat for tuning.'}}catch{$state.Text='Clipboard busy. Try again.'}
})
$check.Add_Click({
 if($demoMode){Clear-Run}
 Stop-Run
 if(!$region){$state.Text='Select the combat log first.';return}
 try{Scan;if($visibleCount){$state.Text="Paused. Visible hits below are not timed."}else{$state.Text="Paused. No outgoing damage in view."}}catch{$state.Text=$_.Exception.Message}finally{$script:previous=$null;$script:weaponRoll=$null;$script:rollFragment=$null;$script:waitingSpell=$null;$script:lastBanner=""}
})
function Replay-Clip([string]$file,[string]$exe){
 if($clock.IsRunning -or $events.Count -or $turns.Count){throw 'End the current run before replay.'}
 Clear-Run
 $script:replay=$true;$script:movieTime=0.0;$script:previous=$null
 $script:cancelMovie=$false
 Update-Names
 $cache=[MaskCache]::new();$ctx=@{movie=$true};$frame=0
 $diag=[IO.Path]::GetExtension($file) -eq '.dcm'
 $reader=if($diag){[DiagnosticReader]::new($file)}else{[MovieReader]::new($exe,$file)}
 try{
  while(!$cancelMovie -and ($img=$reader.Read())){
   if($diag){
    $script:movieTime=$img.Time
    $cache.Insert($img,$reader.Major)
   }else{
   $script:movieTime=$frame/30.0
   try{
    if($img.Width*$img.Height -gt 1600000){throw 'Crop the clip to the combat log first.'}
    $cache.Push($img,$movieTime,$false)
   }finally{$img.Dispose()}
   }
   $frame++;$script:samples=$frame
   $item=$cache.Take()
   if($item){
    foreach($result in (Analyze-Mask $item $cache $ctx)){Review-Frame $result}
    $view.Lines=[string[]]$lastLines
   }
   if($frame%10 -eq 0){
    $state.Text="Replay  {0:N1}s  /  {1} changes  /  {2} retries" -f $movieTime,$cache.Changed,$retryCount
    Show-Stats
    [Windows.Forms.Application]::DoEvents()
   }
  }
  Flush-Window ([double]::MaxValue)
  if(!$frame){throw 'No frames decoded.'}
  $script:movieTime=if($diag){$reader.Duration}else{$frame/30.0}
  Show-Stats
  $state.Text="Replay  {0:N1}s  /  {1} gaps  /  {2} bridged  /  {3} retries" -f $movieTime,$gaps,$bridged,$retryCount
  if($diag -and $reader.Limited){$state.Text="Partial recording: size limit reached. "+$state.Text}
  if($diag -and $reader.Skipped){$state.Text="Partial recording: $($reader.Skipped) masks skipped. "+$state.Text}
  if($cancelMovie){$state.Text='Partial replay. Reset before live capture.'}
 }finally{$reader.Dispose()}
}
$movie.Add_Click({
 if($busyMovie){$script:cancelMovie=$true;return}
 if($events.Count -or $turns.Count -or $clock.IsRunning){$state.Text='End or reset the run before replay.';return}
 $dlg=[Windows.Forms.OpenFileDialog]::new()
 try{
  $dlg.Title='Select a diagnostic recording or cropped combat video'
  $dlg.Filter='Combat recordings|*.dcm;*.mp4;*.mkv;*.mov;*.avi|Diagnostic cache|*.dcm|Video|*.mp4;*.mkv;*.mov;*.avi'
  if($script:diagFile){$dlg.InitialDirectory=[IO.Path]::GetDirectoryName($script:diagFile)}
  if($dlg.ShowDialog($form) -ne 'OK'){return}
  $exe=''
  if([IO.Path]::GetExtension($dlg.FileName) -ne '.dcm'){$exe=FF-Resolve
  if(!$exe){
   $exe=FF-Pick $form
   if(!$exe){$state.Text='Open OCR settings and results > Download FFmpeg.';return}
  }
  }
  $enabled=@($form.Controls|Where-Object {$_.Enabled -and $_ -ne $movie -and $_ -isnot [Windows.Forms.Label]})
  foreach($ctl in $enabled){$ctl.Enabled=$false}
  $script:busyMovie=$true;$movie.Text='Cancel'
  Replay-Clip $dlg.FileName $exe
 }catch{$state.Text=$_.Exception.Message}
 finally{
  $dlg.Dispose();$script:busyMovie=$false;$movie.Text='Replay'
  foreach($ctl in $enabled){$ctl.Enabled=$true}
 }
})
$demo.Add_Click({
 if($replay){Clear-Run}
 if($clock.IsRunning -or $events.Count -or $turns.Count){$state.Text='Pause, save and reset before running the demo.';return}
 $script:previous=@()
 $script:demoMode=$true
 Add-Frame $sample 0
 $view.Lines=$sample
 Show-Stats
 $visible.Text='DEMO   /   2 outgoing hits, 1 incoming ignored'
 $state.Text='Sample only. Reset or Start to leave demo.'
 $script:demoMode=$true
 $script:previous=$null;$script:weaponRoll=$null;$script:rollFragment=$null;$script:waitingSpell=$null;$script:lastBanner=""
})
$choose.Add_Click({
 if($demoMode){Clear-Run}
 $form.Hide()
 try{Select-Region;if($pick -and !$manualTitle){if($fixedGame -and !$fixedGame.Contains($pick)){$script:fixedGame=$null};$script:watch=$null;$script:layoutMode=$false;$script:hudStatus=''}}finally{$form.Show()}
 if($pick){$state.Text="Selected $($region.Width) x $($region.Height). Start before attacking."}
})
function Toggle-Capture {
 if($replay){$state.Text="Reset before starting live capture.";return}
 if($demoMode){Clear-Run}
 if($clock.IsRunning){Stop-Run;$state.Text="Paused. $dropped frames dropped.";return}
 if(!$region){$state.Text='Click Select log and drag around Combat text.';return}
 try{Start-Meter}catch{Stop-Run;$state.Text=$_.Exception.Message}
}
$run.Add_Click({Toggle-Capture})
$timer.Add_Tick({
 $timer.Stop()
 try{Poll-Log
 if($auto.Checked -and $clock.ElapsedMilliseconds -ge $due){
  $script:due=$clock.ElapsedMilliseconds+2100
  try{$detectedTitle=Read-Title}catch{$script:hudStatus='Heading scan unavailable. Retrying.';$detectedTitle=''}
  Observe-Title $detectedTitle
 }
 if($clock.IsRunning){$timer.Start()}}catch{Stop-Run;$state.Text=$_.Exception.Message}
})
function Reset-Capture {
 try{End-Session 'Manual reset'}catch{$state.Text="Save failed. $($_.Exception.Message)"}
}
$reset.Add_Click({Reset-Capture})
$save.Add_Click({
 if($demoMode){$state.Text="Demo data cannot be exported.";return}
 if($clock.IsRunning){Stop-Run}
 if(!$events.Count -and !$incidents.Count -and !$turns.Count){$state.Text='No events to export yet.';return}
 Stop-Run
 $dlg=[Windows.Forms.SaveFileDialog]::new(); $dlg.InitialDirectory=$(if($portable){Join-Path $portableDir 'Exports'}else{$root});$dlg.Filter='CSV files|*.csv';$dlg.FileName=$(if($replay){'DDO-Replay-'}else{'DDO-Combat-'})+($who.Text.Trim() -replace '[^a-zA-Z0-9_-]','_' )+'-'+(Get-Date -Format yyyyMMdd-HHmmss)+'.csv'
 try{if($dlg.ShowDialog($form) -eq 'OK'){Save-Run $dlg.FileName;$state.Text=if($replay){'Replay exported. Reset for live capture.'}else{'Saved. Start to resume.'}}else{$state.Text='Paused.'}}catch{$state.Text=$_.Exception.Message}finally{$dlg.Dispose()}
})
Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Windows.Forms;
using System.Runtime.InteropServices;
public class MeterFloat : Form {
 [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h,int id,uint mods,uint key);
 [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h,int id);
 [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h,int i);
 [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h,int i,int v);
 public Rectangle[] Avoid=new Rectangle[0];
 public Rectangle Work;
 public int Pending;
 public bool Locked;
 public string Header="",Rate="",Foot="";
 public string[] Rows=new string[0];
 Font big=new Font("Segoe UI",21,FontStyle.Bold),small=new Font("Segoe UI",9);
 Point grab;
 public MeterFloat(){
  FormBorderStyle=FormBorderStyle.None;ShowInTaskbar=false;TopMost=true;
  StartPosition=FormStartPosition.Manual;DoubleBuffered=true;BackColor=Color.FromArgb(13,25,36);
  Width=230;Height=240;Opacity=.9;
 }
 protected override bool ShowWithoutActivation{get{return true;}}
 protected override CreateParams CreateParams{get{var p=base.CreateParams;p.ExStyle|=0x08080080;return p;}}
 public void LockMouse(bool on){
  int style=GetWindowLong(Handle,-20);
  SetWindowLong(Handle,-20,on?style|32:style&~32);
  Locked=on;
 }
 public bool Bind(int i,uint k){return RegisterHotKey(Handle,i,0x4003,k);}
 public void ReleaseKeys(){for(int i=1;i<=5;i++)UnregisterHotKey(Handle,i);}
 protected override void WndProc(ref Message m){
  if(m.Msg==0x312){Pending=m.WParam.ToInt32();return;}
  base.WndProc(ref m);
 }
 public bool Safe(Point p){
  Rectangle r=new Rectangle(p,Size);
  if(!Work.Contains(r))return false;
  foreach(var box in Avoid)if(r.IntersectsWith(box))return false;
  return true;
 }
 public bool Place(Point p){
  if(Safe(p)){Location=p;return true;}
  for(int y=Work.Top+6;y<=Work.Bottom-Height;y+=12)
   for(int x=Work.Right-Width-6;x>=Work.Left;x-=12){
    Point q=new Point(x,y);if(Safe(q)){Location=q;return true;}
   }
  return false;
 }
 protected override void OnMouseDown(MouseEventArgs e){base.OnMouseDown(e);grab=e.Location;}
 protected override void OnMouseMove(MouseEventArgs e){
  base.OnMouseMove(e);
  if(!Locked && Capture && e.Button==MouseButtons.Left){
   Point p=new Point(Left+e.X-grab.X,Top+e.Y-grab.Y);
   if(Safe(p))Location=p;
  }
 }
 protected override void OnFormClosing(FormClosingEventArgs e){
  if(e.CloseReason==CloseReason.UserClosing){e.Cancel=true;Pending=2;}
  base.OnFormClosing(e);
 }
 protected override void Dispose(bool d){if(d){big.Dispose();small.Dispose();}base.Dispose(d);}
 protected override void OnPaint(PaintEventArgs e){
  Graphics g=e.Graphics;
  g.DrawString(Header,small,Header.EndsWith("RED")?Brushes.Salmon:Header.EndsWith("AMBER")?Brushes.Gold:Brushes.Aquamarine,11,7);
  g.DrawString(Rate,big,Brushes.White,9,24);
  int y=70;
  foreach(string row in Rows){
   string[] a=row.Split('|');
   g.DrawString(a[0],small,Brushes.LightSteelBlue,11,y);
   g.DrawString(a[1],small,Brushes.White,218-g.MeasureString(a[1],small).Width,y);
   y+=21;
  }
  g.DrawLine(Pens.DarkSlateGray,12,y+2,218,y+2);
  g.DrawString(Foot,small,Brushes.Aquamarine,11,y+9);
 }
}
'@
$floatMeter=[MeterFloat]::new()
$trayMeter=[Windows.Forms.NotifyIcon]::new()
$trayMeter.Icon=[Drawing.SystemIcons]::Application
$trayMeter.Text='DDO Combat Meter 4.30.4'
$floatMenu=[Windows.Forms.ContextMenuStrip]::new()
$trayMeter.ContextMenuStrip=$floatMenu
$floatMeter.ContextMenuStrip=$floatMenu
$floatTick=[Windows.Forms.Timer]::new()
$floatTick.Interval=200
$script:floatMode=$false
$script:floatHidden=$false
$script:floatPoint=[Drawing.Point]::new(-32000,-32000)
function Float-Item($items,$label,$action){
 $item=$items.Add($label)
 $item.add_Click($action)
 return $item
}
function Restore-Meter {
 if($script:restoringMeter -or $form.IsDisposed){return}
 $script:restoringMeter=$true
 $script:floatMode=$false;$script:floatHidden=$false
 $floatTick.Stop()
 try{
  $floatMeter.Pending=0
  $floatMeter.ReleaseKeys()
  $floatMeter.Hide()
  $bounds=if($form.WindowState -eq 'Minimized'){$form.RestoreBounds}else{$form.Bounds}
  $wa=[Windows.Forms.Screen]::FromRectangle($bounds).WorkingArea
  $x=[math]::Max($wa.Left,[math]::Min($bounds.Left,$wa.Right-$bounds.Width))
  $y=[math]::Max($wa.Top,[math]::Min($bounds.Top,$wa.Bottom-$bounds.Height))
  $dest=[Drawing.Rectangle]::new($x,$y,$bounds.Width,$bounds.Height)
  if($clock.IsRunning -and $dest.IntersectsWith($region)){
   foreach($cx in @($wa.Left,($wa.Right-$bounds.Width))){
    foreach($cy in @($wa.Top,($wa.Bottom-$bounds.Height))){
     $rect=[Drawing.Rectangle]::new($cx,$cy,$bounds.Width,$bounds.Height)
     if($wa.Contains($rect) -and !$rect.IntersectsWith($region)){$dest=$rect;break}
    }
    if(!$dest.IntersectsWith($region)){break}
   }
   if($dest.IntersectsWith($region)){Stop-Run;$state.Text='Paused to avoid covering your log.'}
  }
 }catch{
  $timer.Stop();$clock.Stop();$run.Text='Start'
  $state.Text="Restore interrupted: $($_.Exception.GetBaseException().Message)"
 }finally{
  try{
   $form.WindowState='Normal'
   if(!$form.Visible){$form.Show()}
   if($dest){$form.Location=$dest.Location}
   $form.BringToFront();$form.Activate()
   if($form.Visible -and $form.WindowState -eq 'Normal'){$trayMeter.Visible=$false}
  }finally{$script:restoringMeter=$false}
 }
}
function Fit-Meter {
 $boxes=@($region,$watch)
 if($auto.Checked -and !$manualTitle -and $panelReserve){$boxes+=@($panelReserve)}
 if($layoutMode){$boxes+=@($mapBox,$missionBox,$townBox)}
 $floatMeter.Avoid=[Drawing.Rectangle[]]@($boxes | Where-Object {$_})
 $floatMeter.Work=[Windows.Forms.Screen]::FromRectangle($region).WorkingArea
 $floatMeter.Height=104+21*$floatMeter.Rows.Length
 if(!$floatMeter.Place($floatPoint)){
  Restore-Meter
  $state.Text='Overlay will not fit. Select fewer fields or a smaller log region.'
  return
 }
 if(!$floatHidden){$floatMeter.Show()}
}
function Paint-Meter {
 $mode=if($clock.IsRunning){'LIVE'}else{'PAUSED'}
 $floatMeter.Header="$(if($capture -and $capture.Cache.Recorder){'REC'}else{'DDO'})   /   $mode   /   $(if($clock.IsRunning){$health})"
 $floatMeter.Rate=$main.Text+' DPS'
 $values=@($overall,$fighting,$metrics.peak,$crit,$metrics.damage,$tot.Healing,$gaps,$highest,$metrics.given,$upSeconds,[int]$statusCounts["Arcane failure"],[int]$statusCounts.Incapacitated,[int]$statusCounts.Death,$divine.Uses,$divine.KillTurns,$divine.Destroyed,$divine.Best,$divine.Average,$divine.MaxHD,$divine.Capacity,[long]$metrics.types.positive,$metrics.restored.Healing,$metrics.posCrit,$metrics.hpCount.Healing,$divine.Successful,$divine.Cowered,$divine.Affected,$divine.Unknown,$divine.AverageAffected,$divine.CowerTurns)
 $list=@()
 for($j=0;$j -lt $floatFields.Count;$j++){
  if($floatFields[$j].Checked){
   $v=if($j -in 17,28){'{0:N2}' -f $values[$j]}elseif($j -eq 3){if($crit){'~{0:N0}' -f $crit}else{'--'}}else{'{0:N0}' -f $values[$j]}
   $list+=($floatFields[$j].Text+'|'+$v)
  }
 }
 $floatMeter.Rows=[string[]]$list
 $floatMeter.Foot=if($capture -and $capture.Cache.Recorder -and $capture.Cache.Recorder.Error){'REC error / Ctrl+Alt+D'}elseif($clock.Elapsed.TotalSeconds -le $warnUntil){'Check log width / Ctrl+Alt+D'}elseif($floatMeter.Locked){'Locked    /    Ctrl+Alt+L to unlock'}else{'Drag to move    /    Right-click menu'}
 $floatMeter.Invalidate()
}
function Float-Action($id){
 if(!$floatMode -or $floatBusy){return}
 $script:floatBusy=$true
 try{
  switch($id){
   1 {$script:floatHidden=!$floatHidden;if($floatHidden){$floatMeter.Hide()}else{Fit-Meter}}
   2 {Restore-Meter;return}
   3 {
    if(!$clock.IsRunning){$floatMeter.Hide()}
    Toggle-Capture
    if(!$clock.IsRunning -and $run.Text -eq 'Start' -and $state.Text -notlike 'Paused*'){Restore-Meter;return}
    if(!$floatHidden){$floatMeter.Show()}
   }
   4 {
    if([Windows.Forms.MessageBox]::Show('Save this run, clear the meter and pause?','DDO Combat Meter','YesNo','Question','Button2', [Windows.Forms.MessageBoxOptions]::DefaultDesktopOnly) -eq 'Yes'){
     Reset-Capture
     if($state.Text -like 'Save failed*'){Restore-Meter;return}
    }
   }
   5 {$floatMeter.LockMouse(!$floatMeter.Locked);$lockItem.Checked=$floatMeter.Locked}
  }
  Paint-Meter
 }catch{
  $problem=$_.Exception.GetBaseException().Message
  Restore-Meter
  $state.Text="Overlay action failed: $problem"
 }finally{$script:floatBusy=$false}
}
$hideItem=Float-Item $floatMenu.Items 'Hide / show overlay    Ctrl+Alt+H' {Float-Action 1}
$openItem=Float-Item $floatMenu.Items 'Dashboard    Ctrl+Alt+D' {Float-Action 2}
$pauseItem=Float-Item $floatMenu.Items 'Pause / start    Ctrl+Alt+P' {Float-Action 3}
$resetItem=Float-Item $floatMenu.Items 'Save and reset    Ctrl+Alt+R' {Float-Action 4}
$lockItem=Float-Item $floatMenu.Items 'Click-through    Ctrl+Alt+L' {Float-Action 5}
$alphaMenu=$floatMenu.Items.Add('Opacity')
foreach($pct in 40,60,75,90,100){
 $opt=Float-Item $alphaMenu.DropDownItems "$pct%" {
  $floatMeter.Opacity=[double]$this.Tag/100
  foreach($o in $alphaMenu.DropDownItems){$o.Checked=$o -eq $this}
 }
 $opt.Tag=$pct;$opt.Checked=$pct -eq 90
}
$fieldsMenu=$floatMenu.Items.Add('Visible statistics')
$floatFields=@()
foreach($label in 'Quest DPS','Active DPS','Peak 3s','Top crit','Total damage','HP restored','Gaps','Highest hit','HP given','Combat uptime (s)','Arcane failures','Incapacitations','Deaths','Turn attempts','Turns with kills','Undead destroyed','Best turn','Kills per turn','Max individual HD','Total HD capacity','Positive damage','Positive healing','Positive crits','Healing crits','Confirmed turns','Undead cowered','Undead affected','Unconfirmed turns','Affected per turn','Turns with cower'){
 $opt=Float-Item $fieldsMenu.DropDownItems $label {Paint-Meter;Fit-Meter}
 $opt.CheckOnClick=$true;$opt.Checked=$floatFields.Count -lt 7
 $floatFields+=$opt
}
$script:overlayPath=Join-Path (Settings-Dir) 'overlay.json'
function Save-OverlayPrefs {
 $selected=@($floatFields|Where-Object Checked|ForEach-Object {$_.Text})
 $data=[pscustomobject]@{Left=$floatPoint.X;Top=$floatPoint.Y;Opacity=[int]($floatMeter.Opacity*100);Fields=$selected;Locked=$floatMeter.Locked}
 try{$data|ConvertTo-Json|Set-Content -LiteralPath $overlayPath -Encoding UTF8 -ErrorAction Stop}catch{$state.Text='Could not save overlay settings.'}
}
function Load-OverlayPrefs {
 if(!(Test-Path -LiteralPath $overlayPath)){return}
 try{
  $data=Get-Content -LiteralPath $overlayPath -Raw|ConvertFrom-Json
  if($data.Opacity -notin 40,60,75,90,100 -or $null -eq $data.Fields){return}
  $script:floatPoint=[Drawing.Point]::new([int]$data.Left,[int]$data.Top)
  $floatMeter.Opacity=$data.Opacity/100.0
  foreach($o in $alphaMenu.DropDownItems){$o.Checked=($o.Tag -eq $data.Opacity)}
  foreach($f in $floatFields){$f.Checked=($data.Fields -contains $f.Text)}
  $floatMeter.LockMouse($data.Locked -eq $true);$lockItem.Checked=$floatMeter.Locked
 }catch{$state.Text='Ignored invalid overlay settings.'}
}
if(!$Test){Load-OverlayPrefs}
$trayMeter.add_DoubleClick({Restore-Meter})
$form.add_Resize({
 if($floatMode -and !$script:restoringMeter -and $form.WindowState -eq 'Normal'){$floatMeter.Pending=2}
})
$floatMeter.add_LocationChanged({$script:floatPoint=$floatMeter.Location})
$floatTick.add_Tick({
 try{
 if($floatMode -and $form.Visible -and $form.WindowState -eq 'Normal'){Restore-Meter;return}
 if($floatMeter.Pending){
  $cmdId=$floatMeter.Pending;$floatMeter.Pending=0
  Float-Action $cmdId
 }
 if($floatMode -and !$floatBusy){
  if(!$clock.IsRunning -and $run.Text -eq 'Start' -and $state.Text -notmatch '^(Paused|Ready)'){Restore-Meter;return}
  Paint-Meter
 }
 }catch{
  $problem=$_.Exception.GetBaseException().Message
  Restore-Meter
  $state.Text="Overlay update failed: $problem"
 }
})
$heading.add_Click({
 if($busyMovie -or $replay){$state.Text='Finish replay and reset before using Overlay.';return}
 if(!$region){$state.Text='Select the combat log before using Overlay.';return}
 try{
  $form.WindowState='Minimized'
  $floatMeter.Pending=0
  if(!$clock.IsRunning){Toggle-Capture}
  if(!$clock.IsRunning){Restore-Meter;return}
  $script:floatMode=$true;$script:floatHidden=$false
  $trayMeter.Visible=$true
  Paint-Meter;Fit-Meter
  if(!$floatMode){return}
  $missed=''
  foreach($i in 1..5){
   $k='HDPRL'[$i-1]
   if(!$floatMeter.Bind($i,[int]$k)){$missed+=" $k"}
  }
  if($missed){$trayMeter.ShowBalloonTip(4000,'Shortcut unavailable',"Ctrl+Alt keys in use:$missed. Use the tray menu.",'Warning')}
  $floatTick.Start()
 }catch{Restore-Meter;$state.Text=$_.Exception.Message}
})
$form.add_FormClosed({
 if(!$Test){Save-OverlayPrefs}
 $floatTick.Dispose();$trayMeter.Dispose();$floatMenu.Dispose();$floatMeter.Dispose()
})
if($Test){
 Show-Stats
 $stats.Text
 $temp=[IO.Path]::GetTempFileName()
 Save-Run $temp
 if(@(Import-Csv $temp).Count -ne 3){throw 'CSV failed'}
 Remove-Item -LiteralPath $temp
 Clear-Run
 if($events.Count -or $main.Text -ne '0'){throw 'Reset failed'}
 $cases=@('(Combat): You hit Ogre for 1,234 points of','pierce damage.','You hit Ogre for 33 points of fire damage. You hit Ogre for 24 points of acid damage.','Ogre hits you for 900 points of damage.','Your Lightning Strike hits Ogre for 42 damage.','You are hit for 123 damage.','Y0u h1t Ogre f0r 1O5 points of cold darnage.','You deal 123 force damage to Ogre.')
 $parsed=@(Read-Hits $cases)
 if(($parsed.Damage -join ',') -ne '1234,33,24,42,105,123'){throw "Unexpected hits $($parsed.Damage)"}
 $heals=@('(Combat): You heal 55 points of damage from','Greater Vigor.','(Combat): You heal 27 points of damage from','Greater Vlgor.','(Combat): Your observation effect has been','removed from you.','(Combat): Your observation effect has been','removed from you.','(Combat): Spell Crit! Your Greater Vigor, Mass has','greater effect!','(Combat): You heal 55 points of damage from','Greater Vigor.','General:','17')
 $real=@('acid damage.','(Combat): Your thrill of the hunt effect has been','removed from you.','(Combat): You are affected by your thrill of the hunt.','(Combat): You gain +3 damage for 6 seconds after','damaging an opponent beneath 25% health.','(Combat): You hit Asylum Orderly for 1,664 points of','pierce damage.','(Combat): You hit Asylum Orderly for 650 points of','slash damage.','(Combat): Your thrill of the hunt effect has been','removed from you.','General:')
 $script:previous=@()
 Add-Frame $heals 1
 if($visibleHeal -ne 137 -or (Get-Rate 2 3) -ne 0){throw 'Heals failed'}
 Add-Frame $real 2
 Add-Frame $real 3
 Show-Stats
 $stats.Text
 if($visibleSum -ne 2314 -or $events.Count -ne 5 -or (Get-Rate 10 10) -ne 231.4){throw 'Actual log failed'}
 Clear-Run
 $form.Show()
 $demo.PerformClick()
 if($events.Count -ne 2 -or $main.Text -notmatch '5.450'){throw "Demo failed $($main.Text) $($events.Count)"}
 Clear-Run
 $script:region=[Drawing.Rectangle]::new(-2000,-2000,400,200)
 $script:frame=$heals
 function Read-Region { $script:frame }
 $check.PerformClick()
 if($visible.Text -notmatch '137' -or $events.Count){throw "Check log failed $($state.Text)"}
 $run.PerformClick()
 if(!$clock.IsRunning){throw "Start failed $($state.Text)"}
 $script:frame=$real
 Scan
 Scan
 $run.PerformClick()
 if($clock.IsRunning -or $events.Count -ne 2 -or $events[0].Damage -ne 1664 -or $events[1].Damage -ne 650){throw "Live buttons failed $($state.Text) $($stats.Text)"}
 'Check log, Start, duplicate frame and Pause passed'
 $form.Hide()
 Clear-Run
 $sneak=@('Combat): You sneak attack Head Orderly for 1,005',')0ints of pierce damage after 722 were blocked by','Silver damage reduction.')
 $script:previous=@()
 Add-Frame $sneak 1
 if($visibleSum -ne 1005 -or $events[0].Group -ne 'Physical'){throw 'Sneak failed'}
 $sw=[Diagnostics.Stopwatch]::StartNew()
 $cap=[LogCapture]::new([Drawing.Rectangle]::new(0,0,600,100),$sw,$true)
 Start-Sleep -Milliseconds 430
 $cap.Stop()
 try{
  if($cap.Count -lt 3 -or $cap.Error){throw "Queue failure $($cap.Error)"}
  "Buffered $($cap.Count) distinct frames while OCR blocked"
  $last=-1
  $num=$cap.Count
  Clear-Run
  $script:previous=@()
  while($cap.Count){$f=$cap.Next();Consume-Frame $f;if($f.Time -le $last){throw 'Order failed'};$last=$f.Time}
  if($events.Count -ne ($num+2)){throw "Expected $($num+2) scrolling hits. Read $($events.Damage)"}
  "Scrolling OCR passed: $($events.Count) unique hits"
 }finally{$cap.Dispose()}
 'Sneak, display, export, demo, mixed log and reset passed'
 Clear-Run
 $area.Text='First Quest'
 $script:previous=@()
 Add-Frame $real 0
 $script:known=@([pscustomobject]@{Name='Second Quest';Key='secondquest'})
 Observe-Title 'Unlisted'
 Observe-Title 'Second Quest'
 Observe-Title 'Second Quest'
 if($area.Text -ne 'First Quest'){throw 'Premature switch'}
 Observe-Title 'Second Quest'
 if($area.Text -ne 'Second Quest' -or $events.Count -ne 0 -or $history.Count -ne 1 -or !$clock.IsRunning){throw "Bad switch $($history.Count)"}
 Stop-Run
 $area.Text='First Quest'
 if($previousRun.Damage -ne 2314){throw 'Comparison failed'}
 $who.Text='Other'
 if($previousRun){throw 'Mixed character histories'}
 $script:previous=@()
 Add-Frame $real 1
 Add-Frame $sneak 15
 Measure-Run
 if($metrics.active -ne 10 -or $metrics.damage -ne 3319 -or $metrics.peak -ne (2314/3.0)){throw 'Metrics failed'}
 Measure-Run 40
 if($metrics.best -ne (3319/30.0) -or $fighting -ne 331.9 -or $overall -ne (3319/40.0)){throw 'DPS time windows failed'}
 $savedRun=Get-Content (Get-ChildItem -LiteralPath $root -Filter 'run-*.json')[0].FullName -Raw | ConvertFrom-Json
 if($savedRun.Damage -ne 2314 -or $savedRun.Quest -ne 'First Quest'){throw 'History persistence failed'}
 'Disk history, total, active and sustained DPS checks passed'
 Clear-Run
 $script:previous=@()
 $criticalSample=@('You attack Deadmonger Excavator. You','roll a 20 : you critical hit!', '(Combat): You roll to confirm a critical on','Deadmonger Excavator. You roll a 4 (+175): Critical','Hit!','(Combat): You hit Deadmonger Excavator for 816','points of lawful damage.')
 Add-Frame $criticalSample 1
 Add-Frame $criticalSample 2
 Show-Stats
 if($confirms -ne 1 -or $highest -ne 816 -or $crit -ne 0 -or $metrics.damage -ne 816 -or $hitCount -ne 1){throw 'Critical attribution failed'}
 if(@(Read-Hits @('You roll to confirm a critical on Ogre. You roll a 1 (+10): Failure!','You roll a 20 : you critical hit!')).Count){throw 'Failed confirmation counted'}
 Clear-Run
 $script:previous=@()
 $sequence=$criticalSample+@('You hit Deadmonger Excavator for 2,410 points of pierce damage.','You attack Deadmonger Excavator. You roll a 15 (+157): you hit!','You hit Deadmonger Excavator for 1,318 points of pierce damage.')
 Add-Frame $sequence 1
 Add-Frame $sequence[5..($sequence.Count-1)] 2
 Show-Stats
 if(!$inferred -or $crit -ne 2410 -or $events.Count -ne 4 -or $events[-1].Critical){throw 'Linked hit or overlap failed'}
 foreach($boundary in 'You attack Ogre.','You killed Deadmonger Excavator.','You hit Ogre for 10 points of pierce damage.'){
  $probe=@(Read-Hits ($criticalSample+@($boundary,$sequence[-1])))
  if($probe[-1].Critical){throw 'Stale confirmation'}
 }
 'Same target, overlap and attack boundary passed'
 'Confirmed attack, duplicate and failed roll tests passed'
 'Title switching, history, character comparison, combat and peak passed'
 $who.Text='Test Ranger'
 if((Parse-Hit 'Test Ranger hits Ogre for 33 fire damage.').Damage -ne 33 -or (Parse-Hit 'Another Ranger hits Ogre for 100 fire damage.')){throw 'Named player check failed'}
 $oldRoot=$root
 $script:root=Join-Path $oldRoot 'new'
 [void][IO.Directory]::CreateDirectory($root)
 $script:history=@()
 $imported=Import-History $oldRoot
 if(!$imported -or !$history.Count -or (Import-History $oldRoot) -ne 0){throw 'Import failed'}
 'Player selection and history import passed'
 Clear-Run
 $petName.Text='Copper Hound';$summonNames.Text='Ooze, Black Pudding'
 $script:previous=@()
 $mixed=@('(Combat): You hit Ogre for 100 points of pierce damage.','(Combat): Copper Hound hits Ogre for 100','points of pierce damage.','(Combat): Your Ooze hits Ogre for 45 points of acid damage.','Black Pudding deals 13 acid damage to Ogre.','Ogre hits Copper Hound for 54 damage.','Ooze hits you for 123 damage.')
 Add-Frame $mixed 2
 Add-Frame $mixed 3
 Measure-Run 10
 $breakdown.Text
 if($metrics.bySource.Player -ne 100 -or $metrics.bySource.Pet -ne 100 -or $metrics.bySource.Summon -ne 58 -or $events.Count -ne 4 -or $overall -ne 25.8){throw 'Source attribution failed'}
 'Companion attribution passed'
 $testCSV=Join-Path $root 'test.csv'
 Save-Run $testCSV
 $testRows=@(Import-Csv $testCSV)
 if($testRows[1].Actor -ne 'Copper Hound' -or $testRows[2].Source -ne 'Summon'){throw 'CSV attribution failed'}
 Clear-Run
 Start-Meter
 Stop-Run
 $who.Text='Second Ranger'
 if($petName.Text){throw 'Wrong pet on second character'}
 $who.Text='Test Ranger'
 if($petName.Text -ne 'Copper Hound' -or $summonNames.Text -ne 'Ooze, Black Pudding'){throw 'Saved names failed'}
 'Character switching and CSV source tests passed'
 $mantleSample=@('[Combat): Copper Hound hit Ogre for 64','30ints of slash damage.','(Combat): You hit Ogre for 203 points of fire damage.','You hit Ogre for 3 points of cold damage.','You hit Ogre for 257 points of pierce damage.','You hit Ogre for 5 points of acid damage.','Copper Hound hit Ogre for 10 points of slash damage.','You hit Troll for 300 points of poison damage.')
 foreach($flag in @($false,$true)){
  Clear-Run
  $mantle.Checked=$flag
  $script:previous=@()
  Add-Frame $mantleSample 1
  Add-Frame $mantleSample 2
  Measure-Run 10
  Save-Run $testCSV
  $n=@(Import-Csv $testCSV | Where-Object MantleCandidate -eq 'True').Count
  if($metrics.damage -ne 842 -or $metrics.bySource.Pet -ne 74 -or $metrics.mantle -ne (206*[int]$flag) -or $n -ne (2*[int]$flag)){throw 'Mantle estimate or export failed'}
 }
 $mantle.Checked=$false
 if($metrics.mantle -ne 0 -or $metrics.damage -ne 842){throw 'Toggle off failed'}
 $mantle.Checked=$true
 if($metrics.mantle -ne 206 -or $metrics.damage -ne 842){throw 'Toggle on failed'}
 if(![MeterSelection]::Check()){throw 'Selection drawing failed'}
 'Region drawing, reverse drag, small selection cancel and live toggle passed'
 'Shared mantle, target boundaries, combined totals and CSV flags passed'
 Clear-Run
 $script:previous=@()
 $mixedHP=@('(Combat): You heal 55 points of damage from','Greater Vigor.','(Combat): You repair 1,234 points of damage.','You heal 100 points of damage from','Reconstruct.','You heal 42 points of damage from Lesser','Death Aura.','You are healed for 50 points of negative energy damage.','You heal 80 points of damage from Negative Energy Burst.','You receive 350 points of negative energy damage.','Ogre hits you for 5 points of negative damage.','You hit Ogre for 115 points of negative energy damage.')
 Add-Frame $mixedHP 1
 Add-Frame $mixedHP 2
 Show-Stats
 $recoveryLabel.Text
 if($metrics.restored.Healing -ne 55 -or $metrics.restored.Repair -ne 1334 -or $metrics.restored.Negative -ne 172 -or $metrics.damage -ne 115 -or $highest -ne 115 -or $hitCount -ne 1){throw 'Recovery categories failed'}
 Save-Run $testCSV
 $csv=Import-Csv $testCSV
 if(($csv|Measure-Object Healing -Sum).Sum -ne 1561 -or ($csv|Measure-Object Damage -Sum).Sum -ne 115 -or $csv[2].RecoveryType -ne 'Repair'){throw 'Recovery export failed'}
 Archive-Run 'Recovery check'
 if($history[0].Recovery.Negative -ne 172){throw 'Recovery history failed'}
 Clear-Run
 if($metrics.hpTotal){throw 'Recovery reset failed'}
 'Recovery categories, damage isolation, history, export and reset passed'
 $casts=@('(Combat): Spell Crit! Your Cantrip: Disrupt Living has','greater effect!','(Combat): You hit Cathode for 11,454 points of','negative damage.','Combat): Spell Crit! Your Cantrip: Disrupt Living has','Combat): You hit Cathode for 4,775 points of','damage.','(Combat): Spell Crit! Your Eldritch Cone has greater','effect!','(Combat): You hit Juggernaut Servitor for 3,282','points of negative damage.')
 $script:previous=@()
 Add-Frame $casts 1
 Add-Frame $casts 2
 Show-Stats
 $summary.Text
 if($crit -ne 11454 -or $metrics.spellCount -ne 3 -or $metrics.spellDamage -ne 19511 -or $metrics.damage -ne 19511 -or $metrics.hpTotal -ne 0 -or $confirms){throw 'Spell totals failed'}
 Save-Run $testCSV
 $log=Import-Csv $testCSV
 if($log[0].Spell -ne 'Cantrip: Disrupt Living' -or $log[2].Spell -ne 'Eldritch Cone'){throw 'Spell export failed'}
 $probe=@(Read-Hits @('Spell Crit! Your Greater Vigor has greater effect!', 'You heal 55 points of damage from Greater Vigor.', 'You hit Ogre for 400 points of fire damage.','Spell Crit! Your Fireball has greater effect!', '(Combat): You gain 3 spell points.', 'You hit Ogre for 77 points of fire damage.'))
 if($probe.Count -ne 3 -or !$probe[0].Critical -or $probe[1].Critical -or $probe[2].Critical){throw 'Spell boundaries failed'}
 Archive-Run 'Spell check'
 if($history[0].SpellCritDamage -ne 19511 -or $history[0].TopSpellCrit -ne 11454 -or $spellBar.Text -notmatch 'Spell crits 3'){throw 'Spell history or display failed'}
 'Spell crit, recovery exclusion, repeat frames, history, display and CSV passed'
 $legacy=Join-Path $root 'legacy'
 [void][IO.Directory]::CreateDirectory($legacy)
 foreach($id in 1,2){
  $item=[pscustomobject]@{Character="Ranger $id";Quest='Test: A/B';Date='2026-01-01 12:00';QuestDPS=75}
  $item|ConvertTo-Json|Set-Content (Join-Path $legacy "run-20260101-120000-000000$id.json")
 }
 $opts=@(Read-HistoryFiles $legacy)
 $chosen=@($opts|Where-Object {$_.Data.Character -eq 'Ranger 2'})
 if($chosen.Count -ne 1 -or (Import-History $legacy $chosen) -ne 1 -or (Import-History $legacy $chosen) -ne 0){throw 'Selective import failed'}
 if(!(Test-Path (Join-Path $root 'run-Ranger 2 - Test_ A_B - 20260101-120000-0000002.json')) -or ($history.Character -contains 'Ranger 1')){throw 'Filename or filter failed'}
 if(!(Get-ChildItem -LiteralPath $root -Filter 'run-Test Ranger - *.json')){throw 'Named save missing'}
 'Named saves, legacy selection, invalid filename characters and duplicate checks passed'
 Clear-Run
 $script:previous=@()
 $spellTestFrame=@('(Combat): You hit Gallows Speaker for 13,951 points','of negative damage.')
 $frame=@('(Combat): Spell Crit! Your Gloomspear has greater','effect!',"(Combat): Your thirst for blood effect",'has been removed from you.','(Combat): You are hit by your thirst for blood.','(Combat): You smell blood... Blood! BLOOD','BLOOD! GIVE ME BLOOD!','+10 Melee Power','+5 Damage','(Effects): You receive a penalty from THIRST FOR','BLOOD.','(Effects): Penalty modifier to Armor Class:','-4')+$spellTestFrame
 Add-Frame $frame 1
 Add-Frame $frame 1.2
 Add-Frame $spellTestFrame 1.5
 Show-Stats
 if($events.Count -ne 1 -or $metrics.spellCount -ne 1 -or $metrics.spellTop -ne 13951 -or $events[0].Spell -ne 'Gloomspear'){throw 'Interrupted spell failed'}
 Clear-Run
 $script:previous=@()
 Add-Frame $spellTestFrame 1
 Show-Stats
 Add-Frame $frame 1.5
 Show-Stats
 if($events.Count -ne 1 -or $metrics.spellDamage -ne 13951 -or $crit -ne 13951){throw 'Late OCR failed'}
 'Gloomspear, status messages, repeated frames and late OCR passed'
 if($stats.Text -notmatch 'Top crit\s+~13.951 \(spell\)'){throw "Top crit label failure $($stats.Text)"}
 Archive-Run 'Label check'
 if($history[0].TopCrit -ne 13951 -or $history[0].TopSpellName -ne 'Gloomspear'){throw 'Top crit save failed'}
 $events[0].Critical=$false
 Reset-Metrics
 Show-Stats
 if($crit -ne 13951){throw 'Spell maximum ignored'}
 Add-Frame @('You critically hit Ogre for 15000 points of slash damage.') 3
 Show-Stats
 if($crit -ne 15000 -or $metrics.spellTop -ne 13951 -or $stats.Text -match '\(spell\)'){throw 'Mixed maximum failed'}
 Clear-Run
 if($crit -or $stats.Text -notmatch 'Top crit\s+--'){throw 'Label reset failed'}
 'Top crit text, spell maximum, mixed hits, saved history and reset passed'
 $banner=@('(Combat): Spell Crit! Your Eldritch Cone has greater','effect!')
 $bigHit=@('(Combat): You hit Cathode for 12,791 points of negative damage.')
 foreach($mode in 'linked','unmarked','expired','healed','interrupted'){
  Clear-Run
  $script:previous=@()
  if($mode -ne 'unmarked'){Add-Frame $banner 1;Add-Frame $banner 1.1}
  if($mode -eq 'healed'){Add-Frame @('You heal 44 points of damage from Cure Light Wounds.') 1.1}
  if($mode -eq 'interrupted'){Add-Frame @('You attack Ogre.') 1.1}
  $at=if($mode -eq 'expired'){3.0}else{1.3}
  Add-Frame $bigHit $at
  Add-Frame $bigHit ($at+0.1)
  Show-Stats
  if($metrics.damage -ne 12791 -or $highest -ne 12791 -or (($crit -eq 12791) -ne ($mode -eq 'linked'))){throw "Boundary failure $mode"}
  if($mode -eq 'linked'){
   Archive-Run 'Boundary test'
   if($history[0].HighestHitSpell -ne 'Eldritch Cone' -or !$history[0].HighestHitMessage){throw 'Missing evidence'}
  }
 }
 'Cross-frame, ordinary hit, timeout, recovery, interruption and evidence passed'
 $roll=@('(Combat): You roIl to confirrn a critlcal on','Ogre. You roll a 14 (+175); CriticaI','Hit!')
 $proc='(Combat): You hit Ogre for 325 points of fire damage.'
 $sneak='(Combat): You sneak attack Ogre for 20,568 points of slash damage.'
 foreach($case in 'split','same','expired','wrong','new','failed','repeated','pause','unmarked'){
  Clear-Run
  $script:previous=@()
  if($case -eq 'same'){Add-Frame ($roll+@($proc,$sneak)) 1}
  else{
   if($case -eq 'failed'){Add-Frame @('You roll to confirm a critical on Ogre. You roll a 1 (+2): Failure!') 1}
   elseif($case -ne 'unmarked'){Add-Frame $roll 1}
   if($case -eq 'wrong'){Add-Frame @('You hit Elf for 10 points of slash damage.') 1.1}
   if($case -eq 'new'){Add-Frame @('You attack Ogre.') 1.1}
   if($case -eq 'pause'){Stop-Run;$script:previous=@()}
   Add-Frame @($proc) 1.2
   $when=if($case -eq 'expired'){2.5}else{1.4}
   Add-Frame @($proc,$sneak) $when
   if($case -eq 'repeated'){Add-Frame @($proc,$sneak) 1.6}
  }
  Show-Stats
  $expected=$case -in 'same','split','repeated'
  if(($crit -eq 20568) -ne $expected -or $metrics.weaponCount -ne [int]$expected){throw "Attribution failed $case $($stats.Text)"}
  if($case -eq 'wrong' -and ($metrics.rolls-$metrics.linked) -ne 1){throw 'Unmatched failed'}
  if($case -eq 'split'){
   $summary.Text
   Save-Run $testCSV
   $saved=Import-Csv $testCSV
   if($saved.Count -ne 3 -or $saved[0].MatchedDamage -ne 20568 -or !$saved[-1].WeaponRoll -or $metrics.damage -ne 20893){throw 'Weapon CSV failed'}
   Archive-Run 'Weapon test'
   if($history[0].TopWeaponCrit -ne 20568 -or $history[0].UnmatchedRolls -ne 0){throw 'History failed'}
  }
 }
 Clear-Run
 $script:previous=@()
 Add-Frame @($roll[0]) 1
 Add-Frame @($roll[1],$roll[2],$proc,$sneak) 1.15
 Show-Stats
 if($crit -ne 20568 -or $metrics.rolls -ne 1){throw 'Fragment recovery failed'}
 'Weapon split, fragment recovery, wrapped OCR, sneak, boundaries, timeout, CSV and history passed'
 if((Match-Quest 'On die Trail of die...') -or (Match-Quest 'Perpetual Bond SOIdent') -ne 'The Devils to Pay' -or (Match-Quest 'Hall of die Arcane') -ne 'Party 101' -or (Match-Quest 'On the Trail of the Manuscrlpt') -ne 'Paper Trail'){throw 'Alias test failed'}
 "Quest matching passed. $($catalog.Count) lookup keys."
 Clear-Run
 $script:previous=@()
 $mix=@("Spell Crit' Your Death Aura has greater",'effect!','You heal 498 points of damage from','Death Aura.','Spell Crit! Your Repair Light Damage has greater effect!','You heal 93 points of damage from Repair Light Damage.','Spell Crit! Your Greater Vigor has greater effect!','You heal 55 points of damage from Greater Vigor.','Spell Critt Your Eldritch Chain has greater','effect!','You hit Decorative Weapons for 11,248 points of negative damage.')
 Add-Frame $mix 1
 Add-Frame $mix 1.1
 Show-Stats
 $hpCritBar.Text
 if($metrics.hpCrit.Negative -ne 498 -or $metrics.hpCrit.Repair -ne 93 -or $metrics.hpCrit.Healing -ne 55 -or $metrics.hpTotal -ne 646 -or $metrics.spellDamage -ne 11248 -or $metrics.spellCount -ne 1 -or $metrics.damage -ne 11248){throw 'Mixed recovery failure'}
 Save-Run $testCSV
 $rows16=Import-Csv $testCSV
 if($rows16.Count -ne 4 -or !$rows16[0].SpellNotice -or $rows16[0].Damage -ne 0){throw 'Recovery CSV failure'}
 Clear-Run
 $script:previous=@()
 Add-Frame @('Spell Crit! Your Death Aura has greater effect!') 1
 Add-Frame @('You heal 498 points of damage from Death Aura.') 1.1
 Show-Stats
 if($metrics.hpBest -ne 498 -or $crit -ne 0 -or $metrics.spellCount){throw 'Cross-frame recovery failed'}
 'Recovery and offensive crit isolation passed'
 Clear-Run
 $script:previous=@()
 $later=@('You hit Ogre for 3109 points of cold damage.','You hit Ogre for 25 points of fire damage.')
 Add-Frame $later 1
 Add-Frame (@('Spell Crit! Your Cantrip: Ray of Frost has greater effect!')+$later) 1.2
 Show-Stats
 if($crit -ne 3109 -or $events.Count -ne 2 -or $metrics.damage -ne 3134){throw 'Late multi-hit matching failed'}
 'Multi-hit late banner and damage preservation passed'
 Clear-Run
 $script:previous=@()
 $melee=@('You hit Carrion Crawler for 7,303 points of pierce damage.','(Combat): You sneak attack Carrion Crawler for 406','points of pierce damage.','You sneak attack Ruins Spider for 142 points of pierce damage.')
 Add-Frame $melee 1
 Add-Frame $melee 1.1
 Show-Stats
 if($metrics.damage -ne 7851 -or $metrics.sneakTotal -ne 548 -or $metrics.sneakHits -ne 2 -or $metrics.sneakBest -ne 406 -or $metrics.sneakCrits){throw 'Sneak totals failed'}
 Save-Run $testCSV
 if(@(Import-Csv $testCSV|Where-Object SneakAttack -eq True).Count -ne 2){throw 'Sneak CSV failed'}
 Archive-Run 'Melee'
 if($history[0].SneakAttackDamage -ne 548){throw 'Sneak save failed'}
 Clear-Run
 $script:previous=@()
 Add-Frame @('You roll to confirm a critical on Green Abish. Intruder. You roll a 17 (+107): Critical Hit!','You hit Green Abishai Intruder for 4,805 points of pierce damage.') 1
 Add-Frame @('You roll to confirm a critical on Ruins Air Elemental. You roll a 6 (+102): Critical Hit!','You hit Ruins Air Elemental for 457 points c pierce damage.') 3
 Show-Stats
 if($metrics.linked -ne 2 -or $metrics.weaponTotal -ne 5262 -or $metrics.sneakTotal){throw 'OCR repair failed'}
 Clear-Run
 $script:previous=@()
 $who.Text='Eilvon';$petName.Text='Skeletal Knight';Update-Names
 $pack=@("(Combat): Skeletal Knight were healed by Eilvon's","death aura for 246 points.","(Combat): Ally was healed by Eilvon's Heal for 1,200 points.","(Combat): Other was healed by Fred's Heal for 888 points.")
 Add-Frame $pack 1
 Add-Frame $pack 1.1
 Show-Stats
 if($metrics.given -ne 1446 -or $metrics.outKinds.Pet -ne 246 -or $metrics.hpTotal -or $metrics.damage -or $events.Count -ne 2){throw "Outgoing failed $($metrics.given) $($metrics.outKinds.Pet) $($events.Count)"}
 Add-Frame @('You roll to confirm a critical on Deadmonger Digger. You roll a 17 (+113): Critical Hit!','You hit Deadmonger Digger for 601 points of poison damage.','You hit Deadmonger Digger for 1 point of slash damage.','You hit Deadmonger Digger for 42 points o damage.','You hit Deadmonger Digger for 6 points of constitution damage.','You hit Deadmonger Digger for 1,481 point of pierce damage.') 2
 Show-Stats
 if($metrics.weaponTotal -ne 1481 -or $metrics.low -ne 1){throw "Weapon check $($metrics.weaponTotal)"}
 Save-Run $testCSV
 if((Import-Csv $testCSV)[0].OutgoingHP -ne 246){throw 'CSV'}
 Archive-Run 'Outgoing'
 if($history[0].HealingByRecipient.Ally -ne 1200){throw 'History'}
 'Outgoing, duplicate, history, CSV, melee attribution passed'
 Clear-Run
 $script:previous=@()
 $late=@('You roll to confirm a critical on Ogre. You roll a 1B (+48): Critical Hit!','You hit Ogre for 66 points of acid damage.')
 Add-Frame $late 15.251
 Add-Frame ($late+@('You are affected by your relentless fury.','You hit Ogre for 864 points of slash damage.')) 23.798
 Show-Stats
 if($metrics.weaponTotal -ne 864 -or $metrics.damage -ne 930 -or $metrics.low -ne 1){throw 'Late visible match failed'}
 Clear-Run
 $script:previous=@()
 Add-Frame $late 15
 Add-Frame ($late+@('You attack Ogre. You roll a 13 (+40): You hit!','You hit Ogre for 864 points of slash damage.')) 23
 Show-Stats
 if($metrics.weaponTotal){throw 'New attack boundary failed'}
 $cache=[MaskCache]::new()
 $bm=[Drawing.Bitmap]::new(120,80)
 $gfx=[Drawing.Graphics]::FromImage($bm)
 try{
  $gfx.Clear([Drawing.Color]::Black);$cache.Push($bm,0,$false);$cache.Push($bm,0.1,$false)
  $gfx.FillRectangle([Drawing.Brushes]::White,0,0,4,5);$cache.Push($bm,1,$false)
  if($cache.Count -ne 1 -or $cache.Between(0,2).Length -ne 1){throw 'Cache filter failed'}
  $gfx.Clear([Drawing.Color]::White);$cache.Push($bm,([MaskCache]::Seconds+1.5),$false)
  if($cache.Dropped -ne 1 -or $cache.Count -ne 1){throw 'Cache eviction failed'}
 }finally{$gfx.Dispose();$bm.Dispose()}
 'Delayed confirmation, attack boundary, duplicate filter and cache eviction passed'
 Clear-Run
 $script:previous=@()
 $aura='Spell Crit! Your Death Aura has greater effect!'
 Add-Frame @($aura,'You hit Training Dummy for 123 points of negative damage.',$aura,'You heal 321 points of damage from Death Aura.',$aura,'You hit Training Dummy for 20 points of slash damage.') 1
 Add-Frame @('You roll to confirm a critical on Training Dummy. You roll a 16 (+50): Critical hit resisted!','You hit Training Dummy for 300 points of poison damage.') 2
 Show-Stats
 if($metrics.damage -ne 443 -or $metrics.spellDamage -ne 123 -or $metrics.hpCrit.Negative -ne 321 -or $metrics.resisted -ne 1 -or $metrics.rolls -or $metrics.sourcePct.Player -ne 100){throw 'Dual-purpose, resisted or percentages failed'}
 Archive-Run 'Dual purpose test'
 if($history[0].ResistedRolls -ne 1 -or $history[0].DamageByType.negative -ne 123 -or !$history[0].TypePercent.poison){throw 'History breakdown failed'}
 Clear-Run
 $script:previous=@()
 $seq=@('You hit Training Dummy for 88 points of fire damage.','You hit Training Dummy for 201 points of cold damage.','You hit Training Dummy for 143 points of slash damage.')
 Add-Frame $seq 1
 Add-Frame @($seq[0],$seq[2],'You hit Training Dummy for 62 points of fire damage.') 1.1
 Show-Stats
 if($metrics.damage -ne 494 -or $suppressed -ne 2 -or $repairs -ne 1){throw "Sequence repair failed $suppressed $repairs"}
 if((Same-Target 'short' 'shart') -or (Same-Target 'trainingdummy1' 'trainingdummy2') -or !(Same-Target 'trainingdummy' 'trainlngdummy')){throw 'Target check failed'}
 '4.20 aura, resisted crit, damage shares, history, sequence and target tests passed'
 Clear-Run
 $script:previous=@()
 Add-Frame @('Your Lightning Strike hits Ogre for 42 damage.','Spell Crit! Your Shard Storm has greater effect!','You hit Ogre for 444 points of poison damage.') 1
 Add-Frame @('You hit Ogre for 321 points of') 2
 Add-Frame @('pierce damage.') 2.15
 Show-Stats
 if($metrics.knownDamage['Lightning Strike'] -ne 42 -or $metrics.spells['Shard Storm'].Best -ne 444 -or $metrics.damage -ne 807){throw 'Ability or wrapped test failed'}
 Set-Layout ([Drawing.Rectangle]::new(0,0,1920,1080))
 if($region.Height -ne 486 -or (Resolve-Hud '' '' '' 'Morgrave University - Upp...') -or (Resolve-Hud 'PARTY 101' 'Hall of die Arcane' 'Talk to Holtz' '') -ne 'Party 101' -or (Resolve-Hud 'Land of Lamordia' 'Lamordia' 'Slayer: The Land of Lamordia (Epic)' '') -ne 'Land of Lamordia'){throw 'Layout detection failed'}
 Clear-Run
 $script:previous=@()
 Add-Frame @('You roll to confirm a critical on Ogre. You roll a 15 (+125): Critical Hit!','You hit Ogre for 830 points of slash damage.','You hit Ogre for 6,178 points of slash damage.','You attack Ogre. You roll a 12 (+30): you hit!','You hit Ogre for 200 points of slash damage.') 1
 Show-Stats
 if($metrics.damage -ne 7208 -or $events[1].Confidence -ne 'Ambiguous' -or $events[0].PhysicalCandidates -ne '830 + 6178' -or $events[3].AttackId){throw "4.22 sequence: $($metrics.damage) $($events[1].Confidence) $($events[0].PhysicalCandidates) $($events[3].AttackId)"}
 '4.22 multi-hit sequence passed'
 '4.21 named ability, spell breakdown, partial row and HUD tests passed'
 $script:region=[Drawing.Rectangle]::new(0,0,370,480)
 $script:floatPoint=[Drawing.Point]::new(10,10)
 Paint-Meter;Fit-Meter
 if(!$floatMeter.Visible -or $floatMeter.Bounds.IntersectsWith($region) -or $floatMeter.Rows.Length -ne 7){throw 'Placement failed'}
 $script:floatMode=$true
 Float-Action 5
 if(!$floatMeter.Locked){throw 'Lock failed'}
 Float-Action 5
 Float-Action 1
 if($floatMeter.Visible){throw 'Hide failed'}
 Float-Action 1
 $floatFields[0].PerformClick()
 if($floatMeter.Rows.Length -ne 6){throw 'Field failed'}
 $alphaMenu.DropDownItems[1].PerformClick()
 if($floatMeter.Opacity -ne .6){throw 'Opacity failed'}
 Float-Action 2
 if(!$form.Visible -or $floatMeter.Visible){throw 'Restore failed'}
 '4.23 placement, lock, visibility, fields, opacity and dashboard passed'
 Clear-Run
 $script:frame=@()
 $who.Text='Overlay Tester';$area.Text='Practice'
 $heading.PerformClick()
 if(!$clock.IsRunning -or !$form.Visible -or $form.WindowState -ne 'Minimized' -or !$trayMeter.Visible){throw "Overlay start failed: $($state.Text)"}
 Float-Action 3
 if($clock.IsRunning -or !$floatMode){throw 'Pause failed'}
 Float-Action 3
 if(!$clock.IsRunning){throw "Resume failed: $($state.Text)"}
 Float-Action 2
 if(!$form.Visible -or $trayMeter.Visible){throw 'Return failed'}
 Stop-Run
 '4.23 minimized dashboard start, tray, pause and resume passed'
 $oldRaid=[MaskCache]::Raid
 [MaskCache]::Raid=$true
 $probe=[MaskCache]::new();$probe.Live=$true
 $bm=[Drawing.Bitmap]::new(340,440);$gfx=[Drawing.Graphics]::FromImage($bm)
 try{
  foreach($n in 0..4){
   $gfx.Clear([Drawing.Color]::Black)
   foreach($y in 0..21){$gfx.DrawString("You hit Ogre for $(1357+($n+$y)*83) points of damage.",$form.Font,[Drawing.Brushes]::White,4,($y*20))}
   $probe.Push($bm,($n*.04),$false)
   if(!$n){$null=$probe.Take()}
  }
  $limit=$probe.Pace(1.0,60)
  if($limit -ge 60){throw 'Adaptive rate did not slow down'}
  $lastFrame=$probe.Take()
  if(!$probe.Merged -or !$probe.Scrolls -or !$lastFrame.Trim){throw "Scroll test $($probe.Merged) / $($probe.Scrolls)"}
  while($probe.Count){$null=$probe.Take()}
  $newLimit=$probe.Pace(1.6,60)
  if($newLimit -le $limit -or $probe.Delays.Count -ne 1){throw 'Rate recovery or lag timing failed'}
  "4.24 scroll, merge, lag log, adaptive rate passed: 60 to $limit to $newLimit"
 }finally{$gfx.Dispose();$bm.Dispose();[MaskCache]::Raid=$oldRaid}
 Clear-Run
 foreach($cycle in 1,2){
  $clock.Start()
  $script:capture=[LogCapture]::new([Drawing.Rectangle]::new(0,0,359,486),$clock,$true,30.0)
  Start-Sleep -Milliseconds 1250
  Stop-Run
  if($runtimeSec -le 0 -or $samples -le 0 -or ($samples/$runtimeSec) -gt 32){throw 'Worker time measurement failed'}
  "Cycle $cycle cumulative $samples samples in $([Math]::Round($runtimeSec,2))s / $([Math]::Round($samples/$runtimeSec,2)) FPS"
 }
 Clear-Run
 if($runtimeSec -or $samples){throw 'Capture time reset failed'}
 $bm=[Drawing.Bitmap]::new(120,80)
 $gfx=[Drawing.Graphics]::FromImage($bm)
 try{
 foreach($policy in '4.24','4.24.1'){
  $q=[MaskCache]::new();$q.Live=$true
  $next=0.0;$readAt=0.0;$checkAt=0.0;$target=30;$worst=0.0
  for($i=0;$i -lt 1800;$i++){
   $t=$i/100.0
   if($t -ge $readAt){$null=$q.Take();$readAt=$t+0.20}
   if($t -lt $next){continue}
   $gfx.Clear($(if($q.Sampled%2){[Drawing.Color]::White}else{[Drawing.Color]::Black}))
   $q.Push($bm,$t,$false)
   $age=$q.Age($t);$worst=[Math]::Max($age,$worst)
   if($policy -eq '4.24'){
    if($t -ge $checkAt){
     $checkAt=$t+.4
     if($age -gt .75){$target=[math]::Max(10,[int][Math]::Floor($target*2/3))}
     elseif($age -lt .15){$target=[math]::Min(30,($target+3))}
    }
   }else{$target=$q.Pace($t,30)}
   $next=$t+1.0/$target
  }
  "$policy synthetic 5 reads/s: peak queue $($q.Peak), max lag $worst, sampled $($q.Sampled)"
  if($policy -eq '4.24.1' -and $worst -gt 1.5){throw 'Excess delay'}
 }
 }finally{$gfx.Dispose();$bm.Dispose()}
 $probeBox=[QuestPanel]::Client($form.Handle)
 if($probeBox.Size -ne $form.ClientSize){throw "Client coordinates failed: $probeBox"}
 if((Resolve-Hud 'Party 101' 'Hall of the Arcane Arts' 'Slayer: The Land of Lamordia (Epic)' '') -ne 'Party 101'){throw 'Heading priority failed'}
 '4.25 client bounds and heading priority passed'
 Clear-Run
 $script:previous=@()
 $failLine='You roll to see if your Death Aura fails because of your bulky equipment. You roll a 23 : arcane spell failure!'
 Add-Frame @($failLine,'You hit Orc for Il points of negative damage.') 1
 Add-Frame @($failLine,'You hit Orc for Il points of negative damage.') 5
 Add-Frame @('You were incapacitated by Orc.') 6
 Add-Frame @('You were killed by Orc.') 7
 Add-Frame @('You hit Orc for 3 points of fire damage.') 8
 Add-Frame @('You were resurrected.') 9
 Add-Frame @('You heal 152 points of damage from Lesser Death Aura.','You hit Orc for 10 points of negative damage.') 10
 Update-Uptime 12
 if($incidents.Count -ne 4 -or $upSeconds -ne 7 -or !$events[-1].AuraWindow -or $events[0].Damage -ne 11){throw "Status check $($incidents.Count) / $upSeconds / $($events[0].Damage)"}
 Save-Run $testCSV
 if(@(Import-Csv $testCSV|Where-Object Group -eq 'Status').Count -ne 4){throw 'Status export'}
 $script:floatPoint=[Drawing.Point]::new(171,237)
 Save-OverlayPrefs
 $floatMeter.Opacity=.9;$script:floatPoint=[Drawing.Point]::Empty
 Load-OverlayPrefs
 if($floatPoint.X -ne 171 -or $floatMeter.Opacity -ne .6 -or $floatFields[0].Checked){throw 'Overlay restore'}
 '4.26 status, uptime, small hits, aura pairing, export and overlay preferences passed'
 Clear-Run
 $script:previous=@()
 $banner='You roll to see how effective your turn undead: paladin is. You roll a 7 : you hit foes up to 37 hit dice. You roll for turning damage. You roll a 3 : 49 total hit dice of enemies can be turned.'
 $hitText='You hit Skeleton Archer with Destroy Undead.'
 $killText='You killed Skeleton Archer.'
 Add-Frame @($banner,$hitText,$hitText,$killText) 1
 Add-Frame @($banner,$hitText,$hitText,$killText,$killText,'You killed Orc.') 2
 Add-Frame @($banner,$hitText,$hitText,$killText,$killText) 45
 Add-Frame @($banner.Replace('a 7','a 8'),'You killed Orc.') 50
 Show-Stats
 if($divine.Uses -ne 2 -or $divine.Destroyed -ne 2 -or $divine.Unknown -ne 1 -or $metrics.damage){throw 'Turn counting'}
 Archive-Run 'Turn-only run'
 if($history[0].Divine.Destroyed -ne 2 -or $history[0].TurnUndead.Count -ne 2){throw 'Turn history'}
 Save-Run $testCSV
 if(@(Import-Csv $testCSV|Where-Object Group -eq Divine).Count -ne 2){throw 'Turn CSV'}
 Add-Frame @('Spell Crit! Your Close Wounds has greater effect!','You hit Skeleton Archer for 329 points of pos damage.','You heal 266 points of damage from Close Wounds.','You hit Skeleton Warrior for 128 points of pc damage.') 51
 Show-Stats
 if($metrics.damage -ne 457 -or $metrics.types.positive -ne 457 -or $metrics.restored.Healing -ne 266 -or $metrics.posCrit -ne 1){throw 'Positive separation'}
 $floatFields[17].Checked=$true;Paint-Meter
 if($floatMeter.Rows -notcontains ('Kills per turn|'+('{0:N2}' -f 1))){throw 'Turn overlay'}
 Clear-Run
 if($turns.Count -or $divine.Destroyed){throw 'Turn reset'}
 '4.27 turn history, repeated targets, unknown outcome, overlay, positive energy and CSV passed'
 Clear-Run
 $script:previous=@()
 $shortCast='You roll a IO : you hit foes up to 38 hit dice. You roll for turning damage, You roll a II : 57 hit dice of enemies can be turned.'
 $cow='You hlt Skeleton Archer with Cower Undead.'
 Add-Frame @($shortCast,$cow,$cow,'You hit Skeleton Archer with Shadow Upon You.') 1
 Add-Frame @($shortCast,$cow,$cow,'You hit Skeleton Archer with Shadow Upon You.') 2
 if(!$clipWarnings -or $divine.Cowered -ne 2 -or $divine.Uses -ne 1 -or $divine.Capacity -ne 57 -or $turns[0].EffectivenessRoll -ne 10 -or $turns[0].TurningRoll -ne 11){throw 'Cower or clipping detection failed'}
 Add-Frame @($banner,$hitText,$cow,$killText) 4
 Add-Frame @($banner.Replace('a 7','a 1'),'You hit Skeleton Archer with Shadow Upon You.') 6
 Show-Stats
 if($divine.Uses -ne 3 -or $divine.Successful -ne 2 -or $divine.Destroyed -ne 1 -or $divine.Cowered -ne 3 -or $divine.Unknown -ne 1 -or $divine.Affected -ne 4 -or $turns[1].Outcome -ne 'Mixed' -or $metrics.damage){throw 'Mixed and unknown turn outcomes'}
 $floatFields[25].Checked=$true;Paint-Meter
 if($floatMeter.Rows -notcontains 'Undead cowered|3'){throw 'Cower overlay'}
 Archive-Run 'Mixed turn test'
 if($history[0].Divine.CowerEnemies.'Skeleton Archer' -ne 3 -or $history[0].TurnUndead[1].Affected -ne 2){throw 'Cower history'}
 Save-Run $testCSV
 if((Import-Csv $testCSV)[0].Cowered -ne 2){throw 'Cower export'}
 Clear-Run
 if($clipWarnings -or $divine.Cowered){throw 'Reset divine warnings'}
 Set-Layout ([Drawing.Rectangle]::new(0,0,1920,1080))
 if($region.Width -ne 395){throw 'Layout width'}
 foreach($word in 'fi','slas','posii','goc','lig'){
  $result=Parse-Hit "You hit Orc for 50 points of $word damage."
  if($result.Type -notin 'fire','slash','positive','good','light'){throw "Truncated type $word"}
 }
 '4.28 cower, mixed turns, unconfirmed, clipped rolls, overlay, CSV, history and damage types passed'
 Clear-Run
 $script:previous=@()
 $pair=@('(Combat) :','Spell Crit! Your Close Wounds has greater effect!','(Combat) :','You hit Skeleton Archer for 155 points of positive damage.')
 Add-Frame $pair 1
 Add-Frame ($pair+$pair) 2
 Add-Frame ($pair+$pair) 2.1
 if($events.Count -ne 2 -or !$events[0].Critical -or !$events[1].Critical -or $recoveredCrits -ne 2){throw "Split critical sequence failed $($events.Count) / $recoveredCrits"}
 Clear-Run
 $script:previous=@()
 $batch=@(123,43,71,44|ForEach-Object {"(Combat): You hit Skeleton Archer for $_ points of sla"})
 Add-Frame $batch 1
 Add-Frame $batch[1..2] 1.2
 if($events.Count -ne 4 -or $duplicateCandidates -ne 2){throw "Interior crop failed $($events.Count) / $duplicateCandidates"}
 $fixture=Join-Path $root 'test folder\ffmpeg.exe'
 [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($fixture))
 [IO.File]::WriteAllText($fixture,'path test only')
 FF-Remember $fixture
 if((FF-Resolve) -ne $fixture){throw 'Saved FFmpeg lookup failed'}
 [IO.File]::Delete($fixture)
 if((FF-Resolve) -eq $fixture){throw 'Stale FFmpeg lookup failed'}
 '4.29 split crits, repeated hits, clipped damage, duplicate suppression and FFmpeg settings passed'
 Clear-Run
 $who.Text='Diagnostic Tester';$script:region=[Drawing.Rectangle]::new(0,0,395,486)
 if($script:diagnostics -or (New-Recording)){throw 'Diagnostic recorder should default to off'}
 $script:diagnostics=$true
 $prevPath=''
 foreach($segment in 1,2){
  $clock.Start()
  $rec=New-Recording
  if(!$rec -or $rec.Path -eq $prevPath){throw 'Recorder path collision'}
  $prevPath=$rec.Path
  $script:capture=[LogCapture]::new($region,$clock,$true,30.0,$rec)
  Start-Sleep -Milliseconds 400
  Stop-Run
  if($rec.Error -or $rec.Skipped -or $rec.Written -lt 1){throw 'Failed live diagnostic segment'}
  $testReader=[DiagnosticReader]::new($rec.Path)
  try{
   $count=0
   while($mask=$testReader.Read()){
    if($mask.W -ne 395 -or $mask.H -ne 486 -or !$testReader.Major){throw 'Bad mask metadata'}
    $count++
   }
   if($count -ne $rec.Written -or $testReader.Duration -lt .3){throw 'Recording duration or frame count mismatch'}
  }finally{$testReader.Dispose()}
 }
 if($diagRuns.Count -ne 2){throw 'Missing segment names'}
 $data=[IO.File]::ReadAllBytes($prevPath)
 $broken=Join-Path $root 'broken.dcm'
 [IO.File]::WriteAllBytes($broken,$data[0..25])
 $bad=$false
 try{$reader=[DiagnosticReader]::new($broken);try{$null=$reader.Read()}finally{$reader.Dispose()}}catch{$bad=$true}
 if(!$bad){throw 'Truncated recording accepted'}
 [IO.File]::WriteAllBytes($broken,[byte[]]@(1,2,3,4))
 $bad=$false
 try{$reader=[DiagnosticReader]::new($broken);$reader.Dispose()}catch{$bad=$true}
 if(!$bad){throw 'Wrong file type accepted'}
 $script:diagnostics=$false
 Clear-Run
 if($diagRuns.Count){throw 'Stale diagnostic references'}
 '4.30 opt-in, pause/resume, timestamps, recording validation and reset passed'
 $script:region=[Drawing.Rectangle]::new(10,10,315,390)
 $script:frame=@();$who.Text='Overlay Tester';$area.Text='Practice'
 Clear-Run
 foreach($cycle in 1..3){
  $heading.PerformClick()
  $hideItem.PerformClick()
  if(!$floatMode -or !$form.Visible -or $form.WindowState -ne 'Minimized' -or $floatMeter.Visible -or !$clock.IsRunning -or !$trayMeter.Visible){throw 'Lost taskbar or tray'}
  $hideItem.PerformClick()
  if(!$floatMeter.Visible){throw 'Show overlay failed'}
  $hideItem.PerformClick()
  if($cycle -eq 1){$openItem.PerformClick()}
  elseif($cycle -eq 2){$form.WindowState='Normal';[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 260;[Windows.Forms.Application]::DoEvents()}
  else{$floatMeter.Pending=2;Start-Sleep -Milliseconds 260;[Windows.Forms.Application]::DoEvents()}
  if(!$form.Visible -or $form.WindowState -ne 'Normal' -or $floatMode -or $floatMeter.Visible -or $trayMeter.Visible -or $form.IsDisposed){throw "Dashboard recovery failed $cycle"}
 }
 Stop-Run
 '4.30.4 repeated hide, show, menu, taskbar and shortcut restore passed'
 $testPref=Join-Path $root 'prefdata-folder.txt'
 $chosen=Join-Path $root 'Test [data] folder'
 [void][IO.Directory]::CreateDirectory($chosen)
 Remember-Folder $chosen $testPref
 if((Read-Storage $testPref) -ne $chosen){throw 'Folder round trip failed'}
 [IO.Directory]::Delete($chosen)
 $missing=$false
 try{Read-Storage $testPref}catch{$missing=$true}
 if(!$missing -or [IO.Directory]::Exists($chosen)){throw 'Missing drive test failed'}
 '4.30.4 folder selection persistence and missing folder passed'
 $documentsDir=Join-Path $root 'Documents'
 $portableDir=Join-Path $root 'App v1\Data'
 $portableFlag=Join-Path $portableDir 'ddocm-portable.txt'
 $folderPref=Join-Path $fallbackDir 'data-folder.txt'
 if(Find-Storage){throw 'Unexpected first launch path'}
 if((Choose-Mode 0 '') -ne $documentsDir -or (Find-Storage) -ne $documentsDir){throw 'Documents mode failed'}
 [void][IO.Directory]::CreateDirectory($chosen)
 [void](Choose-Mode 2 $chosen)
 if((Find-Storage) -ne $chosen){throw 'Custom mode failed'}
 $portableHistory=Choose-Mode 1 ''
 if((Find-Storage) -ne $portableHistory){throw 'Portable priority failed'}
 $script:portable=$true
 [IO.File]::WriteAllText((Join-Path (Settings-Dir) 'character.txt'),'Tester')
 [IO.File]::WriteAllText((Join-Path $portableHistory 'run-sample.json'),'{}')
 $moved=Join-Path $root 'App v2'
 [IO.Directory]::Move((Join-Path $root 'App v1'),$moved)
 $portableDir=Join-Path $moved 'Data'
 $portableFlag=Join-Path $portableDir 'ddocm-portable.txt'
 if(![IO.File]::Exists((Join-Path (Find-Storage) 'run-sample.json')) -or [IO.File]::ReadAllText((Join-Path (Settings-Dir) 'character.txt')) -ne 'Tester'){throw 'Moved portable data missing'}
 [void](Choose-Mode 0 '')
 if((Find-Storage) -ne $documentsDir -or [IO.File]::Exists($portableFlag)){throw 'Leaving portable mode failed'}
 '4.30.4 Documents, custom, portable move, settings and switch back passed'
 $form.Dispose();return
}
Clear-Run
[Windows.Forms.Application]::Run($form)
