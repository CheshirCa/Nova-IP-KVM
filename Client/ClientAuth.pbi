; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Caller owns and must clear password bytes. This procedure never persists them.
DeclareModule ClientAuth
  Declare.i Respond(username.s,*password,passwordSize.i,*challenge,challengeSize.i,*proof)
EndDeclareModule
Module ClientAuth
  Procedure.i Respond(username.s,*password,passwordSize.i,*challenge,challengeSize.i,*proof)
    Protected Dim key.a(31)
    Protected Dim name.a(64)
    Protected iterations.i, length.i, ok.i
    If challengeSize<>52 Or Not *password Or passwordSize<1 Or passwordSize>1024 : ProcedureReturn #False : EndIf
    iterations=PeekA(*challenge)*16777216+PeekA(*challenge+1)*65536+PeekA(*challenge+2)*256+PeekA(*challenge+3)
    If iterations<100000 Or iterations>2000000 : ProcedureReturn #False : EndIf
    length=StringByteLength(username,#PB_UTF8)
    If length<1 Or length>64 : ProcedureReturn #False : EndIf
    PokeS(@name(0),username,-1,#PB_UTF8)
    If Authentication::Derive(*password,passwordSize,*challenge+4,16,iterations,@key(0))
      ok=Authentication::Proof(@key(0),@name(0),length,iterations,*challenge+4,*challenge+20,*proof)
    EndIf
    FillMemory(@key(0),32) : FillMemory(@name(0),65)
    ProcedureReturn ok
  EndProcedure
EndModule
