; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; PeekS(#PB_UTF8) is not documented as rejecting malformed UTF-8. Windows
; MultiByteToWideChar with MB_ERR_INVALID_CHARS validates it before conversion.
DeclareModule Identity
  Declare.i Decode(*bytes, length.i, *name.String)
EndDeclareModule
Module Identity
  Procedure.i Decode(*bytes,length.i,*name.String)
    Protected *wide, count.i, i.i, c.i, valid.i=#True
    *name\s=""
    If Not *bytes Or length<1 Or length>128 : ProcedureReturn #False : EndIf
    *wide=AllocateMemory((length+1)*2)
    If Not *wide : ProcedureReturn #False : EndIf
    count=MultiByteToWideChar_(65001,8,*bytes,length,*wide,length)
    If count<=0
      valid=#False
    Else
      For i=0 To count-1
        c=PeekU(*wide+2*i)
        If c<32 Or (c>=127 And c<=159) : valid=#False : Break : EndIf
      Next
      If valid : *name\s=PeekS(*wide,count,#PB_Unicode) : EndIf
    EndIf
    FreeMemory(*wide)
    ProcedureReturn valid
  EndProcedure
EndModule
