# Glow Fitness - Gate bridge for Hikvision DS-K1T341CMF (face / fingerprint / card terminal)
# Runs on Windows 10/11 (PowerShell 5.1, nothing to install). Opens a local control page at http://localhost:8787
# It talks to the terminal on the gym network with Hikvision ISAPI (HTTP + Digest auth).
# Members are kept in members.json next to this file; each member's validity (start/end) is written into the
# terminal itself, so the door refuses expired / cancelled / frozen members even if the internet or this PC is off.

$ErrorActionPreference = 'Stop'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$CfgFile = Join-Path $Here 'gate-config.json'
$MemFile = Join-Path $Here 'members.json'
$TeamFile = Join-Path $Here 'team.json'
$LogFile = Join-Path $Here 'gate-log.txt'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
[Net.ServicePointManager]::Expect100Continue = $false
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch {}  # TLS 1.2
$Version = '1.8'

function Log($m) { $l = "{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m; Add-Content -Path $LogFile -Value $l -Encoding UTF8; Write-Host $l }

# ---------- settings (password stored encrypted for this Windows user only) ----------
function Load-Cfg {
  if (Test-Path $CfgFile) { $c = Get-Content $CfgFile -Raw -Encoding UTF8 | ConvertFrom-Json }
  else { $c = [pscustomobject]@{ ip = '192.168.1.64'; user = 'admin'; pass = ''; door = 1; port = 8787; https = $false } }
  foreach ($k in 'cloudUrl','cloudKey','token') { if (-not ($c.PSObject.Properties.Name -contains $k)) { $c | Add-Member -NotePropertyName $k -NotePropertyValue '' } }
  # auto / mode: find the terminal by itself, on the wired network, Wi-Fi or both. autoOpen: the door opens by itself for active members
  $def = @{ auto = $true; mode = 'auto'; serial = ''; mac = ''; model = ''; autoOpen = $true; evFrom = ''; pinOwner = ''; pinStaff = '' }
  foreach ($k in $def.Keys) { if (-not ($c.PSObject.Properties.Name -contains $k)) { $c | Add-Member -NotePropertyName $k -NotePropertyValue $def[$k] } }
  return $c
}
function Save-Cfg($c) { [IO.File]::WriteAllText($CfgFile, ($c | ConvertTo-Json -Depth 4), $Utf8) }
function Unprotect([string]$v) {
  if (-not $v) { return '' }
  try { $s = $v | ConvertTo-SecureString; return [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)) } catch { return '' }
}
function Get-Pass($c) {
  if (-not $c.pass) { return '' }
  try { $s = $c.pass | ConvertTo-SecureString; return [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)) } catch { return '' }
}
$Cfg = Load-Cfg

function Load-Members {
  # PowerShell 5.1 returns a JSON array as one object; piping it again flattens it
  if (Test-Path $MemFile) { $j = [IO.File]::ReadAllText($MemFile, $Utf8); if ($j.Trim()) { $x = ConvertFrom-Json $j; return @($x | ForEach-Object { $_ } | Where-Object { $_ -and $_.id }) } }
  return @()
}
# staff and coaches: numbers above 900000, so they never meet a member's number
function Load-Team {
  if (Test-Path $TeamFile) { $j = [IO.File]::ReadAllText($TeamFile, $Utf8); if ($j.Trim()) { $x = ConvertFrom-Json $j; return @($x | ForEach-Object { $_ } | Where-Object { $_ -and $_.id }) } }
  return @()
}
function Save-Team($list) { [IO.File]::WriteAllText($TeamFile, (ConvertTo-Json -InputObject @($list) -Depth 6), $Utf8) }
function All-People { return @(@(Load-Members) + @(Load-Team)) }
function Save-Members($list) { [IO.File]::WriteAllText($MemFile, (ConvertTo-Json -InputObject @($list) -Depth 6), $Utf8) }

# ---------- ISAPI ----------
function Base-Url { $s = if ($Cfg.https) { 'https' } else { 'http' }; return "${s}://$($Cfg.ip)" }
# Quick reachability check (1.5 s, remembered for 20 s when the terminal is off) so an unplugged terminal never freezes this program
$script:OffUntil = [datetime]::MinValue
function Assert-Terminal {
  if ((Get-Date) -lt $script:OffUntil) { throw "Cannot reach the terminal at $($Cfg.ip)" }
  $h = [string]$Cfg.ip; $pt = if ($Cfg.https) { 443 } else { 80 }
  if ($h -match '^(.+):(\d+)$') { $h = $Matches[1]; $pt = [int]$Matches[2] }
  $tc = New-Object Net.Sockets.TcpClient; $up = $false
  try { $up = $tc.ConnectAsync($h, $pt).Wait(1500) -and $tc.Connected } catch {} finally { $tc.Close() }
  if (-not $up) { $script:OffUntil = (Get-Date).AddSeconds(20); $script:NeedFind = $true; throw "Cannot reach the terminal at $($Cfg.ip)" }
}
$script:IsapiMs = 15000
function Isapi([string]$method, [string]$path, $body = $null, [string]$ctype = 'application/json', [byte[]]$raw = $null) {
  Assert-Terminal
  $req = [Net.HttpWebRequest]::Create((Base-Url) + $path)
  $req.Method = $method; $req.Timeout = $script:IsapiMs; $req.ReadWriteTimeout = $script:IsapiMs
  $cc = New-Object Net.CredentialCache
  $cc.Add([Uri](Base-Url), 'Digest', (New-Object Net.NetworkCredential($Cfg.user, (Get-Pass $Cfg))))
  $req.Credentials = $cc; $req.PreAuthenticate = $false
  if ($Cfg.https) { [Net.ServicePointManager]::ServerCertificateValidationCallback = { $true } }
  $bytes = $raw
  if ($null -ne $body -and $null -eq $bytes) { if ($body -is [string]) { $bytes = $Utf8.GetBytes($body) } else { $bytes = $Utf8.GetBytes(($body | ConvertTo-Json -Depth 8 -Compress)) } }
  if ($null -ne $bytes) { $req.ContentType = $ctype; $req.ContentLength = $bytes.Length; $st = $req.GetRequestStream(); $st.Write($bytes, 0, $bytes.Length); $st.Close() }
  try { $res = $req.GetResponse() } catch [Net.WebException] {
    $r = $_.Exception.Response
    if ($r) { $t = (New-Object IO.StreamReader($r.GetResponseStream(), $Utf8)).ReadToEnd(); throw "HTTP $([int]$r.StatusCode): $t" }
    throw "Cannot reach the terminal at $($Cfg.ip): $($_.Exception.Message)"
  }
  $txt = (New-Object IO.StreamReader($res.GetResponseStream(), $Utf8)).ReadToEnd(); $res.Close()
  return $txt
}
function IsapiJson($method, $path, $body = $null) { $t = Isapi $method $path $body; if ($t.Trim().StartsWith('{')) { return $t | ConvertFrom-Json }; return $t }

function T([datetime]$d) { return $d.ToString('yyyy-MM-ddTHH:mm:ss') }
function Short([string]$s, [int]$n) { if ($s.Length -gt $n) { return $s.Substring(0, $n) }; return $s }

# A member may open the door only when active and today is inside [start, end]
function Is-Allowed($m) { if ($m.status -ne 'active') { return $false }; $now = Get-Date; return ($now -ge [datetime]$m.start -and $now -le ([datetime]$m.end).Date.AddDays(1).AddSeconds(-1)) }

function User-Body($m) {
  $allowed = $m.status -eq 'active' -and [bool]$Cfg.autoOpen   # automatic opening switched off: nobody's face, finger or card opens the door
  $b = [datetime]$m.start
  $e = if ($allowed) { ([datetime]$m.end).Date.AddDays(1).AddSeconds(-1) } else { (Get-Date).Date.AddSeconds(-1) }  # closed: validity ends before today
  if ($e -lt $b) { $b = $e.Date }
  return @{ UserInfo = @{
    employeeNo = [string]$m.id; name = (Short ([string]$m.name) 30); userType = 'normal'
    Valid = @{ enable = $true; beginTime = (T $b); endTime = (T $e); timeType = 'local' }
    doorRight = [string]$Cfg.door; RightPlan = @(@{ doorNo = [int]$Cfg.door; planTemplateNo = '1' })
  } }
}
function Push-Member($m) {
  $body = User-Body $m
  try { IsapiJson 'PUT' '/ISAPI/AccessControl/UserInfo/SetUp?format=json' $body | Out-Null }
  catch {
    # older firmware: no SetUp, use Record then Modify
    try { IsapiJson 'POST' '/ISAPI/AccessControl/UserInfo/Record?format=json' $body | Out-Null }
    catch { IsapiJson 'PUT' '/ISAPI/AccessControl/UserInfo/Modify?format=json' $body | Out-Null }
  }
  if ($m.card) {
    $cb = @{ CardInfo = @{ employeeNo = [string]$m.id; cardNo = [string]$m.card; cardType = 'normalCard' } }
    try { IsapiJson 'POST' '/ISAPI/AccessControl/CardInfo/Record?format=json' $cb | Out-Null } catch { try { IsapiJson 'PUT' '/ISAPI/AccessControl/CardInfo/Modify?format=json' $cb | Out-Null } catch {} }
  }
}
function Remove-FromDevice($id) { IsapiJson 'PUT' '/ISAPI/AccessControl/UserInfo/Delete?format=json' @{ UserInfoDelCond = @{ EmployeeNoList = @(@{ employeeNo = [string]$id }) } } | Out-Null }

function Upload-Face($id, [byte[]]$jpg) {
  $bd = '----GlowGate' + [Guid]::NewGuid().ToString('N')
  $meta = (@{ faceLibType = 'blackFD'; FDID = '1'; FPID = [string]$id } | ConvertTo-Json -Compress)
  $ms = New-Object IO.MemoryStream
  $w = { param($s) $b = $Utf8.GetBytes($s); $ms.Write($b, 0, $b.Length) }
  & $w "--$bd`r`nContent-Disposition: form-data; name=`"FaceDataRecord`";`r`nContent-Type: application/json`r`n`r`n$meta`r`n"
  & $w "--$bd`r`nContent-Disposition: form-data; name=`"img`"; filename=`"face.jpg`"`r`nContent-Type: image/jpeg`r`n`r`n"
  $ms.Write($jpg, 0, $jpg.Length); & $w "`r`n--$bd--`r`n"
  try { Isapi 'PUT' '/ISAPI/Intelligent/FDLib/FDSetUp?format=json' $null "multipart/form-data; boundary=$bd" $ms.ToArray() | Out-Null }
  catch { Isapi 'POST' '/ISAPI/Intelligent/FDLib/FaceDataRecord?format=json' $null "multipart/form-data; boundary=$bd" $ms.ToArray() | Out-Null }
}

# ---------- finding the terminal by itself: the wired network, Wi-Fi, or both ----------
# Its serial and MAC are remembered after the first connection. Later searches look for that same terminal only,
# and the password is never tried on another device.
$script:NeedFind = $false; $script:FindNext = [datetime]::MinValue; $script:FindWait = 60; $script:Found = @()
function Get-Adapters {
  $out = @()
  foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
    if ([string]$n.OperationalStatus -ne 'Up') { continue }
    $t = [string]$n.NetworkInterfaceType; $kind = ''
    if ($t -eq 'Wireless80211') { $kind = 'wifi' } elseif ($t -match 'Ethernet') { $kind = 'lan' }
    if (-not $kind -or $n.Description -match 'VMware|VirtualBox|Bluetooth|TAP-|WSL') { continue }
    foreach ($u in $n.GetIPProperties().UnicastAddresses) {
      if ([string]$u.Address.AddressFamily -eq 'InterNetwork' -and $u.IPv4Mask) { $out += @{ kind = $kind; ip = $u.Address; mask = $u.IPv4Mask } }
    }
  }
  return $out
}
function Same-Net([Net.IPAddress]$a, $ad) {
  $x = $a.GetAddressBytes(); $y = $ad.ip.GetAddressBytes(); $m = $ad.mask.GetAddressBytes()
  for ($i = 0; $i -lt 4; $i++) { if (($x[$i] -band $m[$i]) -ne ($y[$i] -band $m[$i])) { return $false } }
  return $true
}
# lan, wifi, both, or empty when this computer has no direct connection to that address
function Via-Of([string]$ip, $ads) {
  $a = $null; if (-not [Net.IPAddress]::TryParse(($ip -replace ':\d+$', ''), [ref]$a)) { return '' }
  $k = @($ads | Where-Object { Same-Net $a $_ } | ForEach-Object { $_.kind } | Select-Object -Unique)
  if ($k.Count -gt 1) { return 'both' }; return [string]($k | Select-Object -First 1)
}
function Clean-Mac([string]$m) { return ($m -replace '[^0-9A-Fa-f]', '').ToUpper() }
function Get-Mac([string]$ip) { try { $g = [regex]::Match(((& arp -a $ip) -join "`n"), '(?i)([0-9a-f]{2}[-:]){5}[0-9a-f]{2}'); return (Clean-Mac $g.Value) } catch { return '' } }
# Asks every address of the network whether its web port is open, then whether it speaks the terminal's language. No password is sent
function Find-ByScan($ads) {
  $seen = @{}; $all = @(); $pt = if ($Cfg.https) { 443 } else { 80 }
  foreach ($ad in $ads) {
    $b = $ad.ip.GetAddressBytes(); if ($b[0] -eq 169) { continue }
    foreach ($i in 1..254) { $h = "$($b[0]).$($b[1]).$($b[2]).$i"; if (-not $seen[$h]) { $seen[$h] = 1; $c = New-Object Net.Sockets.TcpClient; try { $all += @{ h = $h; c = $c; t = $c.ConnectAsync($h, $pt) } } catch { $c.Close() } } }
  }
  $end = (Get-Date).AddMilliseconds(1200)
  while ((Get-Date) -lt $end -and @($all | Where-Object { -not $_.t.IsCompleted }).Count) { Start-Sleep -Milliseconds 100 }
  $up = @(); foreach ($x in $all) { if ($x.t.IsCompleted -and -not $x.t.IsFaulted -and $x.c.Connected) { $up += $x.h }; try { $x.c.Close() } catch {} }
  $out = @()
  foreach ($h in $up) {
    $mac = Get-Mac $h
    if ($Cfg.mac -and $mac -and $mac -eq $Cfg.mac) { return , @(@{ ip = $h; mac = $mac; model = $Cfg.model; serial = $Cfg.serial }) }
    $auth = ''
    try { $r = [Net.HttpWebRequest]::Create("$(if ($Cfg.https) { 'https' } else { 'http' })://$h/ISAPI/System/deviceInfo"); $r.Timeout = 1500; $r.GetResponse().Close() }
    catch { $e = $_.Exception; while ($e -and -not $e.Response) { $e = $e.InnerException }; if ($e -and [int]$e.Response.StatusCode -eq 401) { $auth = [string]$e.Response.Headers['WWW-Authenticate'] } }
    if ($auth -match 'Digest') { $out += @{ ip = $h; mac = $mac; model = ''; serial = '' } }
  }
  return , $out
}
# The maker's own search call (SADP): the terminal answers with its model, serial and address, even from another address range
function Find-BySadp($ads) {
  $out = @(); $g = [Net.IPAddress]::Parse('239.255.255.250'); $s = New-Object Net.Sockets.Socket('InterNetwork', 'Dgram', 'Udp')
  try {
    $s.SetSocketOption('Socket', 'ReuseAddress', $true)
    try { $s.Bind((New-Object Net.IPEndPoint([Net.IPAddress]::Any, 37020))) } catch { $s.Bind((New-Object Net.IPEndPoint([Net.IPAddress]::Any, 0))) }
    $msg = $Utf8.GetBytes('<?xml version="1.0" encoding="utf-8"?><Probe><Uuid>' + [Guid]::NewGuid().ToString().ToUpper() + '</Uuid><Types>inquiry</Types></Probe>')
    foreach ($ad in $ads) { try {
      $s.SetSocketOption('IP', 'AddMembership', (New-Object Net.Sockets.MulticastOption($g, $ad.ip)))
      $s.SetSocketOption('IP', 'MulticastInterface', [BitConverter]::ToInt32($ad.ip.GetAddressBytes(), 0))
      $s.SendTo($msg, (New-Object Net.IPEndPoint($g, 37020))) | Out-Null } catch {} }
    $buf = New-Object byte[] 8192; $end = (Get-Date).AddMilliseconds(2500); $s.ReceiveTimeout = 400
    while ((Get-Date) -lt $end) {
      $n = 0; try { $n = $s.Receive($buf) } catch { continue }
      $t = $Utf8.GetString($buf, 0, $n); if ($t -notmatch '<ProbeMatch>') { continue }
      $f = { param($k) ([regex]::Match($t, "<$k>([^<]*)</$k>")).Groups[1].Value.Trim() }
      $ip = & $f 'IPv4Address'; if ($ip -and -not @($out | Where-Object { $_.ip -eq $ip }).Count) { $out += @{ ip = $ip; mac = (Clean-Mac (& $f 'MAC')); model = (& $f 'DeviceDescription'); serial = (& $f 'DeviceSN') } }
    }
  } finally { $s.Close() }
  return , $out
}
# $full: also the maker's call. Windows may then ask once to allow the program on the network, so it runs only from the search button
function Find-Terminals([bool]$full) {
  $ads = @(Get-Adapters); $want = @($ads | Where-Object { $Cfg.mode -eq 'auto' -or $_.kind -eq $Cfg.mode }); $L = @()
  if (-not $want.Count) { return , @() }
  if ($full) { try { $L += @(Find-BySadp $want | ForEach-Object { $_ }) } catch { Log "Search call failed: $($_.Exception.Message)" } }
  if (-not $full -or -not (Pick-Terminal $L)) { foreach ($x in @(Find-ByScan $want | ForEach-Object { $_ })) { if ($x -and -not @($L | Where-Object { $_.ip -eq $x.ip }).Count) { $L += $x } } }
  foreach ($x in $L) { $x.via = Via-Of $x.ip $want; $x.mine = [bool](($Cfg.mac -and $x.mac -eq $Cfg.mac) -or ($Cfg.serial -and $x.serial -eq $Cfg.serial)) }
  return , $L
}
# The remembered terminal; or, before the first connection, the only door terminal that answered the maker's call
function Pick-Terminal($L) {
  $L = @($L | Where-Object { $_ })
  if ($Cfg.mac -or $Cfg.serial) { return ($L | Where-Object { ($Cfg.mac -and $_.mac -eq $Cfg.mac) -or ($Cfg.serial -and $_.serial -eq $Cfg.serial) } | Sort-Object { if ($_.via -eq 'wifi') { 1 } else { 0 } } | Select-Object -First 1) }
  $k = @($L | Where-Object { $_.model -match '^DS-K' }); if (@($k | ForEach-Object { $_.serial } | Select-Object -Unique).Count -eq 1) { return $k[0] }
  return $null
}
function Use-Terminal($t) { if ([string]$Cfg.ip -ne [string]$t.ip) { Log "Terminal found at $($t.ip) (was $($Cfg.ip))"; $Cfg.ip = [string]$t.ip; Save-Cfg $Cfg }; $script:OffUntil = [datetime]::MinValue; $script:NeedFind = $false; $script:FindWait = 60 }
function Auto-Connect([bool]$full) {
  $script:Found = @(Find-Terminals $full | ForEach-Object { $_ }); $t = Pick-Terminal $script:Found
  if ($t -and $t.via) { Use-Terminal $t; return $true }
  return $false
}
# From the waiting loop: only when the terminal stopped answering, and less often the longer it stays away
function Auto-Tick {
  if (-not $Cfg.auto -or -not $script:NeedFind -or -not ($Cfg.mac -or $Cfg.serial) -or (Get-Date) -lt $script:FindNext) { return }
  $script:NeedFind = $false; try { Auto-Connect $false | Out-Null } catch { Log "Search failed: $($_.Exception.Message)" }
  $script:FindNext = (Get-Date).AddSeconds($script:FindWait); $script:FindWait = [Math]::Min(300, $script:FindWait * 2)
}
function Net-Info { $ads = @(Get-Adapters); return @{ auto = [bool]$Cfg.auto; mode = $Cfg.mode; ip = $Cfg.ip; via = (Via-Of $Cfg.ip $ads); known = [bool]($Cfg.mac -or $Cfg.serial); has = @($ads | ForEach-Object { $_.kind } | Select-Object -Unique); open = [bool]$Cfg.autoOpen } }

# ---------- ways to enter: face, fingerprint and card. The terminal keeps the fingerprint itself; nothing is stored on this computer ----------
# Waiting for a finger or a card takes longer than a normal order
function With-Wait([scriptblock]$do) { $script:IsapiMs = 35000; try { return (& $do) } finally { $script:IsapiMs = 15000 } }
function Remove-Card([string]$no) { if ($no) { IsapiJson 'PUT' '/ISAPI/AccessControl/CardInfo/Delete?format=json' @{ CardInfoDelCond = @{ CardNoList = @(@{ cardNo = $no }) } } | Out-Null } }
function Read-Card {
  $j = With-Wait { IsapiJson 'GET' '/ISAPI/AccessControl/CaptureCardInfo?format=json' }
  $no = ''; if ($j -and $j.CardInfo) { $no = [string]$j.CardInfo.cardNo }
  if (-not $no) { throw 'No card was read' }
  return $no
}
function Add-Finger($m, [int]$n) {
  Push-Member $m
  $x = With-Wait { Isapi 'POST' '/ISAPI/AccessControl/CaptureFingerPrint' "<CaptureFingerPrintCond version=`"2.0`" xmlns=`"http://www.isapi.org/ver20/XMLSchema`"><fingerNo>$n</fingerNo></CaptureFingerPrintCond>" 'application/xml' }
  # the answer may carry a picture after the text, so only the needed tag is taken
  $g = [regex]::Match([string]$x, '<fingerData>\s*([A-Za-z0-9+/=\s]+?)\s*</fingerData>')
  if (-not $g.Success) { throw 'No finger was read' }
  $r = IsapiJson 'POST' '/ISAPI/AccessControl/FingerPrint/SetUp?format=json' @{ FingerPrintCfg = @{ employeeNo = [string]$m.id; enableCardReader = @(1); fingerPrintID = $n; fingerType = 'normalFP'; fingerData = ($g.Groups[1].Value -replace '\s', '') } }
  $bad = @(); if ($r -and $r.FingerPrintStatus) { $bad = @($r.FingerPrintStatus.StatusList | Where-Object { $_ -and $null -ne $_.cardReaderRecvStatus -and [int]$_.cardReaderRecvStatus -ne 1 }) }
  if ($bad.Count) { $s = [int]$bad[0].cardReaderRecvStatus; if ($s -eq 5 -or $s -eq 6) { throw 'This finger is already registered' }; if ($s -eq 3) { throw 'The finger was not clear' }; if ($s -eq 4) { throw 'The terminal memory for fingers is full' }; throw "The terminal refused the finger (code $s)" }
}
function Remove-Finger($id, [int]$n) { IsapiJson 'POST' '/ISAPI/AccessControl/FingerPrint/SetUp?format=json' @{ FingerPrintCfg = @{ employeeNo = [string]$id; enableCardReader = @(1); fingerPrintID = $n; deleteFingerPrint = $true } } | Out-Null }
# What the terminal holds for these members. A count the terminal does not report stays empty
function Get-Access([string[]]$ids) {
  $out = @()
  for ($i = 0; $i -lt $ids.Count; $i += 30) {
    $part = @($ids[$i..([Math]::Min($i + 29, $ids.Count - 1))] | ForEach-Object { @{ employeeNo = [string]$_ } })
    $j = IsapiJson 'POST' '/ISAPI/AccessControl/UserInfo/Search?format=json' @{ UserInfoSearchCond = @{ searchID = [Guid]::NewGuid().ToString('N'); searchResultPosition = 0; maxResults = 30; EmployeeNoList = $part } }
    foreach ($u in @($j.UserInfoSearch.UserInfo)) { if ($u -and $u.employeeNo) { $out += @{ id = [string]$u.employeeNo; face = $u.numOfFace; fp = $u.numOfFP; card = $u.numOfCard } } }
  }
  return $out
}
function Push-Access($ids) { if ((Cloud-On) -and @($ids).Count) { $a = @(Get-Access @($ids)); if ($a.Count) { Cloud-Rpc 'gate_access' @{ rows = $a } | Out-Null } } }

function Sync-All {
  $list = All-People; $ok = 0; $bad = @()
  foreach ($m in $list) { try { Push-Member $m; $ok++ } catch { $bad += "$($m.name): $($_.Exception.Message)" } }
  Log "Sync: $ok ok, $($bad.Count) failed"
  return @{ ok = $ok; failed = $bad }
}

# The terminal answers in pages, oldest first, so every page is read until it says there are no more
function Get-Events([datetime]$from) {
  $now = Get-Date; $res = @(); $sid = [Guid]::NewGuid().ToString('N'); $pos = 0; $all = @()
  while ($pos -lt 6000) {
    $cond = @{ AcsEventCond = @{ searchID = $sid; searchResultPosition = $pos; maxResults = 30; major = 5; minor = 0; startTime = (T $from) + '+03:00'; endTime = (T $now) + '+03:00' } }
    $j = IsapiJson 'POST' '/ISAPI/AccessControl/AcsEvent?format=json' $cond
    $part = @($j.AcsEvent.InfoList | Where-Object { $_ }); $all += $part; $pos += $part.Count
    if (-not $part.Count -or [string]$j.AcsEvent.responseStatusStrg -ne 'MORE') { break }
  }
  $names = @{}; foreach ($m in (All-People)) { $names[[string]$m.id] = $m.name }
  foreach ($e in $all) { if ($e) {
    $res += @{ time = $e.time; id = $e.employeeNoString; name = $(if ($e.employeeNoString -and $names[[string]$e.employeeNoString]) { $names[[string]$e.employeeNoString] } else { $e.name }); minor = $e.minor; how = $e.currentVerifyMode }
  } }
  return $res
}


# ---------- the website's database (Supabase): members come from the admin panel ----------
function Cloud-On { return [bool]($Cfg.cloudUrl -and $Cfg.cloudKey -and $Cfg.token) }
function Cloud-Rpc([string]$fn, $params) {
  $req = [Net.HttpWebRequest]::Create(($Cfg.cloudUrl.TrimEnd('/')) + "/rest/v1/rpc/$fn")
  $req.Method = 'POST'; $req.Timeout = 20000; $req.ContentType = 'application/json'
  $req.Headers.Add('apikey', $Cfg.cloudKey); $req.Headers.Add('Authorization', "Bearer $($Cfg.cloudKey)")
  $p = @{ token = (Unprotect $Cfg.token) }; foreach ($k in $params.Keys) { $p[$k] = $params[$k] }
  $b = $Utf8.GetBytes(($p | ConvertTo-Json -Depth 8 -Compress)); $req.ContentLength = $b.Length
  $st = $req.GetRequestStream(); $st.Write($b, 0, $b.Length); $st.Close()
  try { $res = $req.GetResponse() } catch [Net.WebException] {
    $r = $_.Exception.Response; if ($r) { $t = (New-Object IO.StreamReader($r.GetResponseStream(), $Utf8)).ReadToEnd(); throw "Website database: $t" }
    throw "Cannot reach the website database: $($_.Exception.Message)" }
  $t = (New-Object IO.StreamReader($res.GetResponseStream(), $Utf8)).ReadToEnd(); $res.Close()
  if ($t.Trim()) { return (ConvertFrom-Json $t) }
}
# Staff and coaches from the website. An older website database without them does not stop the members
function Pull-Team {
  $d = Get-Date -Format 'yyyy-MM-dd'; $r = Cloud-Rpc 'gate_team' @{ d1 = $d; d2 = $d }
  if (-not $r -or $null -eq $r.PSObject.Properties['team']) { return }
  $old = @(Load-Team); $list = @()
  foreach ($t in @($r.team)) { if ($t -and $t.id) { $list += [pscustomobject]@{ id = [string]$t.id; kind = $t.kind; name = $t.name; phone = $t.phone; email = $t.email; start = $t.start; end = '2037-12-30'; status = $(if ($t.active) { 'active' } else { 'cancelled' }); card = $t.card } } }
  Save-Team $list; Drop-Old $old $list
}
# a card changed or taken away in the admin panel stops opening the door; a deleted person leaves the terminal
function Drop-Old($old, $list) {
  foreach ($o in $old) { if ($o.card) { $n = $list | Where-Object { [string]$_.id -eq [string]$o.id }; if ($n -and [string]$n.card -ne [string]$o.card) { try { Remove-Card $o.card; Log "Card of $($o.id) removed" } catch {} } } }
  $ids = @($list | ForEach-Object { [string]$_.id })
  foreach ($o in $old) { if ($ids -notcontains [string]$o.id) { try { Remove-FromDevice $o.id; Log "Removed $($o.id) from terminal (deleted on website)" } catch {} } }
}
# The two secret numbers are chosen in the admin panel. Only their one-way traces (PBKDF2) come here
function Pull-Pins {
  $r = Cloud-Rpc 'gate_pins' @{}; if (-not $r) { return }
  $o = [string]$r.owner; $s = [string]$r.staff
  if ($o -ne [string]$Cfg.pinOwner -or $s -ne [string]$Cfg.pinStaff) { $Cfg.pinOwner = $o; $Cfg.pinStaff = $s; Save-Cfg $Cfg; $script:Sess = @{}; Log 'Secret numbers updated' }
}
function Pins-On { return [bool]$Cfg.pinOwner }
function Test-Pin([string]$pin, [string]$h) {
  $p = $h -split '\$'; if ($p.Count -ne 3) { return $false }
  $d = New-Object Security.Cryptography.Rfc2898DeriveBytes($Utf8.GetBytes($pin), [Convert]::FromBase64String($p[1]), [int]$p[0])
  try { $a = $d.GetBytes(32) } finally { $d.Dispose() }
  $b = [Convert]::FromBase64String($p[2]); if ($a.Length -ne $b.Length) { return $false }
  $x = 0; for ($i = 0; $i -lt $a.Length; $i++) { $x = $x -bor ($a[$i] -bxor $b[$i]) }; return ($x -eq 0)
}
# Who is asking: owner, staff, or nobody. Before any number is chosen the program stays open, as it was
$script:Sess = @{}; $script:PinBad = 0; $script:PinUntil = [datetime]::MinValue
function Who-Is($q) {
  if (-not (Pins-On)) { return 'owner' }
  $k = [string]$q.Headers['X-Glow']; if (-not $k -or -not $script:Sess.ContainsKey($k)) { return '' }
  $s = $script:Sess[$k]; if ((Get-Date) -gt $s.till) { $script:Sess.Remove($k); return '' }
  $s.till = (Get-Date).AddMinutes(20); return $s.role
}
function Pull-Cloud {
  $rows = @(Cloud-Rpc 'gate_members' @{} | ForEach-Object { $_ })
  $old = @(Load-Members); $list = @()
  foreach ($r in $rows) { if ($r -and $r.id) { $list += [pscustomobject]@{ id = [string]$r.id; name = $r.name; phone = $r.phone; email = $r.email; plan = $r.plan; start = $r.start_date; end = $r.end_date; status = $r.status; card = $r.card } } }
  Save-Members $list; Drop-Old $old $list
  try { Pull-Team } catch { Log "Staff list failed: $($_.Exception.Message)" }
  try { Pull-Pins } catch { Log "Secret numbers failed: $($_.Exception.Message)" }
  return $list.Count
}
# From the last successful upload, so days with this computer switched off are not lost (the terminal keeps them)
function Push-Entries {
  $now = Get-Date; $from = $now.Date.AddDays(-1); $d = [datetime]::MinValue
  if ($Cfg.evFrom -and [datetime]::TryParse([string]$Cfg.evFrom, [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { $from = $d.AddHours(-1) }
  if ($from -gt $now) { $from = $now.AddDays(-1) }; if ($from -lt $now.AddDays(-31)) { $from = $now.AddDays(-31) }
  $ev = @(Get-Events $from | ForEach-Object { @{ id = $_.id; name = $_.name; time = $_.time; how = $(switch ([int]$_.minor) { 1 { "card" } 38 { "fingerprint" } 75 { "face" } default { [string]$_.how } }); allowed = (@(1, 38, 75) -contains [int]$_.minor) } })
  for ($i = 0; $i -lt $ev.Count; $i += 200) { Cloud-Rpc 'gate_entries' @{ rows = @($ev[$i..([Math]::Min($i + 199, $ev.Count - 1))]) } | Out-Null }
  $Cfg.evFrom = T $now; Save-Cfg $Cfg
}
# Minutes between the terminal's clock and this computer's. Attendance times come from the terminal
function Clock-Gap { try { $x = [xml](Isapi 'GET' '/ISAPI/System/time'); $m = [regex]::Match([string]$x.Time.localTime, '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d'); if ($m.Success) { return [Math]::Round((([datetime]$m.Value) - (Get-Date)).TotalMinutes) } } catch {}; return 0
}
function Cloud-Cycle {
  $n = Pull-Cloud; $r = Sync-All
  try { Push-Entries } catch { Log "Entries upload failed: $($_.Exception.Message)" }
  if (-not $script:AccNext -or (Get-Date) -ge $script:AccNext) { $script:AccNext = (Get-Date).AddMinutes(30); try { Push-Access @(All-People | ForEach-Object { [string]$_.id }) } catch { Log "Entry methods upload failed: $($_.Exception.Message)" } }
  Log "Website sync: $n members"; return $r
}

# ---------- updates: version.json and GlowGate.zip on the website; members, settings and the gate token are never touched ----------
$UpdBase = if ($env:GLOWGATE_UPDATE) { $env:GLOWGATE_UPDATE } else { 'https://www.almaateeq.com/apps/glow/gate/' }
$UpdFiles = @('GlowGate.ps1', 'ui.html', 'Start-GlowGate.bat', 'README-AR.txt', 'glow.ico')
$script:Upd = $null; $script:UpdNext = (Get-Date).AddSeconds(20); $script:Restart = $false
function Get-Web([string]$name, [int]$ms) {
  $req = [Net.HttpWebRequest]::Create($UpdBase + $name + '?t=' + [DateTime]::UtcNow.Ticks); $req.Timeout = $ms; $req.ReadWriteTimeout = $ms
  $res = $req.GetResponse(); $m = New-Object IO.MemoryStream
  try { $res.GetResponseStream().CopyTo($m) } finally { $res.Close() }
  return , $m.ToArray()
}
function Check-Update {
  $script:UpdNext = (Get-Date).AddMinutes(10)
  $script:Upd = $Utf8.GetString((Get-Web 'version.json' 6000)).TrimStart([char]0xFEFF) | ConvertFrom-Json
}
function Upd-Info {
  $u = $script:Upd; $new = $false; if ($u) { $new = ([version]$u.version) -gt ([version]$Version) }
  return @{ version = $Version; latest = $(if ($u) { $u.version } else { '' }); available = $new; notes = $(if ($u) { $u.notes } else { '' }); notesEn = $(if ($u) { $u.notesEn } else { '' }) }
}
function Install-Update {
  Check-Update; $u = $script:Upd
  if (([version]$u.version) -lt ([version]$Version)) { throw 'The website has an older version' }
  $zip = Get-Web 'GlowGate.zip' 60000
  $sha = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($zip)).Replace('-', '').ToLower()
  if ($sha -ne ([string]$u.sha256).ToLower()) { throw 'The downloaded update is not complete' }
  $tmp = Join-Path $Here 'update-new'; if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }; New-Item -ItemType Directory $tmp | Out-Null
  Add-Type -AssemblyName System.IO.Compression
  $za = New-Object IO.Compression.ZipArchive((New-Object IO.MemoryStream(, $zip)))
  foreach ($e in $za.Entries) { if ($UpdFiles -contains $e.FullName) { $m = New-Object IO.MemoryStream; $x = $e.Open(); $x.CopyTo($m); $x.Close(); [IO.File]::WriteAllBytes((Join-Path $tmp $e.FullName), $m.ToArray()) } }
  $za.Dispose()
  # refuse a file that PowerShell cannot read, or that is not the announced version
  $ps = Join-Path $tmp 'GlowGate.ps1'; $err = $null; $tok = $null
  if (-not (Test-Path $ps) -or -not (Test-Path (Join-Path $tmp 'ui.html'))) { throw 'The update is missing files' }
  [Management.Automation.Language.Parser]::ParseFile($ps, [ref]$tok, [ref]$err) | Out-Null
  if ($err.Count) { throw 'The update has an error, nothing was changed' }
  if ([IO.File]::ReadAllText($ps) -notmatch ("(?m)^\`$Version = '" + [regex]::Escape($u.version) + "'")) { throw 'The update is not the announced version' }
  $bak = Join-Path $Here 'backup'; New-Item -ItemType Directory $bak -Force | Out-Null
  foreach ($n in $UpdFiles) { $c = Join-Path $Here $n; if (Test-Path $c) { Copy-Item $c (Join-Path $bak $n) -Force } }
  try { foreach ($n in $UpdFiles) { $c = Join-Path $tmp $n; if (Test-Path $c) { Copy-Item $c (Join-Path $Here $n) -Force } } } catch { Restore-Backup; throw }
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Log "Updated from $Version to $($u.version)"
}
function Restore-Backup { $bak = Join-Path $Here 'backup'; foreach ($n in $UpdFiles) { $c = Join-Path $bak $n; if (Test-Path $c) { Copy-Item $c (Join-Path $Here $n) -Force } } }

# ---------- local web page ----------
$port = [int]$Cfg.port; if (-not $port) { $port = 8787 }
# Started twice (desktop icon): show the page of the program that is already running, then leave
if (-not $global:GlowRelaunch) {
  $tc = New-Object Net.Sockets.TcpClient; $busy = $false
  try { $busy = $tc.ConnectAsync('localhost', $port).Wait(1500) -and $tc.Connected } catch {} finally { $tc.Close() }
  if ($busy) { Write-Host 'Glow Gate is already running.'; if (-not $env:GLOWGATE_QUIET) { Start-Process "http://localhost:$port" }; exit 0 }
}
$L = New-Object Net.HttpListener; $L.Prefixes.Add("http://localhost:$port/"); $L.Start()
$global:GlowUp = $true
Log "Glow Gate $Version is running: http://localhost:$port  (minimize this window, closing it stops the program)"
if (-not $global:GlowRelaunch -and -not $env:GLOWGATE_QUIET) { Start-Process "http://localhost:$port" }
$global:GlowRelaunch = $false
$lastAuto = Get-Date

function Send($ctx, $obj, [int]$code = 200, [string]$type = 'application/json; charset=utf-8') {
  $r = $ctx.Response; $r.StatusCode = $code; $r.ContentType = $type
  $b = if ($obj -is [byte[]]) { $obj } elseif ($obj -is [string]) { $Utf8.GetBytes($obj) } else { $Utf8.GetBytes((ConvertTo-Json -InputObject $obj -Depth 8)) }
  $r.ContentLength64 = $b.Length; $r.OutputStream.Write($b, 0, $b.Length); $r.Close()
}

while ($L.IsListening -and -not $script:Restart) {
  $task = $L.GetContextAsync()
  while (-not $task.Wait(1000)) {
    Auto-Tick
    if ((Get-Date) -ge $script:UpdNext) { try { Check-Update } catch { $script:UpdNext = (Get-Date).AddHours(1) } }
    # linked to the website: every 5 minutes; otherwise every hour (re-writes validity so ended / frozen / cancelled members are closed)
    $every = if (Cloud-On) { 5 } else { 60 }
    if (((Get-Date) - $lastAuto).TotalMinutes -ge $every) { $lastAuto = Get-Date; try { if (Cloud-On) { Cloud-Cycle | Out-Null } else { Sync-All | Out-Null } } catch { Log "Auto sync failed: $($_.Exception.Message)" } }
  }
  $ctx = $task.Result; $q = $ctx.Request; $p = $q.Url.AbsolutePath
  try {
    # only this program's own page may give orders (another website open in the browser may not)
    $from = $q.Headers['Origin']
    if ($q.HttpMethod -ne 'GET' -and $from -and $from -ne "http://localhost:$port") { Send $ctx @{ error = 'not allowed' } 403; continue }
    $body = $null
    if ($q.HasEntityBody) { $t = (New-Object IO.StreamReader($q.InputStream, $Utf8)).ReadToEnd(); if ($t) { $body = $t | ConvertFrom-Json } }
    if ($p -like '/api/*' -and $p -notmatch '^/api/(me|login|logout|pins)$') {
      $role = Who-Is $q
      if (-not $role) { Send $ctx @{ error = 'locked' } 401; continue }
      # the owner's number only: settings, attendance, deleting, automatic opening, and registering a staff member's own finger or face
      $own = $p -match '^/api/(find|pick|autoopen|team|team/card|members/delete)$' -or ($q.HttpMethod -eq 'POST' -and $p -match '^/api/(config|net)$') -or ($body -and $p -match '^/api/(face|finger|consent)$' -and [long]$body.id -gt 900000)
      if (-not $own -and $role -eq 'staff' -and $p -eq '/api/members/save' -and [string]$body.status -eq 'cancelled') { $own = $true }
      if ($own -and $role -ne 'owner') { Send $ctx @{ error = 'owner only' } 403; continue }
    }
    switch -regex ($p) {
      '^/api/me$' { Send $ctx @{ pins = (Pins-On); role = (Who-Is $q); version = $Version } }
      '^/api/logout$' { $script:Sess.Remove([string]$q.Headers['X-Glow']); Send $ctx @{ ok = $true } }
      '^/api/pins$' { if (Cloud-On) { Pull-Pins }; Send $ctx @{ pins = (Pins-On) } }
      '^/api/login$' {
        $w = [Math]::Ceiling(($script:PinUntil - (Get-Date)).TotalSeconds); if ($w -gt 0) { Send $ctx @{ error = 'wait'; wait = $w } 429; continue }
        $pin = [string]$body.pin; $r = ''
        if ($pin -match '^\d{6,10}$') { if ($Cfg.pinOwner -and (Test-Pin $pin $Cfg.pinOwner)) { $r = 'owner' } elseif ($Cfg.pinStaff -and (Test-Pin $pin $Cfg.pinStaff)) { $r = 'staff' } }
        if (-not $r) { $script:PinBad++; if ($script:PinBad -ge 5) { $script:PinUntil = (Get-Date).AddSeconds([Math]::Min(900, 30 * [Math]::Pow(2, $script:PinBad - 5))) }; Log "Wrong secret number ($($script:PinBad))"; Send $ctx @{ error = 'wrong' } 403; continue }
        $script:PinBad = 0; $k = [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N'); $script:Sess[$k] = @{ role = $r; till = (Get-Date).AddMinutes(20) }
        Log "Opened with the $r number"; Send $ctx @{ role = $r; key = $k }
      }
      '^/$' { Send $ctx ([IO.File]::ReadAllBytes((Join-Path $Here 'ui.html'))) 200 'text/html; charset=utf-8' }
      '^/api/config$' {
        if ($q.HttpMethod -eq 'POST') {
          if ([string]$body.ip -ne [string]$Cfg.ip) { $Cfg.serial = ''; $Cfg.mac = ''; $Cfg.model = '' }   # another terminal was written by hand
          $Cfg.ip = $body.ip; $Cfg.user = $body.user; $Cfg.door = [int]$body.door; $Cfg.https = [bool]$body.https
          if ($body.pass) { $Cfg.pass = ConvertTo-SecureString $body.pass -AsPlainText -Force | ConvertFrom-SecureString }
          if ($null -ne $body.cloudUrl) { $Cfg.cloudUrl = ([string]$body.cloudUrl).Trim() }
          if ($null -ne $body.cloudKey -and $body.cloudKey) { $Cfg.cloudKey = ([string]$body.cloudKey).Trim() }
          if ($body.token) { $Cfg.token = ConvertTo-SecureString ([string]$body.token).Trim() -AsPlainText -Force | ConvertFrom-SecureString }
          Save-Cfg $Cfg; $script:OffUntil = [datetime]::MinValue; Log "Settings saved (terminal $($Cfg.ip))"
        }
        Send $ctx @{ ip = $Cfg.ip; user = $Cfg.user; door = $Cfg.door; https = $Cfg.https; hasPass = [bool]$Cfg.pass; cloudUrl = $Cfg.cloudUrl; hasKey = [bool]$Cfg.cloudKey; hasToken = [bool]$Cfg.token; cloud = (Cloud-On) }
      }
      '^/api/device$' {
        $x = [xml](Isapi 'GET' '/ISAPI/System/deviceInfo')
        $sn = [string]$x.DeviceInfo.serialNumber; $mac = Clean-Mac ([string]$x.DeviceInfo.macAddress)
        if (($sn -and $sn -ne $Cfg.serial) -or ($mac -and $mac -ne $Cfg.mac)) { $Cfg.serial = $sn; $Cfg.mac = $mac; $Cfg.model = [string]$x.DeviceInfo.model; Save-Cfg $Cfg }
        Send $ctx @{ ok = $true; model = $x.DeviceInfo.model; name = $x.DeviceInfo.deviceName; serial = $x.DeviceInfo.serialNumber; firmware = $x.DeviceInfo.firmwareVersion }
      }
      '^/api/members$' { Send $ctx @(Load-Members | ForEach-Object { $_ | Add-Member -NotePropertyName allowed -NotePropertyValue (Is-Allowed $_) -Force -PassThru }) }
      '^/api/members/save$' {
        if ($body.card) { $body.card = ([string]$body.card).Trim(); $dup = @(All-People | Where-Object { [string]$_.card -eq $body.card -and [string]$_.id -ne [string]$body.id }); if ($dup.Count) { throw "This card belongs to: $($dup[0].name)" } }
        if (Cloud-On) { $cid = Cloud-Rpc 'gate_save_member' @{ m = $body }; $body | Add-Member -NotePropertyName id -NotePropertyValue ([string]$cid) -Force }
        $list = [Collections.ArrayList]@(Load-Members)
        if (-not $body.id) { $max = 1000; foreach ($m in $list) { if ([int]$m.id -gt $max) { $max = [int]$m.id } }; $body | Add-Member -NotePropertyName id -NotePropertyValue ([string]($max + 1)) -Force }
        $old = $list | Where-Object { $_.id -eq $body.id }; if ($old) { $list.Remove($old); if ($old.card -and [string]$old.card -ne [string]$body.card) { try { Remove-Card $old.card } catch { Log "Old card not removed: $($_.Exception.Message)" } } }
        $list.Add($body) | Out-Null; Save-Members $list
        $msg = 'saved'; try { Push-Member $body; $msg = 'saved+device' } catch { $msg = "saved locally; terminal: $($_.Exception.Message)" }
        Log "Member $($body.id) $($body.name) [$($body.status)] $msg"; Send $ctx @{ ok = $true; id = $body.id; msg = $msg }
      }
      '^/api/members/delete$' {
        if (Cloud-On) { Cloud-Rpc 'gate_delete_member' @{ mid = [long]$body.id } | Out-Null }
        $list = @(Load-Members | Where-Object { $_.id -ne $body.id }); Save-Members $list
        try { Remove-FromDevice $body.id } catch {}
        Log "Member $($body.id) deleted"; Send $ctx @{ ok = $true }
      }
      '^/api/access$' { $a = @(Get-Access @([string]$q.QueryString['id'])); Send $ctx $(if ($a.Count) { $a[0] } else { @{ id = $q.QueryString['id']; face = 0; fp = 0; card = 0 } }) }
      '^/api/card$' { Send $ctx @{ card = (Read-Card) } }
      '^/api/finger$' {
        $n = [int]$body.n; if ($n -lt 1 -or $n -gt 10) { throw 'Finger number must be 1 to 10' }
        $m = All-People | Where-Object { [string]$_.id -eq [string]$body.id } | Select-Object -First 1; if (-not $m) { throw 'Member not found' }
        if ($body.remove) { Remove-Finger $m.id $n; Log "Finger $n of $($m.id) removed" } else { Add-Finger $m $n; Log "Finger $n of $($m.id) registered" }
        try { Push-Access @([string]$m.id) } catch { Log "Entry methods upload failed: $($_.Exception.Message)" }
        Send $ctx @{ ok = $true }
      }
      '^/api/consent$' { if (-not (Cloud-On)) { throw 'The program is not linked to the website' }; Send $ctx (Cloud-Rpc 'gate_consent' @{ mid = [long]$body.id; send = [bool]$body.send }); if ($body.send) { Log "Consent sent to $($body.id)" } }
      '^/api/team$' {
        if (-not (Cloud-On)) { throw 'The program is not linked to the website' }
        $a = [string]$q.QueryString['d1']; $b = [string]$q.QueryString['d2']; if ($a -notmatch '^\d{4}-\d\d-\d\d$' -or $b -notmatch '^\d{4}-\d\d-\d\d$') { throw 'Bad dates' }
        try { Push-Entries } catch {}; try { Pull-Team } catch {}
        $r = Cloud-Rpc 'gate_team' @{ d1 = $a; d2 = $b }; $r | Add-Member -NotePropertyName clock -NotePropertyValue (Clock-Gap) -Force; Send $ctx $r
      }
      '^/api/team/card$' {
        $c = ([string]$body.card).Trim(); $t = Load-Team | Where-Object { [string]$_.id -eq [string]$body.id } | Select-Object -First 1; if (-not $t) { throw 'Member not found' }
        if ($c) { $dup = @(All-People | Where-Object { [string]$_.card -eq $c -and [string]$_.id -ne [string]$t.id }); if ($dup.Count) { throw "This card belongs to: $($dup[0].name)" } }
        Cloud-Rpc 'gate_team_card' @{ tid = [long]$t.id; card = $c } | Out-Null; Pull-Team
        $t = Load-Team | Where-Object { [string]$_.id -eq [string]$body.id } | Select-Object -First 1; Push-Member $t; try { Push-Access @([string]$t.id) } catch {}
        Log "Card of $($t.id) saved"; Send $ctx @{ ok = $true }
      }
      '^/api/face$' { Upload-Face $body.id ([Convert]::FromBase64String($body.jpg)); Log "Face uploaded for $($body.id)"; try { Push-Access @([string]$body.id) } catch {}; Send $ctx @{ ok = $true } }
      '^/api/door$' {
        $cmd = if ($body.cmd) { $body.cmd } else { 'open' }
        Isapi 'PUT' "/ISAPI/AccessControl/RemoteControl/door/$($Cfg.door)" "<RemoteControlDoor><cmd>$cmd</cmd></RemoteControlDoor>" 'application/xml' | Out-Null
        Log "Door command: $cmd"; Send $ctx @{ ok = $true }
      }
      '^/api/net$' {
        if ($q.HttpMethod -eq 'POST') {
          if ($null -ne $body.auto) { $Cfg.auto = [bool]$body.auto }
          if (@('auto', 'lan', 'wifi') -contains [string]$body.mode) { $Cfg.mode = [string]$body.mode }
          Save-Cfg $Cfg; $script:FindNext = [datetime]::MinValue; $script:FindWait = 60; Log "Connection: automatic $($Cfg.auto), $($Cfg.mode)"
        }
        Send $ctx (Net-Info)
      }
      '^/api/find$' { $ok = Auto-Connect $true; $i = Net-Info; $i.connected = $ok; $i.found = @($script:Found); Send $ctx $i }
      '^/api/pick$' {
        $t = $script:Found | Where-Object { $_.ip -eq [string]$body.ip } | Select-Object -First 1; if (-not $t) { throw 'Search again' }
        $Cfg.serial = ''; $Cfg.mac = ''; $Cfg.model = ''; Use-Terminal $t; Save-Cfg $Cfg; Send $ctx (Net-Info)
      }
      '^/api/autoopen$' {
        $old = [bool]$Cfg.autoOpen; $script:OffUntil = [datetime]::MinValue; Assert-Terminal
        $Cfg.autoOpen = [bool]$body.on; $r = Sync-All
        if (@($r.failed).Count -and -not $r.ok) { $Cfg.autoOpen = $old; throw "Nothing was changed. $(@($r.failed)[0])" }
        Save-Cfg $Cfg; Log "Automatic opening: $($Cfg.autoOpen)"
        # members with an active membership and no face, finger or card yet: the door cannot know them
        $none = @(); $act = @(Load-Members | Where-Object { Is-Allowed $_ })
        if ($Cfg.autoOpen -and $act.Count) { try { $a = @{}; foreach ($x in @(Get-Access @($act | ForEach-Object { [string]$_.id }))) { $a[$x.id] = [int]$x.face + [int]$x.fp + [int]$x.card }; $none = @($act | Where-Object { -not $a[[string]$_.id] } | ForEach-Object { $_.name }) } catch {} }
        Send $ctx @{ ok = $true; open = [bool]$Cfg.autoOpen; active = $act.Count; none = $none; failed = @($r.failed) }
      }
      '^/api/sync$' { if (Cloud-On) { Send $ctx (Cloud-Cycle) } else { Send $ctx (Sync-All) } }
      '^/api/events$' { Send $ctx @(Get-Events (Get-Date).AddDays(-1) | Select-Object -Last 300) }
      '^/api/update$' {
        if ($q.HttpMethod -eq 'POST') { Install-Update; $script:Restart = $true; Send $ctx @{ ok = $true; version = $script:Upd.version } }
        else { if ($q.QueryString['check']) { Check-Update }; Send $ctx (Upd-Info) }
      }
      '^/api/import$' {
        # members exported from the website's admin panel (JSON list)
        $list = [Collections.ArrayList]@(Load-Members); $n = 0
        foreach ($m in @($body | ForEach-Object { $_ })) { $old = $list | Where-Object { $_.phone -and $_.phone -eq $m.phone }; if ($old) { $m | Add-Member -NotePropertyName id -NotePropertyValue $old.id -Force; $list.Remove($old) } elseif (-not $m.id) { $max = 1000; foreach ($x in $list) { if ([int]$x.id -gt $max) { $max = [int]$x.id } }; $m | Add-Member -NotePropertyName id -NotePropertyValue ([string]($max + 1)) -Force }; $list.Add($m) | Out-Null; $n++ }
        Save-Members $list; Send $ctx @{ ok = $true; n = $n }
      }
      default { Send $ctx @{ error = 'not found' } 404 }
    }
  } catch { Log "Error on ${p}: $($_.Exception.Message)"; try { Send $ctx @{ error = $_.Exception.Message } 500 } catch {} }
}

# ---------- after an update: start the new version in this same window; if it cannot start, go back to the previous one ----------
if ($script:Restart) {
  Start-Sleep -Milliseconds 400; try { $L.Stop(); $L.Close() } catch {}
  $self = Join-Path $Here 'GlowGate.ps1'; $global:GlowRelaunch = $true; $global:GlowUp = $false
  try { & $self } catch {
    if ($global:GlowUp) { throw }
    Log "The new version did not start, going back: $($_.Exception.Message)"; Restore-Backup; $global:GlowRelaunch = $true; & $self
  }
}
