; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

EnableExplicit
; EXPERIMENTAL integrated server. Not an operational release.
; Device access and every physical input test require operator authorization.
XIncludeFile "Protocol.pbi"
XIncludeFile "Authentication.pbi"
XIncludeFile "UserStore.pbi"
XIncludeFile "AuthSession.pbi"
XIncludeFile "RateLimit.pbi"
XIncludeFile "Identity.pbi"
XIncludeFile "ControlPolicy.pbi"
XIncludeFile "ServerLog.pbi"
CompilerIf Defined(KVMPhysicalBackend,#PB_Constant)
  XIncludeFile "HIDBridge.pbi"
CompilerElse
  XIncludeFile "../build/HIDBridgeMock.pbi"
CompilerEndIf
XIncludeFile "HIDQueue.pbi"
XIncludeFile "ChannelMapping.pbi"
XIncludeFile "KVMSequence.pbi"
XIncludeFile "HIDActions.pbi"
XIncludeFile "HIDWorker.pbi"
XIncludeFile "ServerConfig.pbi"
XIncludeFile "ControlTransport.pbi"
XIncludeFile "LatestFrame.pbi"
XIncludeFile "SampleCallback.pbi"
XIncludeFile "JPEGFrame.pbi"
CompilerIf Defined(KVMSyntheticVideo,#PB_Constant)
  CompilerIf Defined(KVMPhysicalBackend,#PB_Constant)
    CompilerError "Synthetic video must never be combined with physical HID"
  CompilerEndIf
  XIncludeFile "ServerVideoSynthetic.pbi"
CompilerElse
  XIncludeFile "ServerVideo.pbi"
CompilerEndIf
XIncludeFile "VideoWorker.pbi"
XIncludeFile "VideoWire.pbi"
XIncludeFile "VideoTransport.pbi"
XIncludeFile "SessionGrant.pbi"
XIncludeFile "VideoListenerWorker.pbi"
XIncludeFile "ServiceHost.pbi"

Global client.i, stage.i, lastActivity.q, deadline.q, parser.Protocol::Parser
Global grant.SessionGrant::State, videoListener.VideoListenerWorker::Worker, videoWorker.VideoWorker::Worker
Global videoCleanupPending.i, videoStopRequested.i, videoFatal.i, videoState.i, previousVideoState.i=-1
Global worker.HIDWorker::Worker, cfg.ServerConfig::Config
Global capture.i, releasePending.i, capturePending.i, hidReady.i=1, peer.s, hidOpened.i
Global actionPending.i, actionKind.i, actionArgument.i, actionTemporary.i
Global users.UserStore::Store, authContext.AuthSession::AuthContext, attempt.AuthSession::Attempt
Global limiter.RateLimit::Limiter, logger.ServerLog::Settings, currentUser.s
Global Dim salt.a(15)
Global Dim challenge.a(31)
Global Dim key.a(31)
Global Dim token.a(31)
Global videoReady.i = 0

; Resolve configuration-owned paths against the INI, never the service's CWD.
Procedure.s ConfigFilePath(configPath.s,path.s)
  If (Len(path)>=3 And Mid(path,2,2)=":\") Or Left(path,2)="\\" : ProcedureReturn path : EndIf
  ProcedureReturn GetPathPart(configPath)+path
EndProcedure
Procedure Put32(*p, n.i)
  PokeA(*p, (n >> 24) & 255) : PokeA(*p+1, (n >> 16) & 255)
  PokeA(*p+2, (n >> 8) & 255) : PokeA(*p+3, n & 255)
EndProcedure
Procedure.i SendFrame(connection.i, kind.i, *payload, size.i)
  Protected ok.i=ControlTransport::Send(connection,kind,*payload,size)
  If Not ok : ServerLog::Write(@logger,"Control send failed: message type="+Str(kind)) : EndIf
  ProcedureReturn ok
EndProcedure
Procedure SendError(connection.i, code.i)
  Protected Dim payload.a(3)
  payload(0)=(code >> 8) & 255 : payload(1)=code & 255
  SendFrame(connection, 1, @payload(0), 4)
EndProcedure
Procedure.i VideoSource(*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad)
  Protected state.i=VideoWorker::State(@videoWorker)
  If state=VideoWorker::#Starting : ProcedureReturn 0 : EndIf
  If state<>VideoWorker::#Running : ProcedureReturn -1 : EndIf
  ProcedureReturn ServerVideo::Take(*destination,capacity,*length,*sequence,*timestamp)
EndProcedure
Procedure BeginVideoCleanup()
  SessionGrant::Revoke(@grant) : videoReady=0 : videoState=2
  If videoWorker\thread : videoCleanupPending=1 : videoStopRequested=0 : EndIf
EndProcedure
Procedure Drop()
  If client : ServerLog::Write(@logger,"Session closed: "+peer+" user="+currentUser) : EndIf
  BeginVideoCleanup()
  If client
    If worker\thread : HIDWorker::Stop(@worker) : EndIf
    capture=0 : releasePending=0 : capturePending=0
    CloseNetworkConnection(client)
  EndIf
  If Not worker\thread And hidOpened
    HIDBridge::Close() : hidOpened=0
  EndIf
  client=0 : stage=0 : parser\used=0 : actionPending=0 : actionTemporary=0
  AuthSession::Clear(@attempt) : FillMemory(@challenge(0),32) : FillMemory(@key(0),32) : FillMemory(@token(0),32)
EndProcedure
Procedure.i SendStatus()
  Protected Dim payload.a(3)
  payload(0)=videoState : payload(1)=hidReady : payload(2)=Bool(capture Or releasePending)
  ProcedureReturn SendFrame(client, $20, @payload(0), 4)
EndProcedure
; Refresh before every control message as well as on the idle path. A batch of
; buffered input must not continue using an earlier video availability value.
Procedure.i UpdateVideoStatus()
  Protected previousReady.i, nextState.i=2, lastSent.Quad
  If Not client Or stage<>3 : ProcedureReturn #True : EndIf
  previousReady=videoReady
  If VideoWorker::State(@videoWorker)=VideoWorker::#Starting : nextState=0 : EndIf
  If VideoWorker::State(@videoWorker)=VideoWorker::#Running And VideoListenerWorker::Status(@videoListener,@lastSent) And lastSent\q>0 And ElapsedMilliseconds()-lastSent\q<3000 : nextState=1 : EndIf
  videoState=nextState : videoReady=Bool(videoState=1)
  If previousReady And Not videoReady And Not ControlPolicy::TestMode() And worker\thread
    HIDWorker::Stop(@worker) : capture=0 : releasePending=1
  EndIf
  If videoState<>previousVideoState
    previousVideoState=videoState
    If Not SendStatus() : ProcedureReturn #False : EndIf
  EndIf
  ProcedureReturn #True
EndProcedure
Procedure.i ProcessFrame()
  Protected length.i=Protocol::MessageLength(@parser)-12, kind.i=Protocol::MessageType(@parser)
  Protected *body=@parser\bytes[12], offset.i, i.i, result.i, diff.i, channel.i, nameLength.i, actionAllowed.i, username.String
  Protected Dim payload.a(4095)
  Protected Dim text.a(127)
  Select stage
    Case 1
      If kind<>$10 Or length<3 : SendError(client,4) : ProcedureReturn #False : EndIf
      nameLength=PeekA(*body)*256+PeekA(*body+1)
      If nameLength<1 Or nameLength>64 Or length<>nameLength+2 Or Not Identity::Decode(*body+2,nameLength,@username) : SendError(client,4) : ProcedureReturn #False : EndIf
      currentUser=username\s
      If Not AuthSession::Begin(@authContext,@users,username\s,ElapsedMilliseconds(),@attempt) : ProcedureReturn #False : EndIf
      Put32(@payload(0),attempt\iterations)
      CopyMemory(@attempt\salt[0],@payload(4),16) : CopyMemory(@attempt\challenge[0],@payload(20),32)
      If Not SendFrame(client,$11,@payload(0),52) : ProcedureReturn #False : EndIf
      stage=2
    Case 2
      If kind<>$12 Or length<>32 : SendError(client,4) : ProcedureReturn #False : EndIf
      If Not AuthSession::Verify(@attempt,*body,ElapsedMilliseconds())
        ServerLog::Write(@logger,"Authentication failed: "+peer+" user="+currentUser)
        RateLimit::Failure(@limiter,peer,ElapsedMilliseconds())
        SendError(client,4) : ProcedureReturn #False
      EndIf
      ServerLog::Write(@logger,"Authenticated: "+peer+" user="+currentUser)
      CompilerIf Defined(KVMPhysicalBackend,#PB_Constant)
        hidReady=2 : hidOpened=0
        If HIDBridge::Init() And HIDBridge::Open(cfg\hidPort)=HIDBridge::#OK
          hidOpened=1
          If HIDBridge::Ping(0)=HIDBridge::#OK : hidReady=1 : Else : HIDBridge::Close() : hidOpened=0 : EndIf
        EndIf
      CompilerElse
        hidReady=1
      CompilerEndIf
      ServerLog::Write(@logger,"HID status="+Str(hidReady)+" peer="+peer)
      If Not Authentication::RandomBytes(@token(0),32) : ProcedureReturn #False : EndIf
      videoState=0 : previousVideoState=0 : videoReady=0
      If Not VideoWorker::Start(@videoWorker,cfg\videoDevice,cfg\width,cfg\height,cfg\fps)
        videoState=2 : previousVideoState=2
        ServerLog::Write(@logger,"Video worker could not start")
      EndIf
      If Not SessionGrant::Activate(@grant,@token(0)) : ProcedureReturn #False : EndIf
      If Not SendFrame(client,$13,@token(0),32) : ProcedureReturn #False : EndIf
      FillMemory(@payload(0),101)
      Put32(@payload(0),cfg\heartbeatIntervalMs) : Put32(@payload(4),cfg\heartbeatTimeoutMs) : Put32(@payload(8),ControlPolicy::TestMode())
      If Not SendFrame(client,$14,@payload(0),12) : ProcedureReturn #False : EndIf
      result=ServerConfig::PackChannels(@cfg,@payload(0),4096)
      If result < 0 Or Not SendFrame(client,$2A,@payload(0),result) Or Not SendStatus() : ProcedureReturn #False : EndIf
      stage=3 : lastActivity=ElapsedMilliseconds()
    Case 3
      Select kind
        Case 2
          If length <> 8 : ProcedureReturn #False : EndIf
          If Not SendFrame(client,3,*body,8) : ProcedureReturn #False : EndIf
        Case $21
          If length <> 0 : ProcedureReturn #False : EndIf
          If capture Or capturePending Or Not ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#Capture,0) : ProcedureReturn #False : EndIf
          ; A previous action or release may still be cleaning up. Defer the
          ; new capture until that worker has completely stopped.
          If worker\thread : capturePending=#True : lastActivity=ElapsedMilliseconds() : ProcedureReturn #True : EndIf
          CompilerIf Not Defined(KVMPhysicalBackend,#PB_Constant)
            HIDBridge::MockPrepare()
          CompilerEndIf
          If Not HIDWorker::Start(@worker) : ProcedureReturn #False : EndIf
          ServerLog::Write(@logger,"HID capture requested: "+peer)
          capture=#True
          If Not SendStatus() : ProcedureReturn #False : EndIf
        Case $22
          If length <> 0 : ProcedureReturn #False : EndIf
          capturePending=#False
          ServerLog::Write(@logger,"HID release requested: "+peer)
          capture=#False
          If worker\thread
            HIDWorker::Stop(@worker) : releasePending=#True
          Else
            If Not SendStatus() : ProcedureReturn #False : EndIf
          EndIf
        Case $23
          If length<>2 Or PeekA(*body)<1 Or PeekA(*body+1)>1 : ProcedureReturn #False : EndIf
          If PeekA(*body+1)=1 And Not ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#OrdinaryDown,0) : ProcedureReturn #False : EndIf
          If capture
            If Not HIDWorker::Enqueue(@worker,HIDWorker::#Key,PeekA(*body),PeekA(*body+1)) : ProcedureReturn #False : EndIf
          ElseIf PeekA(*body+1)<>0 : ProcedureReturn #False : EndIf
        Case $24
          If length<>2 Or PeekA(*body)<1 Or PeekA(*body)>3 Or PeekA(*body+1)>1 : ProcedureReturn #False : EndIf
          If PeekA(*body+1)=1 And Not ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#OrdinaryDown,0) : ProcedureReturn #False : EndIf
          If capture
            If Not HIDWorker::Enqueue(@worker,HIDWorker::#Button,PeekA(*body),PeekA(*body+1)) : ProcedureReturn #False : EndIf
          ElseIf PeekA(*body+1)<>0 : ProcedureReturn #False : EndIf
        Case $25
          If length<>2 Or Not capture Or Not ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#OrdinaryDown,0) Or PeekA(*body)=128 Or PeekA(*body+1)=128 : ProcedureReturn #False : EndIf
          i=PeekA(*body) : If i>127 : i-256 : EndIf
          result=PeekA(*body+1) : If result>127 : result-256 : EndIf
          If Not HIDWorker::Enqueue(@worker,HIDWorker::#Move,i,result) : ProcedureReturn #False : EndIf
        Case $26
          If length<>1 Or Not capture Or Not ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#OrdinaryDown,0) Or PeekA(*body)=128 Or PeekA(*body)=0 : ProcedureReturn #False : EndIf
          i=PeekA(*body) : If i>127 : i-256 : EndIf
          If Not HIDWorker::Enqueue(@worker,HIDWorker::#Wheel,i,0) : ProcedureReturn #False : EndIf
        Case $27
          If length<>2 : ProcedureReturn #False : EndIf
          payload(0)=PeekA(*body) : payload(1)=PeekA(*body+1) : payload(2)=2 : payload(3)=0
          channel=payload(1)&127 : actionAllowed=#False
          Select payload(0)
            Case 1
              If payload(1)=0 : actionAllowed=ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#OSD,0) : EndIf
            Case 2
              If channel>=1 And channel<=16 And (Not videoReady Or Not (payload(1)&128)) : actionAllowed=ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#Channel,Bool(payload(1)&128)) : EndIf
            Case 3
              If payload(1)=0 : actionAllowed=ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,capture,ControlPolicy::#CAD,0) : EndIf
          EndSelect
          If actionAllowed And Not actionPending
            If Not worker\thread
              CompilerIf Not Defined(KVMPhysicalBackend,#PB_Constant)
                HIDBridge::MockPrepare()
              CompilerEndIf
              If Not HIDWorker::Start(@worker) : ProcedureReturn #False : EndIf
              actionTemporary=#True
            EndIf
            If HIDWorker::SubmitAction(@worker,payload(0),channel)
              actionPending=#True : actionKind=payload(0) : actionArgument=payload(1)
            Else
              If actionTemporary : HIDWorker::Stop(@worker) : actionTemporary=#False : EndIf
              If Not SendFrame(client,$28,@payload(0),4) : ProcedureReturn #False : EndIf
            EndIf
          Else
            If Not SendFrame(client,$28,@payload(0),4) : ProcedureReturn #False : EndIf
          EndIf
        Case $29
          If length <> 0 : ProcedureReturn #False : EndIf
          ProcedureReturn #False
        Default
          SendError(client,3) : ProcedureReturn #False
      EndSelect
      lastActivity=ElapsedMilliseconds()
    Default
      ProcedureReturn #False
  EndSelect
  ProcedureReturn #True
EndProcedure

CompilerIf Defined(KVMServiceTest,#PB_Constant)
  Global testStopPath.s
CompilerEndIf
Procedure.i RunServer(configPath.s)
Protected server.i, event.i, incoming.i, n.i, available.i, frameLength.i, port.i, i.i, diff.i, actionResult.Integer, shutdownStart.q, cleanupError.i
Protected listenerLast.Quad, nextVideoState.i, previousReady.i, waitStarted.q
Protected dropCount.Quad, loggedDropCount.q, dropReason.i
Protected sendFailure.Integer, socketFailure.Integer, sentBytes.Quad
Protected Dim actionPayload.a(3)
Protected Dim bytes.a(4095)
CompilerIf Not Defined(KVMDevHID,#PB_Constant) And Not Defined(KVMProductionVideo,#PB_Constant)
  CompilerError "Choose an explicit test or production-video policy"
CompilerEndIf
CompilerIf Defined(KVMDevHID,#PB_Constant) And Defined(KVMProductionVideo,#PB_Constant)
  CompilerError "Test and production policies are mutually exclusive"
CompilerEndIf
If Not ServerConfig::Load(configPath,@cfg) : PrintN("Invalid configuration") : ProcedureReturn 1 : EndIf
CompilerIf Not Defined(KVMPhysicalBackend,#PB_Constant)
  If cfg\bindAddress<>"127.0.0.1" : PrintN("Mock backend is loopback-only") : ProcedureReturn 1 : EndIf
CompilerEndIf
cfg\usersFile=ConfigFilePath(configPath,cfg\usersFile)
port=cfg\controlPort
If Not UserStore::Load(cfg\usersFile,@users) Or Not AuthSession::Init(@authContext) : PrintN("Invalid verifier file") : ProcedureReturn 1 : EndIf
logger\enabled=cfg\logEnabled : logger\path=cfg\logFile : logger\maxBytes=cfg\logMaxBytes : logger\backups=cfg\logBackups
logger\path=ConfigFilePath(configPath,logger\path)
If UCase(logger\path)=UCase(cfg\usersFile) : PrintN("Log and user files must differ") : ProcedureReturn 1 : EndIf
If Not ServerLog::Write(@logger,"Development server starting") : PrintN("Cannot write log") : ProcedureReturn 1 : EndIf
; An automatic start can precede assignment of the configured IP address.
; Retry briefly and report a failure instead of silently changing the bind IP.
waitStarted=ElapsedMilliseconds()
Repeat
  server=CreateNetworkServer(#PB_Any,port,#PB_Network_TCP,cfg\bindAddress)
  If server Or ServiceHost::Stopping() : Break : EndIf
  Delay(250)
Until ElapsedMilliseconds()-waitStarted>=10000
If Not server
  ServerLog::Write(@logger,"Service startup failed: control listen unavailable")
  ProcedureReturn 1
EndIf
If Not SessionGrant::Init(@grant) : CloseNetworkServer(server) : ProcedureReturn 1 : EndIf
If Not VideoListenerWorker::Start(@videoListener,cfg\bindAddress,cfg\videoPort,@grant,cfg\width,cfg\height,cfg\fps,1,@VideoSource())
  SessionGrant::Destroy(@grant) : CloseNetworkServer(server) : ProcedureReturn 1
EndIf
waitStarted=ElapsedMilliseconds()
While VideoListenerWorker::State(@videoListener)=VideoListenerWorker::#Starting And ElapsedMilliseconds()-waitStarted<5000 : Delay(2) : Wend
If VideoListenerWorker::State(@videoListener)<>VideoListenerWorker::#Running
  VideoListenerWorker::RequestStop(@videoListener) : CloseNetworkServer(server)
  ServerLog::Write(@logger,"Service startup failed: video listener unavailable")
  ProcedureReturn 1
EndIf
If Not ServiceHost::Ready() : ServiceHost::StopPending() : EndIf
PrintN("EXPERIMENTAL SERVICE SERVER READY")
Repeat
  CompilerIf Defined(KVMServiceTest,#PB_Constant)
    If testStopPath<>"" And FileSize(testStopPath)>=0 : ServiceHost::TestStop() : EndIf
  CompilerEndIf
  event=NetworkServerEvent(server)
  Select event
    Case #PB_NetworkEvent_Connect
      incoming=EventClient()
      ; PB provides ConnectionID, but no TCP_NODELAY setting: use Winsock.
      If Not ControlTransport::DisableNagle(incoming)
        CloseNetworkConnection(incoming)
      ElseIf client Or worker\thread Or videoCleanupPending Or videoFatal
        SendError(incoming,5) : CloseNetworkConnection(incoming)
      ElseIf Not RateLimit::Allowed(@limiter,IPString(GetClientIP(incoming)),ElapsedMilliseconds())
        SendError(incoming,6) : CloseNetworkConnection(incoming)
      Else
        client=incoming : peer=IPString(GetClientIP(incoming)) : ServerLog::Write(@logger,"Client connected: "+peer) : stage=1 : parser\used=0 : deadline=ElapsedMilliseconds()+30000
      EndIf
    Case #PB_NetworkEvent_Data
      incoming=EventClient()
      If incoming=client
        ; ReceiveNetworkData can leave bytes unread when its buffer fills.
        Repeat
          available=Protocol::#Capacity-parser\used
          If available > 4096 : available=4096 : EndIf
          If available <= 0
            Drop() : Break
          EndIf
          n=ReceiveNetworkData(client,@bytes(0),available)
          If n <= 0 Or Not Protocol::Feed(@parser,@bytes(0),n)
            Drop() : Break
          EndIf
          Repeat
            frameLength=Protocol::MessageLength(@parser)
            If frameLength < 0
              Drop() : Break
            ElseIf frameLength = 0
              Break
            ElseIf Not UpdateVideoStatus()
              ServerLog::Write(@logger,"Control drop: video status send failed")
              Drop() : Break
            ElseIf Not ProcessFrame()
              ServerLog::Write(@logger,"Control drop: rejected message type="+Str(Protocol::MessageType(@parser))+" stage="+Str(stage)+" capture="+Str(capture)+" video="+Str(videoReady)+" queueHalted="+Str(HIDQueue::Halted(@worker\queue)))
              Drop() : Break
            Else
              Protocol::Consume(@parser)
            EndIf
          ForEver
        Until Not client Or n < available
      EndIf
    Case #PB_NetworkEvent_Disconnect
      If EventClient()=client
        ServerLog::Write(@logger,"Client disconnected: "+peer+" user="+currentUser)
        BeginVideoCleanup() : If worker\thread : HIDWorker::Stop(@worker) : EndIf
        capture=0 : releasePending=0 : capturePending=0 : actionPending=0 : actionTemporary=0 : client=0 : stage=0 : parser\used=0
        If Not worker\thread And hidOpened : HIDBridge::Close() : hidOpened=0 : EndIf
        AuthSession::Clear(@attempt) : FillMemory(@key(0),32) : FillMemory(@token(0),32) : FillMemory(@challenge(0),32)
      EndIf
  EndSelect
  If worker\thread And HIDWorker::TakeAction(@worker,@actionResult)
    If actionPending And client
      actionPayload(0)=actionKind : actionPayload(1)=actionArgument : actionPayload(2)=Bool(actionResult\i<>HIDBridge::#OK) : actionPayload(3)=0
      If Not SendFrame(client,$28,@actionPayload(0),4) : Drop() : EndIf
    EndIf
    actionPending=0
    If actionTemporary : HIDWorker::Stop(@worker) : actionTemporary=0 : EndIf
  EndIf
  If worker\thread And HIDWorker::Finished(@worker)
    n=HIDWorker::Join(@worker)
    ServerLog::Write(@logger,"HID worker finished: result="+Str(n)+" uncertain="+Str(HIDBridge::IsUncertain()))
    If Not client And hidOpened
      HIDBridge::Close() : hidOpened=0
      ServerLog::Write(@logger,"COM close requested after HID cleanup")
    EndIf
    If n<>HIDBridge::#OK : hidReady=2 : EndIf
    capture=0
    If client And (releasePending Or n<>HIDBridge::#OK)
      releasePending=0
      If Not SendStatus() : Drop() : EndIf
    EndIf
    If client And capturePending
      capturePending=#False
      If n=HIDBridge::#OK And ControlPolicy::Allowed(1,Bool(hidReady=1),videoReady,0,ControlPolicy::#Capture,0)
        If HIDWorker::Start(@worker)
          capture=#True
          ServerLog::Write(@logger,"HID deferred capture requested: "+peer)
        Else
          hidReady=2
        EndIf
      EndIf
      If Not SendStatus() : Drop() : EndIf
    EndIf
  EndIf
  If videoCleanupPending And VideoListenerWorker::Quiescent(@videoListener)
    If Not videoStopRequested : VideoWorker::RequestStop(@videoWorker) : videoStopRequested=1 : EndIf
    If VideoWorker::Finished(@videoWorker)
      If VideoWorker::CleanupFailed(@videoWorker) : videoFatal=1 : EndIf
      VideoWorker::Join(@videoWorker) : videoCleanupPending=0 : videoStopRequested=0
      ServerLog::Write(@logger,"Video cleanup complete; fatal="+Str(videoFatal))
    EndIf
  EndIf
  dropReason=VideoListenerWorker::DropInfo(@videoListener,@dropCount)
  If dropCount\q<>loggedDropCount
    loggedDropCount=dropCount\q
    VideoListenerWorker::DropDetails(@videoListener,@sendFailure,@socketFailure,@sentBytes)
    ServerLog::Write(@logger,"Video disconnected: reason="+Str(dropReason)+" count="+Str(dropCount\q)+" send="+Str(sendFailure\i)+" socket="+Str(socketFailure\i)+" bytes="+Str(sentBytes\q))
  EndIf
  If Not UpdateVideoStatus() : Drop() : EndIf
  If client
    If (stage<3 And ElapsedMilliseconds()>deadline) Or (stage=3 And ElapsedMilliseconds()-lastActivity>cfg\heartbeatTimeoutMs)
      ServerLog::Write(@logger,"Control drop: session timeout stage="+Str(stage))
      Drop()
    EndIf
  EndIf
  Delay(1)
Until ServiceHost::Stopping()
; Revoke access before stopping producers. The listener must become quiescent
; before its frame source and associated mailbox can be destroyed.
If client : Drop() : Else : BeginVideoCleanup() : EndIf
CloseNetworkServer(server) : server=0
If worker\thread : HIDWorker::Stop(@worker) : EndIf
shutdownStart=ElapsedMilliseconds()
While ElapsedMilliseconds()-shutdownStart<15000
  If worker\thread And HIDWorker::Finished(@worker)
    n=HIDWorker::Join(@worker)
    ServerLog::Write(@logger,"Service HID cleanup: result="+Str(n)+" uncertain="+Str(HIDBridge::IsUncertain()))
    CompilerIf Defined(KVMServiceTest,#PB_Constant)
      If HIDBridge::MockCount()>=2
        If HIDBridge::MockValue(HIDBridge::MockCount()-1,0)=$11 And HIDBridge::MockValue(HIDBridge::MockCount()-1,2)=0 And HIDBridge::MockValue(HIDBridge::MockCount(),0)=$10
          PrintN("TEST: tracked key release and Clear recorded")
        EndIf
      EndIf
    CompilerEndIf
    If n<>HIDBridge::#OK : cleanupError=1 : EndIf
  EndIf
  If Not worker\thread And hidOpened : HIDBridge::Close() : hidOpened=0 : EndIf
  If videoCleanupPending And VideoListenerWorker::Quiescent(@videoListener)
    If Not videoStopRequested : VideoWorker::RequestStop(@videoWorker) : videoStopRequested=1 : EndIf
    If VideoWorker::Finished(@videoWorker)
      If VideoWorker::CleanupFailed(@videoWorker) : cleanupError=1 : EndIf
      VideoWorker::Join(@videoWorker) : videoCleanupPending=0
    EndIf
  EndIf
  If Not worker\thread And Not videoCleanupPending : Break : EndIf
  Delay(5)
Wend
If worker\thread Or videoCleanupPending : cleanupError=1 : EndIf
VideoListenerWorker::RequestStop(@videoListener)
shutdownStart=ElapsedMilliseconds()
While Not VideoListenerWorker::Finished(@videoListener) And ElapsedMilliseconds()-shutdownStart<3000 : Delay(5) : Wend
If VideoListenerWorker::Finished(@videoListener)
  VideoListenerWorker::Join(@videoListener)
  If Not videoCleanupPending : SessionGrant::Destroy(@grant) : EndIf
Else
  cleanupError=1
EndIf
ServerLog::Write(@logger,"Service stopped; cleanupError="+Str(cleanupError))
ProcedureReturn cleanupError
EndProcedure

OpenConsole()
CompilerIf Defined(KVMServiceTest,#PB_Constant)
  ; Test process remains loopback-only and never uses a physical device.
  If CountProgramParameters()=3 And ProgramParameter(0)="--test"
    If Not ServiceHost::TestStart() : End 1 : EndIf
    testStopPath=ProgramParameter(2)
    Define testResult.i=RunServer(ProgramParameter(1))
    ServiceHost::TestClose()
    End testResult
  EndIf
CompilerEndIf
If CountProgramParameters()<>1 : End 2 : EndIf
; A service has an unpredictable current directory; require a fully qualified INI.
Define iniPath.s=ProgramParameter(0)
If Not ((Len(iniPath)>=3 And Mid(iniPath,2,2)=":\") Or Left(iniPath,2)="\\") : End 2 : EndIf
If Not ServiceHost::Dispatch("NovaKVMServerV2",iniPath,@RunServer()) : End 1 : EndIf
End 0
