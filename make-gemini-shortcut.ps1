# Desktop shortcut for the hidden Gemini app (Windows).
# The shortcut points at gemini-station.vbs next to this script and uses the
# scrcpy icon. Set STATION_IP before launching, or edit the default in the vbs.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$desktop = [Environment]::GetFolderPath('Desktop')
$lnk = Join-Path $desktop 'Gemini Station.lnk'
$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut($lnk)
$sc.TargetPath = "$env:WINDIR\System32\wscript.exe"
$sc.Arguments = '"' + (Join-Path $here 'gemini-station.vbs') + '"'
$sc.WorkingDirectory = $here
$sc.IconLocation = (Join-Path $here 'scrcpy\scrcpy.exe') + ',0'
$sc.Description = 'Hidden Gemini app on Yandex Station'
$sc.Save()
"shortcut: $lnk"
"exists: $(Test-Path $lnk)"
