; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Experimental COM callback for Sample Grabber. BufferCB receives borrowed
; sample memory: copy it into LatestFrame before returning; never perform I/O.
; Owner must stop the graph, unregister callback and wait for all COM refs
; before Destroy. DirectShow callback lifetime has not yet been hardware-tested.
DeclareModule SampleCallback
  Structure Object
    *vtable
    refs.l
    *mailbox.LatestFrame::Mailbox
    mutex.i
    sequence.q
    active.i
  EndStructure
  Declare.i Init(*object.Object,*mailbox.LatestFrame::Mailbox)
  Declare.i Destroy(*object.Object)
EndDeclareModule
Module SampleCallback
  Structure Table
    query.i
    addref.i
    release.i
    sample.i
    buffer.i
  EndStructure
  Global table.Table, iidUnknown.GUID, iidSample.GUID
  Procedure.l AddRef(*object.Object)
    Protected result.l
    LockMutex(*object\mutex) : *object\refs+1 : result=*object\refs : UnlockMutex(*object\mutex)
    ProcedureReturn result
  EndProcedure
  Procedure.l Release(*object.Object)
    Protected result.l
    LockMutex(*object\mutex) : *object\refs-1 : result=*object\refs : UnlockMutex(*object\mutex)
    ProcedureReturn result
  EndProcedure
  Procedure.l Query(*object.Object,*iid,*out)
    If Not *out : ProcedureReturn $80004003 : EndIf
    PokeI(*out,0)
    If Not *iid : ProcedureReturn $80004002 : EndIf
    If CompareMemory(*iid,@iidUnknown,16) Or CompareMemory(*iid,@iidSample,16)
      PokeI(*out,*object) : AddRef(*object) : ProcedureReturn 0
    EndIf
    ProcedureReturn $80004002
  EndProcedure
  Procedure.l Sample(*object.Object,time.d,*sample)
    ; Callback mode uses BufferCB, not SampleCB.
    ProcedureReturn $80004001
  EndProcedure
  Procedure.l Buffer(*object.Object,time.d,*data,length.l)
    Protected sequence.q, micros.q
    If Not *object\mutex Or Not *data Or length<1 Or length>LatestFrame::#MaxBytes Or time<0 Or time>9000000000000.0 : ProcedureReturn 0 : EndIf
    LockMutex(*object\mutex)
    If *object\active And *object\sequence<$7FFFFFFFFFFFFFFF
      *object\sequence+1 : sequence=*object\sequence
      micros=time*1000000.0
      LatestFrame::Put(*object\mailbox,*data,length,sequence,micros)
    EndIf
    UnlockMutex(*object\mutex)
    ProcedureReturn 0
  EndProcedure
  Procedure.i Init(*object.Object,*mailbox.LatestFrame::Mailbox)
    If Not *object Or Not *mailbox Or Not *mailbox\mutex Or *object\mutex : ProcedureReturn #False : EndIf
    If CLSIDFromString_(@"{00000000-0000-0000-C000-000000000046}",@iidUnknown)<0 : ProcedureReturn #False : EndIf
    If CLSIDFromString_(@"{0579154A-2B53-4994-B0D0-E773148EFF85}",@iidSample)<0 : ProcedureReturn #False : EndIf
    table\query=@Query() : table\addref=@AddRef() : table\release=@Release()
    table\sample=@Sample() : table\buffer=@Buffer()
    *object\mutex=CreateMutex()
    If Not *object\mutex : ProcedureReturn #False : EndIf
    *object\vtable=@table : *object\refs=1 : *object\mailbox=*mailbox
    *object\sequence=0 : *object\active=#True
    ProcedureReturn #True
  EndProcedure
  Procedure.i Destroy(*object.Object)
    If Not *object Or Not *object\mutex : ProcedureReturn #False : EndIf
    ; Only after graph Stop/unregister and in-flight callback completion.
    LockMutex(*object\mutex)
    If *object\refs<>1 : UnlockMutex(*object\mutex) : ProcedureReturn #False : EndIf
    *object\active=0 : UnlockMutex(*object\mutex)
    FreeMutex(*object\mutex) : *object\mutex=0 : *object\vtable=0 : *object\mailbox=0
    *object\refs=0
    ProcedureReturn #True
  EndProcedure
EndModule
