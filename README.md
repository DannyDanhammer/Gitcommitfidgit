# Gitcommitfidgit

Windows Task Scheduler runs a small Git check-in job. It chooses **3–5 pushes per local calendar day**, each at a random time in a different part of the day. Each check-in picks one of 20 files in `spaces/`, appends one ASCII space and chooses a playful message. The .exe sample is plain spaces and cannot run. No sample is executed. The five original files stay intact.

Edit `$messages` in Gitcommitfidgit.ps1 to change the captions and reinstall to refresh the scheduled copy. Git uses your configured author identity. Check that the email is associated with your GitHub account.

## Install and start

Use Windows PowerShell 5.1 with Git for Windows, a configured Git name and email, and permission to push to this repository. The first Git operation may open a sign-in window. Check your Git identity before publishing to a public repository. Disable any old task running RunFreeMoney.bat or FreeMoney.sh to avoid extra pushes.

Run once in PowerShell. The command creates a dedicated clone and stops if that folder already exists.

```powershell
$d="$env:LOCALAPPDATA\Gitcommitfidgit"; git clone https://github.com/DannyDanhammer/Gitcommitfidgit.git "$d"; if ($LASTEXITCODE -eq 0) { powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$d\Gitcommitfidgit.ps1" -Mode Install }
```

The first check-in runs immediately and counts toward today's total. A late installation can shorten the first day. The task checks every five minutes while you are signed in. Keep the PC on and online. Sleep, sign-out, unavailable credentials and network failures can reduce the total. A missed group of slots produces at most one catch-up push when the job resumes.

## Change the range

For example, to schedule 4–6 per day, run the following. Reinstalling keeps today's plan and updates the range for the next day. Use equal numbers for a fixed count. Both values must be between 1 and 24.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Gitcommitfidgit\Gitcommitfidgit.ps1" -Mode Install -Min 4 -Max 6
```

## Check or stop

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Gitcommitfidgit\Gitcommitfidgit.ps1" -Mode Status
```

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Gitcommitfidgit\Gitcommitfidgit.ps1" -Mode Remove
```

Remove unregisters the task and keeps the clone and history. The task is named `Gitcommitfidgit-Daily`. Its installed script, plan, settings and activity.log live under `.git\fidgit` in the dedicated clone. Review script changes before reinstalling to update the scheduled copy.

Keep edits in a separate working clone. The job stops for a dirty working tree, unexpected local commits or a changed remote during a retry. It never force-pushes. A failed push retains the pending commit for retry. If the task stalls, inspect activity.log and run Status before changing anything.
