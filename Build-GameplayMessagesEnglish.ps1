using namespace System.Drawing
param([Parameter(Mandatory=$true)][string]$Destination)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$r=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$src=Join-Path $r 'assets\basara-heroes\files\linkData.afs'
$boot=[IO.File]::ReadAllBytes((Join-Path $r 'assets\basara-heroes\sys\boot.bin'))
if([Text.Encoding]::ASCII.GetString($boot,0,6) -ne 'RBSJ08'){throw 'This patch targets Japanese Wii RBSJ08 only.'}
if((Get-Item -LiteralPath $src).Length -ne 944601088 -or (Test-Path -LiteralPath $Destination)){throw 'Wrong source archive or destination already exists.'}
$manifest=Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'GameplayMessagesEnglish.json') | ConvertFrom-Json
function BE($d,$a){[uint32](([long]$d[$a]*16777216)+([long]$d[$a+1]*65536)+([long]$d[$a+2]*256)+$d[$a+3])}
function W($d,$a){[int](256*[int]$d[$a]+[int]$d[$a+1])}
function Put32($d,[int]$a,[uint32]$v){for($j=0;$j -lt 4;$j++){$d[$a+$j]=[byte](($v -shr (24-8*$j)) -band 255)}}
function Put16($d,[int]$a,[int]$v){$d[$a]=[byte](($v -shr 8) -band 255);$d[$a+1]=[byte]($v -band 255)}
function Align([long]$v,[int]$n){[long]([Math]::Ceiling($v/[double]$n)*$n)}
function Load-Pack($h,[int]$entry){
 $h.BaseStream.Position=8+$entry*8
 $off=$h.ReadUInt32();$len=$h.ReadUInt32();$next=$h.ReadUInt32()
 if($len -lt 128 -or $len -gt 8388608 -or $next -lt $off+$len -or $next -gt $h.BaseStream.Length){throw 'Unexpected AFS extent.'}
 $h.BaseStream.Position=$off;$blob=$h.ReadBytes($len)
 if([Text.Encoding]::ASCII.GetString($blob,0,4) -ne '#fpk'){throw 'Unexpected FPK.'}
 $parts=[Collections.Generic.List[Object]]::new();$n=BE $blob 4;$tab=BE $blob 8
 if($tab -ne 16 -or $n -gt 32){throw 'Invalid pack header.'}
 for($i=0;$i -lt $n;$i++){
  $a=BE $blob ($tab+8*$i);$l=BE $blob ($tab+8*$i+4)
  if($l -lt 4 -or $a -lt $tab+8*$n -or $l -gt $blob.Length-$a){throw 'Invalid FPK subsection.'}
  $buf=[byte[]]::new($l);[Array]::Copy($blob,$a,$buf,0,$l);$parts.Add($buf)
 }
 if((BE $parts[2] 0) -ne 0x23666364 -or (BE $parts[3] 0) -ne 0x23415343){throw 'Font/ASCII tables are not in expected locations.'}
 [pscustomobject]@{Entry=$entry;Offset=$off;Length=$len;Capacity=$next-$off;Parts=$parts}
}
function Read-Pix($tpl,[int]$page,[int]$x,[int]$y){
 $i=0xc0+(32*([int][Math]::Floor($y/8)*32+[int][Math]::Floor($x/8)))+4*($y%8)+[int][Math]::Floor(($x%8)/2)
 $half=if($x%2 -eq 0){4}else{0};$bits=$half+$(if($page%2 -eq 0){2}else{0})
 return (($tpl[$i] -shr $bits) -band 3)
}
function Write-Pix($tpl,[int]$page,[int]$x,[int]$y,[int]$v){
 $i=0xc0+(32*([int][Math]::Floor($y/8)*32+[int][Math]::Floor($x/8)))+4*($y%8)+[int][Math]::Floor(($x%8)/2)
 $half=if($x%2 -eq 0){4}else{0};$bits=$half+$(if($page%2 -eq 0){2}else{0})
 $tpl[$i]=[byte](($tpl[$i] -band (255 -bxor (3 -shl $bits))) -bor ($v -shl $bits))
}
function Add-Alphabet($pack,$donor,[string]$letters){
 $f=$pack.Parts[2];$asc=$pack.Parts[3];$df=$donor.Parts[2];$da=$donor.Parts[3]
 $n=W $f 4;$h=W $f 6;$w=W $f 8
  if($pack.Entry -eq 9413){
   if($h -ne 22 -or $w -ne 20 -or (W $df 6) -ne 20 -or (W $df 8) -ne 18 -or $f.Length -ne 16+8*$n){throw 'Unexpected Options glyph layout.'}
   $cells=132;$cols=12
 }else{
   if($h -ne 20 -or $w -ne 18 -or (W $df 6) -ne $h -or (W $df 8) -ne $w -or $f.Length -ne 16+8*$n){throw 'Font layout differs from expected grid.'}
   $cells=168;$cols=14
 }
 $needed=@($letters.ToCharArray()|Sort-Object -Unique|Where-Object {(W $asc (8+2*[int]$_)) -eq 65535})
 if($needed.Count -eq 0){return}
 $font=[byte[]]::new($f.Length+8*$needed.Count);[Array]::Copy($f,$font,$f.Length)
 foreach($char in $needed){
  $pg=[int][Math]::Floor($n/$cells);$cell=$n%$cells;$x0=$w*($cell%$cols);$y0=$h*[int][Math]::Floor($cell/$cols);$atlas=6+[int][Math]::Floor($pg/2)
  if($atlas -ge $pack.Parts.Count -or (BE $pack.Parts[$atlas] 0) -ne 0x0020af30){throw 'No room for a safe English glyph.'}
  $dpi=$pack.Parts[$atlas]
  for($y=0;$y -lt $h;$y++){for($x=0;$x -lt $w;$x++){if((Read-Pix $dpi $pg ($x0+$x) ($y0+$y)) -ne 0){throw 'Proposed new glyph would overwrite existing art.'}}}
  $orig=W $da (8+2*[int]$char)
  if($orig -lt (W $df 4)){
   $g=16+$orig*8;$sp=$df[$g];$sx=W $df ($g+2);$sy=W $df ($g+4);$adv=W $df ($g+6)
   $image=$donor.Parts[6+[int][Math]::Floor($sp/2)]
      $donorH=W $df 6;$donorW=W $df 8;$padX=[int](($w-$donorW)/2);$padY=[int](($h-$donorH)/2)
   if($pack.Entry -eq 9413){$adv=12}
   for($y=0;$y -lt $donorH;$y++){for($x=0;$x -lt $donorW;$x++){Write-Pix $dpi $pg ($x0+$x+$padX) ($y0+$y+$padY) (Read-Pix $image $sp ($sx+$x) ($sy+$y))}}
  }else{
   $bm=[Bitmap]::new($w,$h);$gr=[Graphics]::FromImage($bm);$gf=[Font]::new('Segoe UI',14,[FontStyle]::Bold,[GraphicsUnit]::Pixel)
   try{
    $gr.Clear([Color]::Transparent);$gr.TextRenderingHint='AntiAliasGridFit'
    $gr.DrawString([string]$char,$gf,[Brushes]::White,[PointF]::new(-1,1),[StringFormat]::GenericTypographic)
    for($y=0;$y -lt $h;$y++){for($x=0;$x -lt $w;$x++){Write-Pix $dpi $pg ($x0+$x) ($y0+$y) ([int][Math]::Round($bm.GetPixel($x,$y).A/85.0))}}
   }finally{$gf.Dispose();$gr.Dispose();$bm.Dispose()}
   $adv=11
  }
  $z=16+8*$n
  $font[$z]=[byte]$pg;$font[$z+1]=[byte]$cell
  Put16 $font ($z+2) $x0;Put16 $font ($z+4) $y0;Put16 $font ($z+6) $adv
  Put16 $asc (8+2*[int]$char) $n
  $n++
 }
 Put16 $font 4 $n;$pack.Parts[2]=$font
}

function Add-StageLigatures($pack,$changes) {
 $map=@{}
 $pairs=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($row in $changes.PSObject.Properties){
  $i=[int]$row.Name
  if($i -lt 120 -or $i -gt 187){continue}
  $t=[string]$row.Value
  for($j=0;$j+1 -lt $t.Length;$j+=2){$null=$pairs.Add($t.Substring($j,2))}
 }
 $part=$pack.Parts[2];$n=W $part 4
 $font=[byte[]]::new($part.Length+8*$pairs.Count)
 [Array]::Copy($part,$font,$part.Length)
 $fontFamily=[FontFamily]::new('Segoe UI')
 $format=[StringFormat]::GenericTypographic
 try{
  foreach($pair in ($pairs | Sort-Object -CaseSensitive)){
   $page=[int][Math]::Floor($n/168);$cell=$n%168
   $px=($cell%14)*18;$py=[int][Math]::Floor($cell/14)*20
   $ti=6+[int][Math]::Floor($page/2)
   if($ti -ge $pack.Parts.Count -or (BE $pack.Parts[$ti] 0) -ne 0x0020af30){throw 'Stage font slots full.'}
   $tex=$pack.Parts[$ti]
   $value=$pair.Trim()
   $tile=[Bitmap]::new(18,20);$g=[Graphics]::FromImage($tile);$shape=[Drawing2D.GraphicsPath]::new();$matrix=[Drawing2D.Matrix]::new()
   try{
    $g.Clear([Color]::Transparent);$g.SmoothingMode='AntiAlias'
    if($value.Length){
     $shape.AddString($value,$fontFamily,[int][FontStyle]::Bold,32,[PointF]::Empty,$format)
     $bounds=$shape.GetBounds()
     $wide=if($value.Length -eq 2){15.0}else{8.0}
     $start=if($pair.StartsWith(' ')){8.0}else{0.0}
     $matrix.Translate([single]$start,3.0);$matrix.Scale([single]($wide/$bounds.Width),[single](12.0/$bounds.Height));$matrix.Translate(-$bounds.Left,-$bounds.Top)
     $shape.Transform($matrix)
     $g.FillPath([Brushes]::White,$shape)
    }
    for($y=0;$y -lt 20;$y++){for($x=0;$x -lt 18;$x++){
     if((Read-Pix $tex $page ($px+$x) ($py+$y)) -ne 0){throw 'Compound letter slot is not empty.'}
     Write-Pix $tex $page ($px+$x) ($py+$y) ([int][Math]::Round($tile.GetPixel($x,$y).A/85.0))
    }}
   }finally{$matrix.Dispose();$shape.Dispose();$g.Dispose();$tile.Dispose()}
   $a=16+8*$n
   $font[$a]=[byte]$page;$font[$a+1]=[byte]$cell
   Put16 $font ($a+2) $px;Put16 $font ($a+4) $py;Put16 $font ($a+6) 16
   $map[$pair]=$n;$n++
  }
 }finally{$format.Dispose();$fontFamily.Dispose()}
 Put16 $font 4 $n
 $pack.Parts[2]=$font
 return $map
}

function Build-MessageTable($pack,[int]$index,$changes,[hashtable]$compact=@{}){
 $old=$pack.Parts[$index];$asc=$pack.Parts[3]
 if([Text.Encoding]::ASCII.GetString($old,0,4) -ne '#MSG'){throw 'Unexpected message-table magic.'}
 $n=BE $old 8;$d=BE $old 12;$c=BE $old 16
 if($d -ne 20 -or $c -ne $d+8*$n -or $c+2*(BE $old 4) -ne $old.Length){throw 'Unexpected text layout.'}
 $fixed=[byte[]]::new($c);[Array]::Copy($old,$fixed,$c)
 $pool=[Collections.Generic.List[byte]]::new()
 $seen=[Collections.Generic.Dictionary[string,int]]::new()
 $origRecords=[Collections.Generic.List[Object]]::new()
 $compactInverse=@{}
 foreach($pair in $compact.Keys){$compactInverse[$compact[$pair]]=$pair}
 for($id=0;$id -lt $n;$id++){
  $m=$d+8*$id;$from=BE $old $m;$cnt=BE $old ($m+4);$bytes=[byte[]]::new(2*$cnt)
  if($c+2*($from+$cnt) -gt $old.Length){throw 'Invalid original message record.'}
  [Array]::Copy($old,$c+2*$from,$bytes,0,$bytes.Length)
  $origRecords.Add($bytes)
  $change=$changes.PSObject.Properties[[string]$id]
  if($null -ne $change){
        $seq=[Collections.Generic.List[int]]::new()
        $colorPrefix=if($cnt -gt 0 -and (W $bytes 0) -eq 65534){1}else{0}
    $carryColor=$pack.Entry -in 9407,9413 -and $cnt -gt ($colorPrefix+2) -and (W $bytes (2*$colorPrefix)) -eq 0xff92
    if($colorPrefix -eq 1){$seq.Add(65534)}
    if($carryColor){
      $resets=0;for($j=$colorPrefix+2;$j -lt $cnt;$j++){if((W $bytes ($j*2)) -eq 0xff91){$resets++}}
      if($resets -ne 1){throw "Options row $id must have one color reset."}
      $seq.Add(0xff92);$seq.Add((W $bytes (2*($colorPrefix+1))))
    }
    
    $plain=[string]$change.Value
    for($k=0;$k -lt $plain.Length;$k++){
     if($compact.Count -gt 0 -and $id -ge 120 -and $id -le 187 -and $k+1 -lt $plain.Length){
      $pair=$plain.Substring($k,2)
      if($compact.ContainsKey($pair)){ $seq.Add($compact[$pair]);$k++;continue }
     }
     $ch=$plain[$k]
     if([int]$ch -eq 10){if($carryColor){$seq.Add(0xff91);$carryColor=$false};$seq.Add(65534);continue}
     if([int]$ch -gt 126){throw 'Use ASCII or a deliberate original glyph token.'}
     $glyph=W $asc (8+2*[int]$ch)
     if($glyph -ge 0xff00){throw ('Unmapped glyph: '+$ch)}
     $seq.Add($glyph)
    }
    if($carryColor){$seq.Add(0xff91)}; $seq.Add(65535)
    $bytes=[byte[]]::new(2*$seq.Count)
    for($j=0;$j -lt $seq.Count;$j++){Put16 $bytes (2*$j) $seq[$j]}
  }
  $key=[Convert]::ToBase64String($bytes)
  if(-not $seen.ContainsKey($key)){$seen.Add($key,$pool.Count/2);$pool.AddRange($bytes)}
  Put32 $fixed $m $seen[$key];Put32 $fixed ($m+4) ($bytes.Length/2)
 }
 Put32 $fixed 4 ($pool.Count/2)
 $o=[byte[]]::new($fixed.Length+$pool.Count)
 [Array]::Copy($fixed,$o,$fixed.Length);$pool.CopyTo($o,$fixed.Length)
 for($id=0;$id -lt $n;$id++){
  $m=$d+8*$id;$at=$c+2*(BE $o $m);$cnt=BE $o ($m+4)
  if($null -eq $changes.PSObject.Properties[[string]$id]){
   $prior=[Convert]::ToBase64String($origRecords[$id])
   if($prior -ne [Convert]::ToBase64String($o,$at,2*$cnt)){throw ('Untranslated row changed: '+$id)}
  }else{
   $b=[Collections.Generic.List[string]]::new()
   $reverse=@{};foreach($char in (([string]$changes.PSObject.Properties[[string]$id].Value).ToCharArray() | Where-Object {[int]$_ -ge 32} | Sort-Object -Unique)){ $reverse[(W $asc (8+2*[int]$char))]=[string]$char }
   for($j=0;$j -lt $cnt;$j++){ $v=W $o ($at+2*$j); if($pack.Entry -in 9407,9413 -and $v -eq 0xff92){$j++;continue}; if($pack.Entry -in 9407,9413 -and $v -eq 0xff91){continue}; if($v -eq 65534){$b.Add([string][char]10)}elseif($v -ne 65535){if($compactInverse.ContainsKey($v)){$b.Add($compactInverse[$v])}else{$b.Add($reverse[$v])}}}
   if(($b -join '').TrimStart([char]10) -ne [string]$changes.PSObject.Properties[[string]$id].Value){throw ('Round-trip failure for '+$id)}
  }
 }
 $pack.Parts[$index]=$o
}
function Repack($pack){
 $n=$pack.Parts.Count;$offset=Align (16+8*$n) 128
 $positions=@()
 for($i=0;$i -lt $n;$i++){
  $positions+=$offset
  $offset+=$pack.Parts[$i].Length
  if($i -lt $n-1){$offset=Align $offset 128}
 }
 $len=[int][Math]::Max($offset,$pack.Length)
 if($len -gt $pack.Capacity){throw ("Not enough room in original archive slot for pack "+$pack.Entry+": needed $len vs "+$pack.Capacity)}
 $ret=[byte[]]::new($len)
 [Array]::Copy([Text.Encoding]::ASCII.GetBytes('#fpk'),$ret,4)
 Put32 $ret 4 $n;Put32 $ret 8 16
 for($i=0;$i -lt $n;$i++){
  Put32 $ret (16+8*$i) $positions[$i]
  Put32 $ret (20+8*$i) $pack.Parts[$i].Length
  [Array]::Copy($pack.Parts[$i],0,$ret,$positions[$i],$pack.Parts[$i].Length)
 }
 return ,$ret
}
$reader=[IO.BinaryReader]::new([IO.File]::OpenRead($src))
$work=[Collections.Generic.List[Object]]::new()
try{
 $donor=Load-Pack $reader 9404
 foreach($job in $manifest.edits){
  $p=Load-Pack $reader $job.entry
  $letters=(-join @($job.text.PSObject.Properties | ForEach-Object {$_.Value})) -replace '[^\x20-\x7e]',''
  Add-Alphabet $p $donor $letters
  $pairs=@{}
  if($job.entry -eq 9405 -and $job.table -eq 1){$pairs=Add-StageLigatures $p $job.text}
  Build-MessageTable $p $job.table $job.text $pairs
  if ($job.entry -in 9405,9413 -and $job.table -eq 1) { Build-MessageTable $p 0 ([pscustomobject]@{}) }
  $bytes=Repack $p
  $work.Add([pscustomobject]@{Pack=$p;Bytes=$bytes;Count=@($job.text.PSObject.Properties).Count})
 }
}finally{$reader.Dispose()}
New-Item -ItemType Directory -Path $Destination | Out-Null
$out=Join-Path $Destination 'linkData.afs'
Copy-Item -LiteralPath $src -Destination $out
$stream=[IO.File]::Open($out,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try{
 foreach($job in $work){
  $p=$job.Pack;$bytes=$job.Bytes
  $stream.Position=$p.Offset;$stream.Write($bytes,0,$bytes.Length)
  $stream.Position=12+8*$p.Entry
  $s=[BitConverter]::GetBytes([uint32]$bytes.Length);$stream.Write($s,0,4)
  $stream.Position=$p.Offset
  $v=[byte[]]::new($bytes.Length)
  $stream.ReadExactly($v,0,$v.Length)
  if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($v)) -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))){throw 'Packed entry hash mismatch'}
  "Verified pack $($p.Entry): $($job.Count) translated rows, $($bytes.Length) bytes in $($p.Capacity)-byte slot"
 }
 if($stream.Length -ne 944601088){throw 'Overlay archive size changed unexpectedly.'}
 $stream.Flush()
}finally{$stream.Dispose()}
$out


