; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Log only fixed diagnostic text, username and peer address: no key events,
; challenges, verifier keys, passwords, session tokens or frame contents.
DeclareModule ServerLog
  Structure Settings
    enabled.i
    path.s
    maxBytes.i
    backups.i
  EndStructure
  Declare.i Write(*settings.Settings, text.s)
EndDeclareModule
Module ServerLog
  Procedure.i Write(*settings.Settings,text.s)
    Protected f.i, i.i, old.s, new.s, ok.i, line.s, size.q
    If Not *settings\enabled : ProcedureReturn #True : EndIf
    If *settings\path="" Or *settings\maxBytes<65536 Or *settings\backups<1 Or *settings\backups>20 : ProcedureReturn #False : EndIf
    ; Bound both log record and file growth.
    If StringByteLength(text,#PB_UTF8)>1024 : ProcedureReturn #False : EndIf
    line=FormatDate("%yyyy-%mm-%dd %hh:%ii:%ss",Date())+" "+text
    size=FileSize(*settings\path)
    If size>=0 And size+StringByteLength(line,#PB_UTF8)+2>*settings\maxBytes
      old=*settings\path+"."+Str(*settings\backups)
      If FileSize(old)>=0 And Not DeleteFile(old) : ProcedureReturn #False : EndIf
      For i=*settings\backups-1 To 1 Step -1
        old=*settings\path+"."+Str(i) : new=*settings\path+"."+Str(i+1)
        If FileSize(old)>=0 And Not RenameFile(old,new) : ProcedureReturn #False : EndIf
      Next
      If Not RenameFile(*settings\path,*settings\path+".1") : ProcedureReturn #False : EndIf
    EndIf
    f=OpenFile(#PB_Any,*settings\path,#PB_File_Append | #PB_File_NoBuffering | #PB_UTF8)
    If Not f : ProcedureReturn #False : EndIf
    ok=WriteStringN(f,line,#PB_UTF8)
    CloseFile(f)
    ProcedureReturn ok
  EndProcedure
EndModule
