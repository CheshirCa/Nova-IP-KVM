; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Decision layer. The test bypass is a compile-time constant, never an INI or
; network option. Do not use this test constant in an operational build.
DeclareModule ControlPolicy
  Enumeration 1
    #Release
    #Capture
    #OrdinaryDown
    #OrdinaryUp
    #OSD
    #Channel
    #CAD
  EndEnumeration
  Declare.i Allowed(authenticated.i,hidReady.i,framesReady.i,captured.i,command.i,confirmed.i)
  Declare.i TestMode()
EndDeclareModule
Module ControlPolicy
  CompilerIf Defined(KVMDevHID,#PB_Constant)
    #TestModeEnabled=1
  CompilerElse
    #TestModeEnabled=0
  CompilerEndIf
  Procedure.i TestMode()
    ProcedureReturn #TestModeEnabled
  EndProcedure
  Procedure.i Allowed(authenticated.i,hidReady.i,framesReady.i,captured.i,command.i,confirmed.i)
    If Not authenticated : ProcedureReturn #False : EndIf
    If command=#Release : ProcedureReturn #True : EndIf
    ; A key-up is allowed after capture loss if the bridge is still available.
    If command=#OrdinaryUp : ProcedureReturn Bool(hidReady) : EndIf
    If Not hidReady : ProcedureReturn #False : EndIf
    Select command
      Case #Channel
        ProcedureReturn Bool(framesReady Or confirmed)
      Case #Capture
        ProcedureReturn Bool(framesReady Or #TestModeEnabled)
      Case #OrdinaryDown
        ProcedureReturn Bool(captured And (framesReady Or #TestModeEnabled))
      Case #OSD, #CAD
        ProcedureReturn Bool(framesReady Or #TestModeEnabled)
    EndSelect
    ProcedureReturn #False
  EndProcedure
EndModule
