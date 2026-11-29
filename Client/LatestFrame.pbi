; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; A bounded latest-frame mailbox. Producer copies the sample, never performs
; network I/O; consumer copies the newest frame into its own buffer.
DeclareModule LatestFrame
  #MaxBytes=4194284
  Structure Mailbox
    mutex.i
    bytes.i
    length.i
    sequence.q
    timestamp.q
    available.i
    replaced.q
  EndStructure
  Declare.i Init(*box.Mailbox)
  Declare.i Put(*box.Mailbox,*data,length.i,sequence.q,timestamp.q)
  Declare.i Take(*box.Mailbox,*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad)
  Declare Clear(*box.Mailbox)
  Declare.i Replaced(*box.Mailbox)
  Declare Close(*box.Mailbox)
EndDeclareModule
Module LatestFrame
  Procedure.i Init(*box.Mailbox)
    If *box\mutex Or *box\bytes : ProcedureReturn #False : EndIf
    *box\length=0 : *box\sequence=0 : *box\timestamp=0 : *box\available=0 : *box\replaced=0
    *box\bytes=AllocateMemory(#MaxBytes)
    If Not *box\bytes : ProcedureReturn #False : EndIf
    *box\mutex=CreateMutex()
    If Not *box\mutex : FreeMemory(*box\bytes) : *box\bytes=0 : ProcedureReturn #False : EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure.i Put(*box.Mailbox,*data,length.i,sequence.q,timestamp.q)
    If Not *box\mutex Or Not *data Or length<1 Or length>#MaxBytes Or sequence<0 Or timestamp<0 : ProcedureReturn #False : EndIf
    LockMutex(*box\mutex)
    If *box\available : *box\replaced+1 : EndIf
    CopyMemory(*data,*box\bytes,length)
    *box\length=length : *box\sequence=sequence : *box\timestamp=timestamp : *box\available=#True
    UnlockMutex(*box\mutex)
    ProcedureReturn #True
  EndProcedure
  Procedure.i Take(*box.Mailbox,*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad)
    Protected result.i
    If Not *box\mutex Or Not *destination Or Not *length Or Not *sequence Or Not *timestamp Or capacity<1 : ProcedureReturn -1 : EndIf
    LockMutex(*box\mutex)
    If *box\available
      If capacity<*box\length
        result=-1
      Else
        CopyMemory(*box\bytes,*destination,*box\length)
        *length\i=*box\length : *sequence\q=*box\sequence : *timestamp\q=*box\timestamp
        *box\available=#False : result=1
      EndIf
    EndIf
    UnlockMutex(*box\mutex)
    ProcedureReturn result
  EndProcedure
  Procedure Clear(*box.Mailbox)
    If Not *box\mutex : ProcedureReturn : EndIf
    LockMutex(*box\mutex) : *box\available=0 : *box\length=0 : UnlockMutex(*box\mutex)
  EndProcedure
  Procedure.i Replaced(*box.Mailbox)
    Protected n.i
    If Not *box\mutex : ProcedureReturn 0 : EndIf
    LockMutex(*box\mutex) : n=*box\replaced : UnlockMutex(*box\mutex)
    ProcedureReturn n
  EndProcedure
  Procedure Close(*box.Mailbox)
    ; Caller must stop producer and consumer before releasing the mailbox.
    If *box\mutex : FreeMutex(*box\mutex) : *box\mutex=0 : EndIf
    If *box\bytes : FreeMemory(*box\bytes) : *box\bytes=0 : EndIf
    *box\available=0 : *box\length=0
  EndProcedure
EndModule

