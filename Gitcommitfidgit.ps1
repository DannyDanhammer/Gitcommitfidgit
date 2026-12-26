#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Install','Upgrade','Run','Status','Remove')][string]$Mode='Status',
    [ValidateRange(1,24)][int]$Min=3,
    [ValidateRange(1,24)][int]$Max=5,
    [switch]$DisableLegacy
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$name='Gitcommitfidgit-Daily'
$root=if ($Mode -eq 'Run' -and $MyInvocation.MyCommand.Name -eq 'runner.ps1') {
    [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
} else {$PSScriptRoot}
$remote='https://github.com/DannyDanhammer/Gitcommitfidgit.git'
$state=Join-Path $root '.git/fidgit'
$runner=Join-Path $state 'runner.ps1'
$config=Join-Path $state 'settings.json'
$plan=Join-Path $state 'today.json'
$log=Join-Path $state 'activity.log'
$extensions='py js ts java cs cpp c go rs rb php swift kt scala lua sql sh ps1 r exe'.Split(' ')
$messages=@(
    'Added feature: one more space',
    'Expanded formula: spaces + 1',
    'Extended the whitespace sample',
    'Added a little breathing room',
    'Increased the space budget',
    'Made room for another idea',
    'Added a single ASCII space',
    'Expanded the blank canvas'
)

function Invoke-Repo {
    $output=& $git -C $root @args
    if ($LASTEXITCODE -ne 0) {throw "Git $($args[0]) failed ($LASTEXITCODE)."}
    $output
}
function Save-State($Path,$Value) {
    $tmp="$Path.tmp"
    $Value | ConvertTo-Json | Set-Content -LiteralPath $tmp -Encoding UTF8
    if ([IO.File]::Exists($Path)) {[IO.File]::Replace($tmp,$Path,"$Path.bak")}
    else {[IO.File]::Move($tmp,$Path)}
}
function New-Day($Now,$Low,$High,[bool]$First) {
    $count=Get-Random -Minimum $Low -Maximum ($High+1)
    $start=if ($First) {$Now.Hour*60+$Now.Minute} else {0}
    # One random minute per interval. Shorten the first day if installed late.
    $count=[Math]::Min([int]$count,[Math]::Max(1,[int][Math]::Floor((1440-$start)/10.0)))
    $width=(1440-$start)/$count
    $minutes=@(for ($i=0;$i -lt $count;$i++) {
        if ($First -and $i -eq 0) {$start;continue}
        $lo=[int][Math]::Floor($start+$width*$i)
        $hi=[int][Math]::Floor($start+$width*($i+1))
        Get-Random -Minimum $lo -Maximum ($hi-5)
    })
    [pscustomobject]@{Date=$Now.ToString('yyyy-MM-dd');Minutes=$minutes;Done=0;Pending=''}
}
function Get-TriggerPlan($Day,$Now,$High) {
    # Only actual check-ins launch the runner. The daily trigger is tomorrow's
    # first check-in and remains a recovery point after extended downtime.
    foreach ($minute in $Day.Minutes) {
        $at=$Now.Date.AddMinutes($minute)
        if ($at -gt $Now) {New-ScheduledTaskTrigger -Once -At $at}
    }
    $first=Get-Random -Minimum 5 -Maximum ([int][Math]::Floor(1440/$High)-5)
    New-ScheduledTaskTrigger -Daily -At $Now.Date.AddDays(1).AddMinutes($first)
}
function Disable-OldJob {
    $legacy=Get-ScheduledTask -TaskPath '\' -TaskName 'FreeMoney' -ErrorAction SilentlyContinue
    if (!$legacy) {return}
    $expected=Join-Path $env:USERPROFILE 'Gitcommitfidgit\RunFreeMoney.bat'
    if (@($legacy.Actions).Count -eq 1 -and $legacy.Actions[0].Execute.Trim('"') -eq $expected -and !$legacy.Actions[0].Arguments) {
        $null=Disable-ScheduledTask -InputObject $legacy
        Write-Host 'Disabled the legacy FreeMoney task. Its files are unchanged.'
    } else {Write-Warning 'FreeMoney action differs from the legacy launcher. Left unchanged.'}
}
function Check-Repo {
    if ((Invoke-Repo remote get-url origin) -ne $remote -or (Invoke-Repo remote get-url --push origin) -ne $remote) {throw 'Unexpected origin. Use a dedicated HTTPS clone.'}
    if ((Invoke-Repo branch --show-current) -ne 'main') {throw 'Expected main.'}
    if (Invoke-Repo status --porcelain) {throw 'Working tree has changes. Resolve them before continuing.'}
}
function Run-Day($Day,$Now) {
    $minute=$Now.Hour*60+$Now.Minute
    $due=@($Day.Minutes | Where-Object {$_ -le $minute}).Count
    if (!$Day.Pending -and $due -le $Day.Done) {return}
    Check-Repo
    Invoke-Repo fetch --quiet origin main
    $upstream=Invoke-Repo rev-parse FETCH_HEAD
    $head=Invoke-Repo rev-parse HEAD
    if ($Day.Pending) {
        if ($head -ne $Day.Pending) {throw 'Pending commit changed. Inspect the clone.'}
        $base=Invoke-Repo merge-base HEAD $upstream
        if ($base -ne $head) {
            if ((Invoke-Repo rev-parse 'HEAD^') -ne $upstream) {throw 'Remote changed during retry. Review pending commit.'}
            Invoke-Repo push origin HEAD:refs/heads/main
        }
    } else {
        if ((Invoke-Repo merge-base HEAD $upstream) -ne $head) {throw 'Local commits found. Refusing to publish them.'}
        Invoke-Repo merge --ff-only --quiet $upstream
        $folder=Get-Item -LiteralPath (Join-Path $root 'spaces') -Force
        if (!$folder.PSIsContainer -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'Unexpected spaces folder.'}
        $ext=Get-Random -InputObject $extensions
        $target="spaces/blank.$ext"
        $path=Join-Path $root $target
        $old=Get-Item -LiteralPath $path -Force
        if ($old.PSIsContainer -or ($old.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $old.Length -gt 1048576) {throw 'Unexpected sample file.'}
        if ([IO.File]::ReadAllText($path,[Text.Encoding]::ASCII) -match '[^ ]') {throw "Non-space content in $target. Stopping."}
        Invoke-Repo ls-files --error-unmatch -- $target | Out-Null
        [IO.File]::AppendAllText($path,' ',[Text.Encoding]::ASCII)
        $message=(Get-Random -InputObject $messages)+" ($ext)"
        Invoke-Repo add -- $target
        Invoke-Repo commit --quiet -m $message -- $target
        $Day.Pending=Invoke-Repo rev-parse HEAD
        Save-State $plan $Day
        Invoke-Repo push origin HEAD:refs/heads/main
    }
    $head=$Day.Pending
    $Day.Done=$due
    $Day.Pending=''
    Save-State $plan $Day
    Add-Content $log "$(Get-Date -Format s) Push confirmed $head / slot $due"
}
if ($Mode -eq 'Remove') {
    $task=Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction SilentlyContinue
    if ($task) {
        if (!$task.Actions[0].Arguments.Contains($runner)) {throw 'This task belongs to another installation.'}
        Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false
    }
    return
}
$setup=$Mode -in 'Install','Upgrade'
if ($setup) {
    if ($Mode -eq 'Upgrade' -and (Test-Path $config)) {
        $prior=Get-Content -Raw $config | ConvertFrom-Json
        if (!$PSBoundParameters.ContainsKey('Min')) {$Min=$prior.Min}
        if (!$PSBoundParameters.ContainsKey('Max')) {$Max=$prior.Max}
    }
    if ($Min -lt 1 -or $Min -gt $Max -or $Max -gt 24) {throw 'Invalid daily range.'}
    $git=(Get-Command git.exe -CommandType Application).Source
    Check-Repo
    $null=Invoke-Repo var GIT_AUTHOR_IDENT
    $null=Invoke-Repo var GIT_COMMITTER_IDENT
    if ($Mode -eq 'Install') {Invoke-Repo push --dry-run origin HEAD:refs/heads/main}
    $null=New-Item -ItemType Directory -Force -Path $state
} elseif (!(Test-Path $config)) {throw 'Run -Mode Install first.'}
$lock=[IO.File]::Open((Join-Path $state 'lock'),'OpenOrCreate','ReadWrite','None')
try {
    $cfg=if ($setup) {[pscustomobject]@{Min=$Min;Max=$Max;Git=$git}} else {Get-Content -Raw $config | ConvertFrom-Json}
    $git=$cfg.Git
    $now=Get-Date
    $day=if (Test-Path $plan) {Get-Content -Raw $plan | ConvertFrom-Json}
    if ($Mode -eq 'Status') {
        "Daily range $($cfg.Min)-$($cfg.Max). Log $log"
        Get-ScheduledTaskInfo -TaskName $name -TaskPath '\' | Select-Object LastRunTime,NextRunTime,LastTaskResult
        if ($day) {$day; $day.Minutes | ForEach-Object {$now.Date.AddMinutes($_).ToString('HH:mm')}}
        return
    }
    $newDate=(!$day -or $day.Date -ne $now.ToString('yyyy-MM-dd'))
    $initial=(!$day -and $Mode -eq 'Install')
    if ($newDate) {
        $pending=if ($day) {$day.Pending} else {''}
        # A daily wake-up is itself a slot. A late wake-up compresses the day.
        $day=New-Day $now $cfg.Min $cfg.Max ($Mode -ne 'Upgrade')
        $day.Pending=$pending
        if ($Mode -eq 'Upgrade') {
            $day.Done=@($day.Minutes | Where-Object {$_ -le ($now.Hour*60+$now.Minute)}).Count
        }
    }
    if ($setup -or $newDate) {
        $triggers=@(Get-TriggerPlan $day $now $cfg.Max)
        $task=Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction SilentlyContinue
        $argsText='-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+$runner+'" -Mode Run'
        if ($task -and (@($task.Actions).Count -ne 1 -or $task.Actions[0].Arguments -ne $argsText)) {throw 'Task belongs to another installation.'}
        if ($setup) {
            $action=New-ScheduledTaskAction -Execute "$PSHOME\powershell.exe" -Argument $argsText
            $opts=New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 4)
            Copy-Item -LiteralPath $PSCommandPath -Destination $runner -Force
            Save-State $config $cfg
            $null=Register-ScheduledTask -TaskPath '\' -TaskName $name -Action $action -Trigger $triggers -Settings $opts -Description 'Run only at scheduled Gitcommitfidgit check-ins' -Force
        } else {
            if (!$task) {throw 'Scheduled task missing. Run -Mode Upgrade.'}
            $null=Set-ScheduledTask -TaskPath '\' -TaskName $name -Trigger $triggers
        }
        Save-State $plan $day
        Add-Content $log "$(Get-Date -Format s) Installed $($triggers.Count) direct triggers"
    }
    if ($setup) {
        if ($DisableLegacy) {Disable-OldJob}
        $info=Get-ScheduledTaskInfo -TaskPath '\' -TaskName $name
        "Daily range $($cfg.Min)-$($cfg.Max). Next scheduled run $($info.NextRunTime). Log $log"
        if (!$initial) {return}
    }
    $env:GIT_TERMINAL_PROMPT='0'
    $env:GCM_INTERACTIVE='never'
    Run-Day $day $now
} catch {
    Add-Content $log "$(Get-Date -Format s) $($_.Exception.Message)"
    throw
} finally {$lock.Dispose()}
