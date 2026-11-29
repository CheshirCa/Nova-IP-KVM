; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Must run on the one serialized HID worker, never on the network loop.
; Caller releases ordinary input first and checks authorization/video policy.
; Stop callback must become false after disconnect or shutdown.
DeclareModule HIDActions
  #Cancelled=-1000
  Prototype.i ContinueCallback()
  Declare.i Execute(*plan.KVMSequence::Plan, keepGoing.ContinueCallback)
EndDeclareModule
Module HIDActions
  Procedure.i Execute(*plan.KVMSequence::Plan, keepGoing.ContinueCallback)
    Protected i.i, remaining.i, pause.i, result.i, releaseResult.i
    If *plan\count<1 Or *plan\count>10 Or Not keepGoing : ProcedureReturn HIDBridge::#BadArgument : EndIf
    If Not keepGoing() : ProcedureReturn #Cancelled : EndIf
    result=HIDBridge::BeginCapture()
    If result<>HIDBridge::#OK : ProcedureReturn result : EndIf
    For i=0 To *plan\count-1
      If Not keepGoing() : result=#Cancelled : Break : EndIf
      result=HIDBridge::Key(*plan\steps[i]\code,*plan\steps[i]\down,0)
      If result<>HIDBridge::#OK : Break : EndIf
      remaining=*plan\steps[i]\delayMs
      While remaining>0
        If Not keepGoing() : result=#Cancelled : Break : EndIf
        pause=remaining : If pause>10 : pause=10 : EndIf
        Delay(pause) : remaining-pause
      Wend
      If result<>HIDBridge::#OK : Break : EndIf
    Next
    ; This performs individual tracked key-ups and buttons before Clear.
    releaseResult=HIDBridge::EndCapture(0)
    If result=HIDBridge::#OK And releaseResult<>HIDBridge::#OK : result=releaseResult : EndIf
    ProcedureReturn result
  EndProcedure
EndModule
