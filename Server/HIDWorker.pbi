; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Serializes HID commands away from the network event loop.
; Start only after authorization and explicit device ownership by the caller.
; When Stop is requested, call Finished without blocking the network loop;
; only then Join and close the device. One worker owns one open bridge.
DeclareModule HIDWorker
  Enumeration 1
    #Key
    #Button
    #Move
    #Wheel
    #Action
  EndEnumeration
  Structure Worker
    queue.HIDQueue::QueueState
    statusMutex.i
    thread.i
    finished.i
    error.i
    actionPending.i
    actionReady.i
    actionResult.i
  EndStructure
  Declare.i Start(*worker.Worker)
  Declare.i Enqueue(*worker.Worker,kind.i,first.i,second.i)
  Declare.i SubmitAction(*worker.Worker, action.i, channel.i)
  Declare.i TakeAction(*worker.Worker, *result.Integer)
  Declare Stop(*worker.Worker)
  Declare.i Finished(*worker.Worker)
  Declare.i Join(*worker.Worker)
EndDeclareModule
Module HIDWorker
  Global *currentWorker.Worker
  Procedure.i ContinueAction()
    If Not *currentWorker : ProcedureReturn #False : EndIf
    ProcedureReturn Bool(Not HIDQueue::Halted(@*currentWorker\queue))
  EndProcedure
  Procedure WorkerMain(*worker.Worker)
    Protected command.HIDQueue::Command, plan.KVMSequence::Plan, result.i, releaseResult.i, dx.i, dy.i
    result=HIDBridge::BeginCapture()
    If result=HIDBridge::#OK
      While Not HIDQueue::Halted(@*worker\queue)
        If HIDQueue::Pop(@*worker\queue,@command)
          Select command\kind
            Case #Key : result=HIDBridge::Key(command\first,command\second,0)
            Case #Button : result=HIDBridge::Button(command\first,command\second,0)
            Case #Move
              ; The queue merges adjacent moves; the bridge accepts signed
              ; deltas only in the range -127..127 per packet.
              While command\first Or command\second
                If HIDQueue::Halted(@*worker\queue) : Break : EndIf
                dx=command\first : dy=command\second
                If dx>127 : dx=127 : ElseIf dx< -127 : dx=-127 : EndIf
                If dy>127 : dy=127 : ElseIf dy< -127 : dy=-127 : EndIf
                result=HIDBridge::Move(dx,dy,0)
                If result<>HIDBridge::#OK : Break : EndIf
                command\first-dx : command\second-dy
              Wend
            Case #Wheel : result=HIDBridge::Wheel(command\first,0)
            Case #Action
              ; Release any ordinary held keys before a special sequence.
              result=HIDBridge::EndCapture(0)
              If result=HIDBridge::#OK
                If KVMSequence::Build(@plan,command\first,command\second)
                  result=HIDActions::Execute(@plan,@ContinueAction())
                Else
                  result=HIDBridge::#BadArgument
                EndIf
              EndIf
              If result=HIDBridge::#OK And Not HIDQueue::Halted(@*worker\queue)
                result=HIDBridge::BeginCapture()
              ElseIf result=HIDBridge::#OK
                result=HIDActions::#Cancelled
              EndIf
              LockMutex(*worker\statusMutex)
              *worker\actionResult=result : *worker\actionReady=#True
              UnlockMutex(*worker\statusMutex)
            Default : result=HIDBridge::#BadArgument
          EndSelect
          If result<>HIDBridge::#OK : HIDQueue::Cancel(@*worker\queue) : Break : EndIf
        Else
          Delay(2)
        EndIf
      Wend
      releaseResult=HIDBridge::EndCapture(0)
      ; The action executor may already have closed capture on cancellation.
      If result=HIDBridge::#OK And releaseResult<>HIDBridge::#OK : result=releaseResult : EndIf
    Else
      HIDQueue::Cancel(@*worker\queue)
    EndIf
    LockMutex(*worker\statusMutex)
    *worker\error=result : *worker\finished=#True
    UnlockMutex(*worker\statusMutex)
  EndProcedure
  Procedure.i Start(*worker.Worker)
    If *worker\thread Or *worker\statusMutex Or *currentWorker : ProcedureReturn #False : EndIf
    If Not HIDQueue::Init(@*worker\queue) : ProcedureReturn #False : EndIf
    *worker\statusMutex=CreateMutex()
    If Not *worker\statusMutex : HIDQueue::Destroy(@*worker\queue) : ProcedureReturn #False : EndIf
    *worker\finished=0 : *worker\error=0 : *worker\actionPending=0 : *worker\actionReady=0
    *currentWorker=*worker
    *worker\thread=CreateThread(@WorkerMain(),*worker)
    If Not *worker\thread
      *currentWorker=0 : FreeMutex(*worker\statusMutex) : *worker\statusMutex=0 : HIDQueue::Destroy(@*worker\queue)
      ProcedureReturn #False
    EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure.i Enqueue(*worker.Worker,kind.i,first.i,second.i)
    If kind<#Key Or kind>#Wheel : ProcedureReturn #False : EndIf
    ProcedureReturn HIDQueue::Push(@*worker\queue,kind,first,second)
  EndProcedure
  Procedure.i SubmitAction(*worker.Worker,action.i,channel.i)
    Protected ok.i
    If Not *worker\statusMutex : ProcedureReturn #False : EndIf
    LockMutex(*worker\statusMutex)
    If Not *worker\actionPending
      *worker\actionPending=#True : *worker\actionReady=#False
      ok=HIDQueue::Push(@*worker\queue,#Action,action,channel)
      If Not ok : *worker\actionPending=#False : EndIf
    EndIf
    UnlockMutex(*worker\statusMutex)
    ProcedureReturn ok
  EndProcedure
  Procedure.i TakeAction(*worker.Worker,*result.Integer)
    Protected ready.i
    If Not *worker\statusMutex : ProcedureReturn #False : EndIf
    LockMutex(*worker\statusMutex)
    If *worker\actionReady
      *result\i=*worker\actionResult : *worker\actionReady=#False : *worker\actionPending=#False : ready=#True
    EndIf
    UnlockMutex(*worker\statusMutex)
    ProcedureReturn ready
  EndProcedure
  Procedure Stop(*worker.Worker)
    HIDQueue::Cancel(@*worker\queue)
  EndProcedure
  Procedure.i Finished(*worker.Worker)
    Protected finished.i
    If Not *worker\statusMutex : ProcedureReturn #True : EndIf
    LockMutex(*worker\statusMutex) : finished=*worker\finished : UnlockMutex(*worker\statusMutex)
    ProcedureReturn finished
  EndProcedure
  Procedure.i Join(*worker.Worker)
    Protected result.i
    If Not *worker\thread Or Not Finished(*worker) : ProcedureReturn -1 : EndIf
    WaitThread(*worker\thread) : *worker\thread=0 : *currentWorker=0
    result=*worker\error
    HIDQueue::Destroy(@*worker\queue)
    FreeMutex(*worker\statusMutex) : *worker\statusMutex=0
    ProcedureReturn result
  EndProcedure
EndModule
