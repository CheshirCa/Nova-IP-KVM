; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Fixed-capacity queue. On overflow fail closed: discard queued input and let
; the worker release any input already sent. Caller owns worker lifecycle.
DeclareModule HIDQueue
  #Capacity=128
  Structure Command
    kind.i
    first.i
    second.i
  EndStructure
  Structure QueueState
    mutex.i
    head.i
    count.i
    halted.i
    entries.Command[#Capacity]
  EndStructure
  Declare.i Init(*q.QueueState)
  Declare.i Push(*q.QueueState, kind.i, first.i, second.i)
  Declare.i Pop(*q.QueueState, *command.Command)
  Declare Cancel(*q.QueueState)
  Declare.i Halted(*q.QueueState)
  Declare Destroy(*q.QueueState)
EndDeclareModule
Module HIDQueue
  Procedure.i Init(*q.QueueState)
    If *q\mutex : ProcedureReturn #False : EndIf
    *q\head=0 : *q\count=0 : *q\halted=0
    *q\mutex=CreateMutex()
    ProcedureReturn Bool(*q\mutex<>0)
  EndProcedure
  Procedure.i Push(*q.QueueState,kind.i,first.i,second.i)
    Protected position.i, previous.i, x.i, y.i, ok.i
    If Not *q\mutex : ProcedureReturn #False : EndIf
    LockMutex(*q\mutex)
    If Not *q\halted
      ; Consecutive relative moves may be combined without crossing a button
      ; or key event. Keep a bounded sum so the worker can split it later.
      If kind=3 And *q\count>0
        previous=(*q\head+*q\count-1)%#Capacity
        If *q\entries[previous]\kind=kind
          x=*q\entries[previous]\first+first : y=*q\entries[previous]\second+second
          If x>=-32767 And x<=32767 And y>=-32767 And y<=32767
            *q\entries[previous]\first=x : *q\entries[previous]\second=y
            ok=#True
          EndIf
        EndIf
      EndIf
      If Not ok
      If *q\count>=#Capacity
        *q\halted=#True : *q\head=0 : *q\count=0
      Else
        position=(*q\head+*q\count)%#Capacity
        *q\entries[position]\kind=kind
        *q\entries[position]\first=first : *q\entries[position]\second=second
        *q\count+1 : ok=#True
      EndIf
      EndIf
    EndIf
    UnlockMutex(*q\mutex)
    ProcedureReturn ok
  EndProcedure
  Procedure.i Pop(*q.QueueState,*command.Command)
    Protected ok.i
    If Not *q\mutex : ProcedureReturn #False : EndIf
    LockMutex(*q\mutex)
    If Not *q\halted And *q\count>0
      CopyStructure(@*q\entries[*q\head],*command,Command)
      *q\head=(*q\head+1)%#Capacity : *q\count-1 : ok=#True
    EndIf
    UnlockMutex(*q\mutex)
    ProcedureReturn ok
  EndProcedure
  Procedure Cancel(*q.QueueState)
    If Not *q\mutex : ProcedureReturn : EndIf
    LockMutex(*q\mutex)
    *q\halted=#True : *q\head=0 : *q\count=0
    UnlockMutex(*q\mutex)
  EndProcedure
  Procedure.i Halted(*q.QueueState)
    Protected result.i=#True
    If *q\mutex
      LockMutex(*q\mutex) : result=*q\halted : UnlockMutex(*q\mutex)
    EndIf
    ProcedureReturn result
  EndProcedure
  Procedure Destroy(*q.QueueState)
    ; Call only after producer and worker have stopped.
    If *q\mutex : FreeMutex(*q\mutex) : *q\mutex=0 : EndIf
    *q\head=0 : *q\count=0 : *q\halted=#True
  EndProcedure
EndModule
