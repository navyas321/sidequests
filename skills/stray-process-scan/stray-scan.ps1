# stray-scan.ps1 - list stray processes left by agent sessions on a Windows PC (part of the stray-process-scan skill).
# It only lists; the caller stops each STRAY by process tree: taskkill /T /F /PID <pid>
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File stray-scan.ps1 `
#       [-JobRecordDir <folder of *.json job records with a "pid" field>] `
#       [-KnownPattern <regex>,...]   command lines whose whole tree is known work (a job runner, an installer)
#       [-OursPattern <regex>]        what marks a Windows-native process as your work (default: matches nothing)
#
# Sections:
#   STRAY whole-disk  a search of a whole drive (find /, Get-ChildItem C:\ -Recurse, where /r C:, dir /s C:\, rg over /)
#   STRAY orphan      a Git Bash program (tail -F, grep, sleep) whose Git Bash parent AND Windows parent are gone and which
#                     has no children; or a native process matching -OursPattern whose Windows parent is gone
#   STRAY dup-wait    a second identical wait command (same command line ending in "wait..." args); the newest is kept
#   commands          one line per command an agent session started (outermost shell under claude.exe, plus detached
#                     `( cmd & )` shells), with the whole tree's CPU minutes and how busy it is now. The caller judges
#                     these: a command nobody needs any more is a stray too.
param(
    [string]$JobRecordDir = '',
    [string[]]$KnownPattern = @(),
    [string]$OursPattern = '(?!)',
    [string]$WaitPattern = '\bwait[-_a-z]*\s+\S+'
)
$ErrorActionPreference = 'Stop'
$workers = @('find','grep','rg','python','python3','py','cargo','rustc','bash','sh','powershell','pwsh','git','cmd',
             'node','ffmpeg','link','make','tar','7z','robocopy','xcopy','sleep','tail','gh','npm','dotnet','go','java')
$procs = @{}
foreach ($p in Get-CimInstance Win32_Process) { $procs[[int]$p.ProcessId] = $p }
$kids = @{}
foreach ($p in $procs.Values) {
    $pp = [int]$p.ParentProcessId
    if (-not $kids.ContainsKey($pp)) { $kids[$pp] = New-Object System.Collections.ArrayList }
    [void]$kids[$pp].Add([int]$p.ProcessId)
}
function Get-Tree([int]$root) {
    $out = @{}; $stack = New-Object System.Collections.Stack; $stack.Push($root)
    while ($stack.Count -gt 0) {
        $id = $stack.Pop(); if ($out.ContainsKey($id)) { continue }; $out[$id] = $true
        if ($kids.ContainsKey($id)) { foreach ($k in $kids[$id]) { $stack.Push($k) } }
    }
    $out
}
function Get-Name([int]$id) { if ($procs.ContainsKey($id)) { "$($procs[$id].Name)".ToLower() -replace '\.exe$', '' } else { '' } }
function Get-Cmd([int]$id) {
    $cl = "$($procs[$id].CommandLine)" -replace '\s+', ' '
    $m = [regex]::Match($cl, "eval '(.*?)' < /dev/null")      # Claude Code's Bash tool wraps the real command in eval '...'
    if ($m.Success) { $cl = $m.Groups[1].Value } else { $i = $cl.IndexOf("eval '"); if ($i -ge 0) { $cl = $cl.Substring($i + 6) } }
    if ($cl -match '\$__claudeCodeScript') { $cl = '(PowerShell tool command)' }
    $cl
}
# known trees
$known = @{}; $head = @()
if ($JobRecordDir -and (Test-Path $JobRecordDir)) {
    foreach ($f in Get-ChildItem $JobRecordDir -Filter *.json) {
        $j = Get-Content $f.FullName -Raw | ConvertFrom-Json
        if ($j.pid -and $procs.ContainsKey([int]$j.pid)) { foreach ($k in (Get-Tree ([int]$j.pid)).Keys) { $known[$k] = $true }; $head += "job running: $($f.BaseName) (pid $($j.pid))" }
        else { $head += "job record with no process: $($f.BaseName) (pid $($j.pid))" }
    }
}
foreach ($p in $procs.Values) {
    foreach ($kp in $KnownPattern) { if ("$($p.CommandLine)" -match $kp) { foreach ($k in (Get-Tree ([int]$p.ProcessId)).Keys) { $known[$k] = $true } } }
}
foreach ($k in (Get-Tree $PID).Keys) { $known[$k] = $true }
$c = $PID; while ($procs.ContainsKey($c)) { $known[$c] = $true; $c = [int]$procs[$c].ParentProcessId; if ((Get-Name $c) -eq 'claude') { break } }
# Git Bash's own parent links (its Windows parent is often an exited fork stub). `ps -al`: PID PPID PGID WINPID ...
$gitOrphans = @{}
$psExe = 'C:\Program Files\Git\usr\bin\ps.exe'
if (Test-Path $psExe) {
    $gp = @(& $psExe -al | Select-Object -Skip 1 | ForEach-Object { $a = ($_.Trim() -split '\s+'); if ($a.Count -ge 4) { [pscustomobject]@{ Pid = $a[0]; Ppid = $a[1]; Win = [int]$a[3] } } })
    $alive = @{}; foreach ($x in $gp) { $alive[$x.Pid] = $true }
    foreach ($x in $gp) { if ($x.Ppid -ne '1' -and -not $alive.ContainsKey($x.Ppid)) { $gitOrphans[$x.Win] = $true } }
}
# CPU: two reads 3 s apart
$t0 = @{}; foreach ($g in Get-Process -ErrorAction SilentlyContinue) { try { $t0[$g.Id] = $g.TotalProcessorTime.TotalSeconds } catch {} }
Start-Sleep -Seconds 3
$t1 = @{}; foreach ($g in Get-Process -ErrorAction SilentlyContinue) { try { $t1[$g.Id] = $g.TotalProcessorTime.TotalSeconds } catch {} }
function Get-TreeCpu($tree) {
    $tot = 0.0; $busy = 0.0
    foreach ($k in $tree.Keys) { if ($t1.ContainsKey($k)) { $tot += $t1[$k]; if ($t0.ContainsKey($k)) { $busy += $t1[$k] - $t0[$k] } } }
    @{ Min = $tot / 60.0; Pct = [int]($busy / 3.0 * 100) }
}
$now = Get-Date
$stray = @(); $cmds = @(); $detached = @{}
foreach ($p in $procs.Values) {
    $id = [int]$p.ProcessId; $n = Get-Name $id
    if ($known.ContainsKey($id) -or $workers -notcontains $n) { continue }
    $cl = "$($p.CommandLine)" -replace '\s+', ' '
    $disk = ($cl -match '(^|[\s;&|(])find\s+(/|/c/?|C:[\\/]?)(\s|$)') -or ($cl -match '(?i)Get-ChildItem\s+(-Path\s+)?C:\\?\s.*-Recurse') -or
            ($cl -match '(?i)where(\.exe)?\s+/r\s+C:') -or ($cl -match '(?i)\bdir\s+/s\s+C:\\?(\s|$)') -or ($cl -match '(^|\s)rg\s.*\s(/|C:[\\/]?)(\s|$)')
    $pp = [int]$p.ParentProcessId
    $msys = "$($p.ExecutablePath)" -match '\\Git\\(bin\\\.\.\\)?usr\\bin\\'   # the Bash tool starts Git\bin\..\usr\bin\bash.exe
    $winGone = (-not $procs.ContainsKey($pp)) -or ($procs[$pp].CreationDate -gt $p.CreationDate)
    $orphan = (-not $msys) -and $winGone -and ($cl -match $OursPattern)
    $hasKids = $kids.ContainsKey($id) -and @($kids[$id] | Where-Object { $procs.ContainsKey($_) -and (Get-Name $_) -ne 'conhost' }).Count -gt 0
    if ($msys -and $winGone) {
        if ($hasKids) { $detached[$id] = $true } elseif ($gitOrphans.ContainsKey($id)) { $orphan = $true }
    }
    if ($disk -or $orphan) {
        $u = Get-TreeCpu (Get-Tree $id)
        $what = if ($disk) { 'whole-disk' } else { 'orphan' }
        $stray += ("STRAY {0,-10} pid {1,6} {2,-10} {3,5} min alive {4,6:N1} cpu-min {5,4}% now  {6}" -f $what, $id, $n, [int]($now - $p.CreationDate).TotalMinutes, $u.Min, $u.Pct, $(if ($cl.Length -gt 160) { $cl.Substring(0, 160) + '...' } else { $cl }))
    }
}
# duplicate waits: same wait command (pattern match) in more than one innermost process
$waits = @($procs.Values | Where-Object { $n = Get-Name ([int]$_.ProcessId); ($n -eq 'powershell' -or $n -eq 'python' -or $n -eq 'node') -and "$($_.CommandLine)" -match $WaitPattern } |
    ForEach-Object { [pscustomobject]@{ Pid = [int]$_.ProcessId; Key = [regex]::Match("$($_.CommandLine)", $WaitPattern).Value; T = $_.CreationDate } })
foreach ($g in ($waits | Group-Object Key | Where-Object Count -gt 1)) {
    $keep = $g.Group | Sort-Object T -Descending | Select-Object -First 1
    foreach ($d in ($g.Group | Where-Object Pid -ne $keep.Pid)) { $stray += ("STRAY dup-wait   pid {0,6} '{1}' from {2:HH:mm} (keep pid {3} from {4:HH:mm})" -f $d.Pid, $g.Name, $d.T, $keep.Pid, $keep.T) }
}
foreach ($p in $procs.Values) {
    $id = [int]$p.ProcessId
    if ($known.ContainsKey($id)) { continue }
    if ((Get-Name ([int]$p.ParentProcessId)) -ne 'claude' -and -not $detached.ContainsKey($id)) { continue }
    if ($workers -notcontains (Get-Name $id)) { continue }
    $tree = Get-Tree $id
    if (@($tree.Keys | Where-Object { $known.ContainsKey($_) }).Count -gt 0) { continue }
    if ((Get-Name $id) -eq 'powershell' -and -not "$($p.CommandLine)".Trim().Contains(' ')) { continue }  # an idle tool shell host
    $u = Get-TreeCpu $tree
    $cl = Get-Cmd $id; if ($cl.Length -gt 170) { $cl = $cl.Substring(0, 170) + '...' }
    $cmds += [pscustomobject]@{ Cpu = $u.Min; Line = ("pid {0,6} {1,5} min alive {2,6:N1} cpu-min {3,4}% now  {4}" -f $id, [int]($now - $p.CreationDate).TotalMinutes, $u.Min, $u.Pct, $cl) }
}
$head | ForEach-Object { $_ }
if ($stray.Count -eq 0) { 'STRAY: none' } else { $stray | ForEach-Object { $_ } }
"commands agent sessions started ({0}), most CPU first:" -f $cmds.Count
$cmds | Sort-Object Cpu -Descending | ForEach-Object { $_.Line }
