; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Stage 1 configuration subset. No devices or sockets are opened here.
DeclareModule ServerConfig
  Structure Config
    bindAddress.s
    controlPort.i
    videoPort.i
    maxClients.i
    heartbeatIntervalMs.i
    heartbeatTimeoutMs.i
    videoDevice.s
    videoFormat.s
    width.i
    height.i
    fps.i
    hidPort.s
    baudRate.i
    channelCount.i
    channelNames.s[17]
    usersFile.s
    logEnabled.i
    logFile.s
    logMaxBytes.i
    logBackups.i
  EndStructure
  Declare.i Load(path.s, *cfg.Config)
  Declare.i PackChannels(*cfg.Config, *output, capacity.i)
EndDeclareModule
Module ServerConfig
  Procedure.i PackChannels(*cfg.Config, *output, capacity.i)
    Protected i.i, length.i, pos.i=1, count.i
    If capacity < 1 : ProcedureReturn -1 : EndIf
    For i=1 To 16
      length=StringByteLength(*cfg\channelNames[i],#PB_UTF8)
      If length > 128 : ProcedureReturn -1 : EndIf
      If length
        If pos + 2 + length > capacity : ProcedureReturn -1 : EndIf
        PokeA(*output+pos,i) : PokeA(*output+pos+1,length) : pos+2
        ; Allocate one spare byte for PokeS's terminator, but do not send it.
        If pos + length >= capacity : ProcedureReturn -1 : EndIf
        PokeS(*output+pos,*cfg\channelNames[i],-1,#PB_UTF8) : pos+length
        count+1
      EndIf
    Next
    PokeA(*output,count)
    ProcedureReturn pos
  EndProcedure
  Procedure.i Load(path.s, *cfg.Config)
    Protected text.s, i.i, j.i, c.i
    If Not OpenPreferences(path, 0, #PB_UTF8) : ProcedureReturn #False : EndIf
    PreferenceGroup("Server")
    *cfg\bindAddress = Trim(ReadPreferenceString("BindAddress", ""))
    *cfg\controlPort = ReadPreferenceLong("ControlPort", -1)
    *cfg\videoPort = ReadPreferenceLong("VideoPort", -1)
    *cfg\maxClients = ReadPreferenceLong("MaxClients", -1)
    *cfg\heartbeatIntervalMs = ReadPreferenceLong("HeartbeatIntervalMs", -1)
    *cfg\heartbeatTimeoutMs = ReadPreferenceLong("HeartbeatTimeoutMs", -1)
    PreferenceGroup("Video")
    *cfg\videoDevice = Trim(ReadPreferenceString("Device", ""))
    *cfg\videoFormat = ReadPreferenceString("Format", "")
    *cfg\width = ReadPreferenceLong("Width", -1)
    *cfg\height = ReadPreferenceLong("Height", -1)
    *cfg\fps = ReadPreferenceLong("FPS", -1)
    PreferenceGroup("HID")
    *cfg\hidPort = Trim(ReadPreferenceString("Port", ""))
    *cfg\baudRate = ReadPreferenceLong("BaudRate", -1)
    PreferenceGroup("KVM")
    *cfg\channelCount = ReadPreferenceLong("Channels", -1)
    PreferenceGroup("Channels")
    For i=1 To 16
      *cfg\channelNames[i] = Trim(ReadPreferenceString(Str(i), ""))
    Next
    PreferenceGroup("Auth")
    *cfg\usersFile = Trim(ReadPreferenceString("UsersFile", ""))
    PreferenceGroup("Logging")
    *cfg\logEnabled = ReadPreferenceLong("Enabled", -1)
    *cfg\logFile = Trim(ReadPreferenceString("File", ""))
    *cfg\logMaxBytes = ReadPreferenceLong("MaxBytes", -1)
    *cfg\logBackups = ReadPreferenceLong("Backups", -1)
    ClosePreferences()
    If *cfg\bindAddress = "" Or *cfg\controlPort < 1 Or *cfg\controlPort > 65535 Or *cfg\videoPort < 1 Or *cfg\videoPort > 65535 Or *cfg\controlPort = *cfg\videoPort : ProcedureReturn #False : EndIf
    If *cfg\maxClients <> 1 Or *cfg\heartbeatIntervalMs < 500 Or *cfg\heartbeatIntervalMs > 5000 : ProcedureReturn #False : EndIf
    If *cfg\heartbeatTimeoutMs < 2000 Or *cfg\heartbeatTimeoutMs > 30000 Or *cfg\heartbeatTimeoutMs < 3 * *cfg\heartbeatIntervalMs : ProcedureReturn #False : EndIf
    If *cfg\videoDevice = "" Or *cfg\videoFormat <> "MJPG" Or *cfg\width < 1 Or *cfg\width > 8192 Or *cfg\height < 1 Or *cfg\height > 8192 Or *cfg\width * *cfg\height > 33554432 Or *cfg\fps < 1 Or *cfg\fps > 120 : ProcedureReturn #False : EndIf
    If UCase(Left(*cfg\hidPort,3)) <> "COM" Or Len(*cfg\hidPort)<4 Or *cfg\baudRate<>115200 Or *cfg\channelCount<>16 Or *cfg\usersFile="" : ProcedureReturn #False : EndIf
    For i=4 To Len(*cfg\hidPort)
      c=Asc(Mid(*cfg\hidPort,i,1))
      If c<48 Or c>57 : ProcedureReturn #False : EndIf
    Next
    If ( *cfg\logEnabled<>0 And *cfg\logEnabled<>1 ) Or *cfg\logFile="" Or *cfg\logMaxBytes<65536 Or *cfg\logMaxBytes>1073741824 Or *cfg\logBackups<1 Or *cfg\logBackups>20 : ProcedureReturn #False : EndIf
    For i=1 To 16
      text=*cfg\channelNames[i]
      If StringByteLength(text,#PB_UTF8)>128 : ProcedureReturn #False : EndIf
      For j=1 To Len(text)
        c=Asc(Mid(text,j,1))
        If c<32 Or (c>=127 And c<=159) : ProcedureReturn #False : EndIf
      Next
    Next
    ProcedureReturn #True
  EndProcedure
EndModule
