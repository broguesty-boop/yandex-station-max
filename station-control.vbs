' Yandex Station Max - remote screen + control (scrcpy wrapper)
' Runs silently: connects ADB over Wi-Fi, wakes the screen, opens scrcpy.
' Station IP comes from STATION_IP (default below).
Option Explicit

Dim sh, fso, here, adb, scr, dev
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
here = fso.GetParentFolderName(WScript.ScriptFullName)
sh.CurrentDirectory = here & "\scrcpy"

dev = sh.ExpandEnvironmentStrings("%STATION_IP%")
If dev = "%STATION_IP%" Or dev = "" Then dev = "192.168.1.50"

adb = """" & here & "\scrcpy\adb.exe"""
scr = """" & here & "\scrcpy\scrcpy.exe"""

' 1) make sure the ADB server knows the device (errors are ignored; scrcpy retries)
sh.Run adb & " connect " & dev & ":5555", 0, True
' 2) wake the screen so the stream is not black
sh.Run adb & " -s " & dev & ":5555 shell input keyevent 224", 0, True
' 3) start scrcpy with a hidden console; the video window shows normally
sh.Run scr & " --tcpip=" & dev & ":5555 --no-audio --stay-awake --max-fps 30" & _
        " --window-title ""Yandex Station Max""", 0, False
