; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; PureBasic network commands do not expose TCP_NODELAY. ConnectionID() gives
; the Windows socket; Winsock setsockopt is needed only for this option.
DeclareModule ControlTransport
  Declare.i DisableNagle(connection.i)
  Declare.i Send(connection.i, kind.i, *payload, payloadSize.i)
EndDeclareModule
Module ControlTransport
  Procedure.i DisableNagle(connection.i)
    Protected enabled.l=1
    ProcedureReturn Bool(setsockopt_(ConnectionID(connection),6,1,@enabled,SizeOf(Long))=0)
  EndProcedure
  Procedure.i Send(connection.i, kind.i, *payload, payloadSize.i)
    Protected Dim frame.a(4107)
    Protected sent.i
    If kind<0 Or kind>65535 Or payloadSize<0 Or payloadSize>4096 Or (payloadSize And Not *payload) : ProcedureReturn #False : EndIf
    frame(0)=78 : frame(1)=75 : frame(2)=86 : frame(3)=50 : frame(4)=1
    frame(6)=(kind>>8)&255 : frame(7)=kind&255
    frame(8)=(payloadSize>>24)&255 : frame(9)=(payloadSize>>16)&255
    frame(10)=(payloadSize>>8)&255 : frame(11)=payloadSize&255
    If payloadSize : CopyMemory(*payload,@frame(12),payloadSize) : EndIf
    sent=SendNetworkData(connection,@frame(0),payloadSize+12)
    ; A partial frame must not be interleaved with the next one: close on failure.
    ProcedureReturn Bool(sent=payloadSize+12)
  EndProcedure
EndModule
