' Store restart - kill the hung YaOS Store (it is a protected package:
' "am force-stop" is ignored and the shell user cannot kill it) and start it
' again. Needs root SSH, key path from STATION_KEY (default below).
Option Explicit

Dim sh, fso, here, dev, key, cmd
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
here = fso.GetParentFolderName(WScript.ScriptFullName)

dev = sh.ExpandEnvironmentStrings("%STATION_IP%")
If dev = "%STATION_IP%" Or dev = "" Then dev = "192.168.1.50"
key = sh.ExpandEnvironmentStrings("%STATION_KEY%")
If key = "%STATION_KEY%" Or key = "" Then key = here & "\id_station"

cmd = """%WINDIR%\System32\OpenSSH\ssh.exe"" -p 2222" & _
      " -i """ & key & """" & _
      " -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL" & _
      " -o ConnectTimeout=8 root@" & dev & _
      " ""sh /data/local/tmp/store-fix.sh restart"""

sh.Run cmd, 0, True
