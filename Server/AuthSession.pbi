; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Authentication state only; caller validates UTF-8 and serializes access.
; The fake-user secret changes per server process and is never transmitted.
DeclareModule AuthSession
  Structure AuthContext
    fakeSecret.a[32]
    ready.i
  EndStructure
  Structure Attempt
    name.s
    known.i
    active.i
    expires.q
    iterations.i
    salt.a[16]
    challenge.a[32]
    key.a[32]
  EndStructure
  Declare.i Init(*context.AuthContext)
  Declare.i Begin(*context.AuthContext, *store.UserStore::Store, name.s, now.q, *attempt.Attempt)
  Declare.i Verify(*attempt.Attempt, *proof, now.q)
  Declare Clear(*attempt.Attempt)
EndDeclareModule
Module AuthSession
  Procedure Clear(*attempt.Attempt)
    *attempt\name="" : *attempt\known=0 : *attempt\active=0 : *attempt\expires=0 : *attempt\iterations=0
    FillMemory(@*attempt\salt[0],16) : FillMemory(@*attempt\challenge[0],32) : FillMemory(@*attempt\key[0],32)
  EndProcedure
  Procedure.i Init(*context.AuthContext)
    *context\ready=Authentication::RandomBytes(@*context\fakeSecret[0],32)
    ProcedureReturn *context\ready
  EndProcedure
  Procedure.i Begin(*context.AuthContext,*store.UserStore::Store,name.s,now.q,*attempt.Attempt)
    Protected i.i, length.i, index.i
    Protected Dim authInput.a(65)
    Protected Dim digest.a(31)
    Clear(*attempt)
    length=StringByteLength(name,#PB_UTF8)
    If Not *context\ready Or length<1 Or length>64 Or now<0 : ProcedureReturn #False : EndIf
    PokeS(@authInput(1),name,-1,#PB_UTF8)
    index=UserStore::Find(*store,name)
    If index>=0
      *attempt\known=#True
      *attempt\iterations=*store\users[index]\iterations
      CopyMemory(@*store\users[index]\salt[0],@*attempt\salt[0],16)
      CopyMemory(@*store\users[index]\key[0],@*attempt\key[0],32)
    Else
      ; Stable dummy parameters within this process reduce username disclosure.
      authInput(0)=1
      If Not Authentication::Hmac(@*context\fakeSecret[0],32,@authInput(0),length+1,@digest(0)) : ProcedureReturn #False : EndIf
      CopyMemory(@digest(0),@*attempt\salt[0],16)
      authInput(0)=2
      If Not Authentication::Hmac(@*context\fakeSecret[0],32,@authInput(0),length+1,@*attempt\key[0]) : Clear(*attempt) : ProcedureReturn #False : EndIf
      *attempt\iterations=600000
    EndIf
    FillMemory(@authInput(0),66) : FillMemory(@digest(0),32)
    If Not Authentication::RandomBytes(@*attempt\challenge[0],32) : Clear(*attempt) : ProcedureReturn #False : EndIf
    *attempt\name=name : *attempt\expires=now+30000 : *attempt\active=#True
    ProcedureReturn #True
  EndProcedure
  Procedure.i Verify(*attempt.Attempt,*proof,now.q)
    Protected Dim nameBytes.a(64)
    Protected Dim expected.a(31)
    Protected length.i, i.i, difference.i, ok.i
    If Not *attempt\active : ProcedureReturn #False : EndIf
    *attempt\active=#False ; a challenge is consumed even if verification fails
    If now<0 Or now>=*attempt\expires : Clear(*attempt) : ProcedureReturn #False : EndIf
    length=StringByteLength(*attempt\name,#PB_UTF8)
    PokeS(@nameBytes(0),*attempt\name,-1,#PB_UTF8)
    If Authentication::Proof(@*attempt\key[0],@nameBytes(0),length,*attempt\iterations,@*attempt\salt[0],@*attempt\challenge[0],@expected(0))
      For i=0 To 31 : difference | expected(i) ! PeekA(*proof+i) : Next
      ok=Bool(difference=0 And *attempt\known)
    EndIf
    FillMemory(@nameBytes(0),65) : FillMemory(@expected(0),32) : Clear(*attempt)
    ProcedureReturn ok
  EndProcedure
EndModule
