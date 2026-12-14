' Open the hidden Gemini app on the station and make sure the scrcpy
' control window is up. Station IP comes from STATION_IP (default below).
Option Explicit

Dim sh, fso, here, adb, scr, dev
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
here = fso.GetParentFolderName(WScript.ScriptFullName)

dev = sh.ExpandEnvironmentStrings("%STATION_IP%")
If dev = "%STATION_IP%" Or dev = "" Then dev = "192.168.1.50"

adb = """" & here & "\scrcpy\adb.exe"""
scr = """" & here & "\scrcpy\scrcpy.exe""" & " --tcpip=" & dev & ":5555"

' 1) ADB over Wi-Fi
sh.Run adb & " connect " & dev & ":5555", 0, True

' 2) scrcpy window (only if it is not already running)
Dim check
check = "cmd /c tasklist /FI ""IMAGENAME eq scrcpy.exe"" | find /I ""scrcpy.exe"" >nul 2>&1"
If sh.Run(check, 0, True) <> 0 Then
    sh.Run scr & " --no-audio --stay-awake --max-fps 30 --window-title ""Yandex Station Max""", 0, False
    WScript.Sleep 3500
End If

' 3) launch the hidden app on the TV
sh.Run adb & " -s " & dev & ":5555 shell am start -n com.station.gemini/.MainActivity", 0, False
