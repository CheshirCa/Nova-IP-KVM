; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Build only a plan. The caller must execute on the serialized HID worker,
; check cancellation before every event and release tracked input on failure.
; No serial port or target system is touched by this module.
DeclareModule KVMSequence
  Structure ActionStep
    code.a
    down.a
    delayMs.i
  EndStructure
  Structure Plan
    count.i
    steps.ActionStep[10]
  EndStructure
  Declare.i Build(*plan.Plan, action.i, channel.i)
EndDeclareModule
Module KVMSequence
  Procedure Add(*plan.Plan, code.i, down.i, delayMs.i)
    Protected n.i=*plan\count
    *plan\steps[n]\code=code : *plan\steps[n]\down=down
    *plan\steps[n]\delayMs=delayMs : *plan\count+1
  EndProcedure
  Procedure.i Build(*plan.Plan, action.i, channel.i)
    Protected i.i, code.i
    FillMemory(*plan,SizeOf(Plan))
    If action=1 Or action=2
      If action=1 And channel<>0 : ProcedureReturn #False : EndIf
      If action=2 And (channel<1 Or channel>16) : ProcedureReturn #False : EndIf
      For i=1 To 3
        Add(*plan,77,1,100) : Add(*plan,77,0,100)
      Next
      If action=2
        *plan\steps[5]\delayMs+300
        code=ChannelMapping::KeyCode(channel)
        Add(*plan,code,1,100) : Add(*plan,code,0,100)
        Add(*plan,37,1,100) : Add(*plan,37,0,0)
      EndIf
    ElseIf action=3 And channel=0
      Add(*plan,77,1,50) : Add(*plan,79,1,50) : Add(*plan,70,1,50)
      Add(*plan,70,0,50) : Add(*plan,79,0,50) : Add(*plan,77,0,0)
    Else
      ProcedureReturn #False
    EndIf
    ProcedureReturn #True
  EndProcedure
EndModule

