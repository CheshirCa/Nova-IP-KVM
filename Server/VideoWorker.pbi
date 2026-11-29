; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; One capture worker owns the DirectShow COM apartment from Start to Stop.
; Caller must stop the sender before requesting Stop, then Join the worker.
DeclareModule VideoWorker
  Enumeration 0
    #Stopped
    #Starting
    #Running
    #Failed
  EndEnumeration
  Structure Worker
    mutex.i
    thread.i
    state.i
    stopRequested.i
    finished.i
    cleanupFailed.i
    device.s
    width.i
    height.i
    fps.i
    error.s
  EndStructure
  Declare.i Start(*worker.Worker,device.s,width.i,height.i,fps.i)
  Declare RequestStop(*worker.Worker)
  Declare.i State(*worker.Worker)
  Declare.i Finished(*worker.Worker)
  Declare.i CleanupFailed(*worker.Worker)
  Declare.s ErrorText(*worker.Worker)
  Declare.i Join(*worker.Worker)
EndDeclareModule
Module VideoWorker
  Procedure.i IsStopping(*worker.Worker)
    Protected value.i
    LockMutex(*worker\mutex) : value=*worker\stopRequested : UnlockMutex(*worker\mutex)
    ProcedureReturn value
  EndProcedure
  Procedure Main(*worker.Worker)
    Protected started.i, stopped.i, status.i, message.s
    If Not IsStopping(*worker)
      started=ServerVideo::Start(*worker\device,*worker\width,*worker\height,*worker\fps)
      If Not started : message=ServerVideo::ErrorText() : EndIf
    EndIf
    LockMutex(*worker\mutex)
    If started : *worker\state=#Running
    ElseIf *worker\stopRequested : *worker\state=#Stopped
    Else : *worker\state=#Failed : *worker\error=message : EndIf
    UnlockMutex(*worker\mutex)
    If started
      While Not IsStopping(*worker) : Delay(5) : Wend
      stopped=ServerVideo::Stop()
      If Not stopped : message=ServerVideo::ErrorText() : EndIf
    Else
      stopped=ServerVideo::Stop()
      If Not stopped : message=ServerVideo::ErrorText() : EndIf
    EndIf
    LockMutex(*worker\mutex)
    If Not stopped : *worker\state=#Failed : *worker\error=message : *worker\cleanupFailed=1
    ElseIf started : *worker\state=#Stopped : EndIf
    *worker\finished=#True
    UnlockMutex(*worker\mutex)
  EndProcedure
  Procedure.i Start(*worker.Worker,device.s,width.i,height.i,fps.i)
    If *worker\thread Or *worker\mutex : ProcedureReturn #False : EndIf
    *worker\mutex=CreateMutex()
    If Not *worker\mutex : ProcedureReturn #False : EndIf
    *worker\device=device : *worker\width=width : *worker\height=height : *worker\fps=fps
    *worker\state=#Starting : *worker\stopRequested=0 : *worker\finished=0 : *worker\cleanupFailed=0 : *worker\error=""
    *worker\thread=CreateThread(@Main(),*worker)
    If Not *worker\thread
      FreeMutex(*worker\mutex) : *worker\mutex=0 : *worker\device="" : ProcedureReturn #False
    EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure RequestStop(*worker.Worker)
    If *worker\mutex
      LockMutex(*worker\mutex) : *worker\stopRequested=#True : UnlockMutex(*worker\mutex)
    EndIf
  EndProcedure
  Procedure.i State(*worker.Worker)
    Protected value.i=#Failed
    If *worker\mutex
      LockMutex(*worker\mutex) : value=*worker\state : UnlockMutex(*worker\mutex)
    EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.i Finished(*worker.Worker)
    Protected value.i=#True
    If *worker\mutex
      LockMutex(*worker\mutex) : value=*worker\finished : UnlockMutex(*worker\mutex)
    EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.i CleanupFailed(*worker.Worker)
    Protected value.i
    If *worker\mutex
      LockMutex(*worker\mutex) : value=*worker\cleanupFailed : UnlockMutex(*worker\mutex)
    EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.s ErrorText(*worker.Worker)
    Protected value.s
    If *worker\mutex
      LockMutex(*worker\mutex) : value=*worker\error : UnlockMutex(*worker\mutex)
    EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.i Join(*worker.Worker)
    Protected state.i
    If Not *worker\thread Or Not Finished(*worker) : ProcedureReturn #False : EndIf
    WaitThread(*worker\thread) : *worker\thread=0
    state=*worker\state
    FreeMutex(*worker\mutex) : *worker\mutex=0 : *worker\device="" : *worker\error=""
    ProcedureReturn Bool(state=#Stopped)
  EndProcedure
EndModule
