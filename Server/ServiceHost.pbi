; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; SCM integration. PureBasic has no service lifecycle library; WinAPI is needed.
; The control handler only changes state and signals the server owner.
DeclareModule ServiceHost
  Prototype.i ServerEntry(config.s)
  Declare.i Dispatch(name.s, config.s, entry.ServerEntry)
  Declare.i Stopping()
  Declare.i Ready()
  Declare StopPending()
  CompilerIf Defined(KVMServiceTest,#PB_Constant)
    Declare.i TestStart()
    Declare TestStop()
    Declare TestClose()
  CompilerEndIf
EndDeclareModule
Module ServiceHost
  Import "Advapi32.lib"
    RegisterServiceCtrlHandlerExW(*name,*handler,*context)
    SetServiceStatus(handle,*status)
    StartServiceCtrlDispatcherW(*table)
  EndImport
  Structure Status
    serviceType.l : currentState.l : controlsAccepted.l : win32ExitCode.l
    serviceSpecificExitCode.l : checkPoint.l : waitHint.l
  EndStructure
  Structure TableEntry
    name.i : procedure.i
  EndStructure
  Global serviceName.s, configPath.s, statusHandle.i, stopEvent.i, stateMutex.i
  Global status.Status, stopping.l, testing.i, serverEntry.ServerEntry
  Procedure Report(state.i,exitCode.i)
    If Not statusHandle : ProcedureReturn : EndIf
    status\serviceType=$10 : status\currentState=state
    status\controlsAccepted=0 : status\win32ExitCode=0 : status\serviceSpecificExitCode=0
    status\checkPoint=0 : status\waitHint=0
    If state=4 : status\controlsAccepted=5 : EndIf ; STOP and SHUTDOWN
    If state=2 Or state=3 : status\checkPoint=1 : status\waitHint=20000 : EndIf
    If state=1 And exitCode : status\win32ExitCode=1066 : status\serviceSpecificExitCode=exitCode : EndIf
    SetServiceStatus(statusHandle,@status)
  EndProcedure
  Procedure.i Stopping()
    Protected result.i
    If Not stateMutex : ProcedureReturn #True : EndIf
    LockMutex(stateMutex) : result=stopping : UnlockMutex(stateMutex)
    ProcedureReturn result
  EndProcedure
  Procedure.i Ready()
    Protected ok.i
    LockMutex(stateMutex)
    If Not stopping : Report(4,0) : ok=#True : EndIf
    UnlockMutex(stateMutex)
    ProcedureReturn ok
  EndProcedure
  Procedure StopPending()
    LockMutex(stateMutex)
    If Not stopping
      stopping=1
      Report(3,0)
      If stopEvent : SetEvent_(stopEvent) : EndIf
    EndIf
    UnlockMutex(stateMutex)
  EndProcedure
  Procedure.i Handler(control.l,eventType.l,*eventData,*context)
    Select control
      Case 1,5 : StopPending() : ProcedureReturn 0
      Case 4 : ProcedureReturn 0
    EndSelect
    ProcedureReturn 120
  EndProcedure
  Procedure ServiceMain(argc.l,*argv)
    Protected result.i
    statusHandle=RegisterServiceCtrlHandlerExW(@serviceName,@Handler(),0)
    If Not statusHandle : ProcedureReturn : EndIf
    Report(2,0)
    stopEvent=CreateEvent_(0,1,0,0)
    stateMutex=CreateMutex()
    If Not stopEvent Or Not stateMutex
      If stopEvent : CloseHandle_(stopEvent) : stopEvent=0 : EndIf
      If stateMutex : FreeMutex(stateMutex) : stateMutex=0 : EndIf
      Report(1,1) : ProcedureReturn
    EndIf
    result=serverEntry(configPath)
    If result=0 And Not Stopping() : result=1 : EndIf
    CloseHandle_(stopEvent) : stopEvent=0
    FreeMutex(stateMutex) : stateMutex=0
    Report(1,result)
  EndProcedure
  Procedure.i Dispatch(name.s,config.s,entry.ServerEntry)
    Protected Dim table.TableEntry(1)
    serviceName=name : configPath=config : serverEntry=entry
    table(0)\name=@serviceName : table(0)\procedure=@ServiceMain()
    ProcedureReturn Bool(StartServiceCtrlDispatcherW(@table(0)))
  EndProcedure
  CompilerIf Defined(KVMServiceTest,#PB_Constant)
    Procedure.i TestStart()
      testing=1 : stopping=0 : stateMutex=CreateMutex() : stopEvent=CreateEvent_(0,1,0,0)
      ProcedureReturn Bool(stateMutex And stopEvent)
    EndProcedure
    Procedure TestStop() : StopPending() : EndProcedure
    Procedure TestClose()
      If stopEvent : CloseHandle_(stopEvent) : stopEvent=0 : EndIf
      If stateMutex : FreeMutex(stateMutex) : stateMutex=0 : EndIf
    EndProcedure
  CompilerEndIf
EndModule
