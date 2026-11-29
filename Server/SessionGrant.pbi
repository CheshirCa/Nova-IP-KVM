; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Shared control/video session binding. Callers synchronize lifetime by joining
; the video worker before Destroy. Token is never written to disk or logs.
DeclareModule SessionGrant
  Structure State
    mutex.i
    active.i
    generation.q
    token.a[32]
    video.i
  EndStructure
  Declare.i Init(*s.State)
  Declare.i Activate(*s.State,*token)
  Declare Revoke(*s.State)
  Declare.i Reserve(*s.State,*token,video.i,*generation.Quad)
  Declare.i Current(*s.State,generation.q,video.i)
  Declare Release(*s.State,generation.q,video.i)
  Declare Destroy(*s.State)
EndDeclareModule
Module SessionGrant
  Procedure.i Init(*s.State)
    If *s\mutex : ProcedureReturn #False : EndIf
    *s\mutex=CreateMutex()
    ProcedureReturn Bool(*s\mutex<>0)
  EndProcedure
  Procedure.i Activate(*s.State,*token)
    Protected ok.i
    If Not *s\mutex Or Not *token : ProcedureReturn #False : EndIf
    LockMutex(*s\mutex)
    If Not *s\active And *s\generation<$7FFFFFFFFFFFFFFF
      *s\generation+1 : CopyMemory(*token,@*s\token[0],32)
      *s\video=0 : *s\active=#True : ok=#True
    EndIf
    UnlockMutex(*s\mutex)
    ProcedureReturn ok
  EndProcedure
  Procedure Revoke(*s.State)
    If Not *s\mutex : ProcedureReturn : EndIf
    LockMutex(*s\mutex)
    *s\active=0 : *s\video=0 : FillMemory(@*s\token[0],32)
    UnlockMutex(*s\mutex)
  EndProcedure
  Procedure.i Reserve(*s.State,*token,video.i,*generation.Quad)
    Protected i.i, difference.i, ok.i
    If Not *s\mutex Or Not *token Or Not video Or Not *generation : ProcedureReturn #False : EndIf
    LockMutex(*s\mutex)
    For i=0 To 31 : difference | PeekA(*token+i) ! *s\token[i] : Next
    If *s\active And Not *s\video And difference=0
      *s\video=video : *generation\q=*s\generation : ok=#True
    EndIf
    UnlockMutex(*s\mutex)
    ProcedureReturn ok
  EndProcedure
  Procedure.i Current(*s.State,generation.q,video.i)
    Protected ok.i
    If Not *s\mutex : ProcedureReturn #False : EndIf
    LockMutex(*s\mutex)
    ok=Bool(*s\active And *s\generation=generation And *s\video=video And video<>0)
    UnlockMutex(*s\mutex)
    ProcedureReturn ok
  EndProcedure
  Procedure Release(*s.State,generation.q,video.i)
    If Not *s\mutex : ProcedureReturn : EndIf
    LockMutex(*s\mutex)
    If *s\generation=generation And *s\video=video : *s\video=0 : EndIf
    UnlockMutex(*s\mutex)
  EndProcedure
  Procedure Destroy(*s.State)
    ; The video listener must already be joined.
    If *s\mutex
      Revoke(*s) : FreeMutex(*s\mutex) : *s\mutex=0
    EndIf
  EndProcedure
EndModule
