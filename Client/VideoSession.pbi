; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Own this session on the video network worker. Control-session loss must call
; Stop immediately. Frames remain in the parser until the caller consumes them.
DeclareModule VideoSession
  Structure State
    connection.i
    parser.VideoProtocol::Receiver
    drain.i
    ready.i
    started.q
    frameStart.q
    lastFrame.q
    formatSeen.i
    error.i
  EndStructure
  Declare.i Start(*s.State,host.s,port.i,*token)
  Declare.i Poll(*s.State)
  Declare Consume(*s.State)
  Declare Stop(*s.State)
EndDeclareModule
Module VideoSession
  Procedure Stop(*s.State)
    If *s\connection : CloseNetworkConnection(*s\connection) : *s\connection=0 : EndIf
    VideoProtocol::Close(@*s\parser)
    *s\drain=0 : *s\ready=0 : *s\formatSeen=0 : *s\frameStart=0
  EndProcedure
  Procedure.i Fail(*s.State,code.i)
    Stop(*s) : *s\error=code : ProcedureReturn -1
  EndProcedure
  Procedure.i Start(*s.State,host.s,port.i,*token)
    If *s\connection Or Not *token Or port<1 Or port>65535 : ProcedureReturn #False : EndIf
    If Not VideoProtocol::Init(@*s\parser) : ProcedureReturn #False : EndIf
    *s\connection=OpenNetworkConnection(host,port,#PB_Network_TCP,5000)
    If Not *s\connection : Stop(*s) : ProcedureReturn #False : EndIf
    If Not ControlTransport::Send(*s\connection,$100,*token,32) : Stop(*s) : ProcedureReturn #False : EndIf
    *s\started=ElapsedMilliseconds() : *s\lastFrame=0 : *s\error=0
    ProcedureReturn #True
  EndProcedure
  ; 0 = no complete message, 1 = format, 2 = frame, -1 = closed/error.
  Procedure.i Poll(*s.State)
    Protected total.i, kind.i, event.i, available.i, n.i, now.q
    Protected Dim chunk.a(65535)
    If Not *s\connection Or *s\ready : ProcedureReturn -1 : EndIf
    now=ElapsedMilliseconds()
    If Not *s\formatSeen And now-*s\started>=10000 : ProcedureReturn Fail(*s,1) : EndIf
    If *s\frameStart And now-*s\frameStart>=5000 : ProcedureReturn Fail(*s,2) : EndIf
    total=VideoProtocol::MessageLength(@*s\parser)
    If total<0 : ProcedureReturn Fail(*s,3) : EndIf
    If total=0
      event=0
      If Not *s\drain : event=NetworkClientEvent(*s\connection) : EndIf
      If event=#PB_NetworkEvent_Disconnect : ProcedureReturn Fail(*s,4) : EndIf
      If *s\drain Or event=#PB_NetworkEvent_Data
        available=VideoProtocol::#Capacity-*s\parser\used
        If available>65536 : available=65536 : EndIf
        If available<=0 : ProcedureReturn Fail(*s,5) : EndIf
        n=ReceiveNetworkData(*s\connection,@chunk(0),available)
        If n<=0 : ProcedureReturn Fail(*s,6) : EndIf
        If *s\parser\used=0 : *s\frameStart=now : EndIf
        If Not VideoProtocol::Feed(@*s\parser,@chunk(0),n) : ProcedureReturn Fail(*s,7) : EndIf
        *s\drain=Bool(n=available)
      EndIf
      total=VideoProtocol::MessageLength(@*s\parser)
      If total<0 : ProcedureReturn Fail(*s,8) : EndIf
    EndIf
    If total=0 : ProcedureReturn 0 : EndIf
    kind=VideoProtocol::Accept(@*s\parser)
    If kind<0 : ProcedureReturn Fail(*s,9) : EndIf
    If kind=1 : *s\formatSeen=#True : Else : *s\lastFrame=now : EndIf
    *s\ready=kind
    ProcedureReturn kind
  EndProcedure
  Procedure Consume(*s.State)
    If Not *s\ready : ProcedureReturn : EndIf
    VideoProtocol::Consume(@*s\parser) : *s\ready=0
    If *s\parser\used : *s\frameStart=ElapsedMilliseconds() : Else : *s\frameStart=0 : EndIf
  EndProcedure
EndModule
