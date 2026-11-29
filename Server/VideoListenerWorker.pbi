; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Separate video socket owner. It never touches the control socket or capture
; callback; the source callback only copies the latest compressed frame.
DeclareModule VideoListenerWorker
  Prototype.i FrameSource(*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad)
  Enumeration 0
    #Stopped
    #Starting
    #Running
    #Failed
  EndEnumeration
  Structure Worker
    mutex.i
    thread.i
    stopRequested.i
    finished.i
    state.i
    bind.s
    port.i
    *grant.SessionGrant::State
    width.i
    height.i
    fpsNum.q
    fpsDen.q
    source.FrameSource
    server.i
    client.i
    attached.i
    generation.q
    deadline.q
    parser.Protocol::Parser
    sent.q
    statusAttached.i
    sourceBusy.i
    lastSent.q
    error.i
    dropCount.q
    dropReason.i
    transportFailure.i
    socketError.i
    bytesSent.q
  EndStructure
  Declare.i Start(*worker.Worker,bind.s,port.i,*grant.SessionGrant::State,width.i,height.i,fpsNum.q,fpsDen.q,source.FrameSource)
  Declare RequestStop(*worker.Worker)
  Declare.i State(*worker.Worker)
  Declare.i Finished(*worker.Worker)
  Declare.i Sent(*worker.Worker)
  Declare.i Status(*worker.Worker,*lastSent.Quad)
  Declare.i Quiescent(*worker.Worker)
  Declare.i DropInfo(*worker.Worker,*count.Quad)
  Declare DropDetails(*worker.Worker,*kind.Integer,*socketError.Integer,*bytesSent.Quad)
  Declare.i Join(*worker.Worker)
EndDeclareModule
Module VideoListenerWorker
  Procedure.i IsStopping(*worker.Worker)
    Protected value.i
    LockMutex(*worker\mutex) : value=*worker\stopRequested : UnlockMutex(*worker\mutex)
    ProcedureReturn value
  EndProcedure
  Procedure.i KeepGoing(*context)
    Protected *worker.Worker=*context
    If IsStopping(*worker) : ProcedureReturn #False : EndIf
    ProcedureReturn SessionGrant::Current(*worker\grant,*worker\generation,*worker\client)
  EndProcedure
  ; Reasons: 1 peer disconnect, 2 invalid JPEG/dimensions, 3 send failure/cancel,
  ; 4 grant revoked, 5 source error, 6 unexpected client data, 7 stopping.
  Procedure Drop(*worker.Worker,closeSocket.i,reason.i=0)
    Protected failure.Integer, socketError.Integer, sentBytes.Quad
    If *worker\attached
      SessionGrant::Release(*worker\grant,*worker\generation,*worker\client)
      If reason=3 : VideoTransport::FailureDetails(@failure,@socketError,@sentBytes) : EndIf
      LockMutex(*worker\mutex)
      *worker\dropCount+1 : *worker\dropReason=reason
      *worker\transportFailure=failure\i : *worker\socketError=socketError\i : *worker\bytesSent=sentBytes\q
      UnlockMutex(*worker\mutex)
    EndIf
    If closeSocket And *worker\client : CloseNetworkConnection(*worker\client) : EndIf
    *worker\client=0 : *worker\attached=0 : *worker\generation=0 : *worker\parser\used=0
    LockMutex(*worker\mutex) : *worker\statusAttached=0 : *worker\lastSent=0 : UnlockMutex(*worker\mutex)
  EndProcedure
  Procedure ErrorAndClose(*worker.Worker,code.i)
    Protected Dim payload.a(3)
    payload(0)=(code>>8)&255 : payload(1)=code&255
    ControlTransport::Send(*worker\client,1,@payload(0),4)
    Drop(*worker,#True)
  EndProcedure
  Procedure Refuse(connection.i,code.i)
    Protected Dim payload.a(3)
    payload(0)=(code>>8)&255 : payload(1)=code&255
    ControlTransport::Send(connection,1,@payload(0),4)
    CloseNetworkConnection(connection)
  EndProcedure
  Procedure Main(*worker.Worker)
    Protected *frame, length.Integer, sequence.Quad, timestamp.Quad, w.Integer, h.Integer
    Protected event.i, incoming.i, available.i, n.i, total.i, result.i, failure.i
    Protected Dim chunk.a(4095)
    *frame=AllocateMemory(LatestFrame::#MaxBytes)
    If *frame
      *worker\server=CreateNetworkServer(#PB_Any,*worker\port,#PB_Network_TCP,*worker\bind)
    EndIf
    If Not *frame Or Not *worker\server
      failure=1
    Else
      LockMutex(*worker\mutex) : *worker\state=#Running : UnlockMutex(*worker\mutex)
      While Not IsStopping(*worker)
        event=NetworkServerEvent(*worker\server)
        Select event
          Case #PB_NetworkEvent_Connect
            incoming=EventClient()
            If *worker\client
              ; No forceful takeover of a connected video client.
              Refuse(incoming,5)
            Else
              *worker\client=incoming : *worker\attached=0 : *worker\parser\used=0
              *worker\deadline=ElapsedMilliseconds()+10000
            EndIf
          Case #PB_NetworkEvent_Data
            If EventClient()=*worker\client
              If *worker\attached
                Drop(*worker,#True,6)
              Else
                Repeat
                  available=Protocol::#Capacity-*worker\parser\used
                  If available>4096 : available=4096 : EndIf
                  If available<=0 : Drop(*worker,#True) : Break : EndIf
                  n=ReceiveNetworkData(*worker\client,@chunk(0),available)
                  If n<=0 Or Not Protocol::Feed(@*worker\parser,@chunk(0),n) : Drop(*worker,#True) : Break : EndIf
                  total=Protocol::MessageLength(@*worker\parser)
                  If total<0
                    Drop(*worker,#True) : Break
                  ElseIf total>0
                    If total<>44 Or Protocol::MessageType(@*worker\parser)<>$100 Or *worker\parser\used<>44
                      ErrorAndClose(*worker,4) : Break
                    EndIf
                    If Not SessionGrant::Reserve(*worker\grant,@*worker\parser\bytes[12],*worker\client,@*worker\generation)
                      ErrorAndClose(*worker,4) : Break
                    EndIf
                    *worker\attached=#True : *worker\parser\used=0
                    LockMutex(*worker\mutex) : *worker\statusAttached=1 : *worker\lastSent=0 : UnlockMutex(*worker\mutex)
                    If Not VideoTransport::SendFormat(*worker\client,*worker\width,*worker\height,*worker\fpsNum,*worker\fpsDen,1000)
                      Drop(*worker,#True,3)
                    EndIf
                    Break
                  EndIf
                Until Not *worker\client Or n<available
              EndIf
            EndIf
          Case #PB_NetworkEvent_Disconnect
            If EventClient()=*worker\client : Drop(*worker,#False,1) : EndIf
        EndSelect
        If *worker\client
          If Not *worker\attached And ElapsedMilliseconds()>=*worker\deadline
            Drop(*worker,#True)
          ElseIf *worker\attached And Not KeepGoing(*worker)
            Drop(*worker,#True,4)
          ElseIf *worker\attached
            LockMutex(*worker\mutex) : *worker\sourceBusy=1 : UnlockMutex(*worker\mutex)
            result=*worker\source(*frame,LatestFrame::#MaxBytes,@length,@sequence,@timestamp)
            LockMutex(*worker\mutex) : *worker\sourceBusy=0 : UnlockMutex(*worker\mutex)
            If result<0
              Drop(*worker,#True,5)
            ElseIf result=1
              If Not JPEGFrame::Dimensions(*frame,length\i,@w,@h) Or w\i<>*worker\width Or h\i<>*worker\height
                Drop(*worker,#True,2)
              ElseIf Not VideoTransport::SendFrameCancelable(*worker\client,*frame,length\i,sequence\q,timestamp\q,5000,@KeepGoing(),*worker)
                Drop(*worker,#True,3)
              Else
                LockMutex(*worker\mutex) : *worker\sent+1 : *worker\lastSent=ElapsedMilliseconds() : UnlockMutex(*worker\mutex)
              EndIf
            ElseIf result<>0
              Drop(*worker,#True,5)
            EndIf
          EndIf
        EndIf
        Delay(2)
      Wend
    EndIf
    If *worker\client : Drop(*worker,#True,7) : EndIf
    If *worker\server : CloseNetworkServer(*worker\server) : *worker\server=0 : EndIf
    If *frame : FreeMemory(*frame) : EndIf
    LockMutex(*worker\mutex)
    If failure : *worker\state=#Failed : *worker\error=failure : Else : *worker\state=#Stopped : EndIf
    *worker\finished=#True
    UnlockMutex(*worker\mutex)
  EndProcedure
  Procedure.i Start(*worker.Worker,bind.s,port.i,*grant.SessionGrant::State,width.i,height.i,fpsNum.q,fpsDen.q,source.FrameSource)
    If *worker\thread Or *worker\mutex Or bind="" Or port<1 Or port>65535 Or Not *grant Or Not *grant\mutex Or Not source : ProcedureReturn #False : EndIf
    *worker\mutex=CreateMutex()
    If Not *worker\mutex : ProcedureReturn #False : EndIf
    *worker\bind=bind : *worker\port=port : *worker\grant=*grant
    *worker\width=width : *worker\height=height : *worker\fpsNum=fpsNum : *worker\fpsDen=fpsDen : *worker\source=source
    *worker\stopRequested=0 : *worker\finished=0 : *worker\state=#Starting : *worker\sent=0 : *worker\error=0
    *worker\statusAttached=0 : *worker\sourceBusy=0 : *worker\lastSent=0 : *worker\dropCount=0 : *worker\dropReason=0
    *worker\thread=CreateThread(@Main(),*worker)
    If Not *worker\thread
      FreeMutex(*worker\mutex) : *worker\mutex=0 : *worker\bind="" : ProcedureReturn #False
    EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure RequestStop(*worker.Worker)
    If *worker\mutex : LockMutex(*worker\mutex) : *worker\stopRequested=1 : UnlockMutex(*worker\mutex) : EndIf
  EndProcedure
  Procedure.i State(*worker.Worker)
    Protected value.i=#Failed
    If *worker\mutex : LockMutex(*worker\mutex) : value=*worker\state : UnlockMutex(*worker\mutex) : EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.i Finished(*worker.Worker)
    Protected value.i=#True
    If *worker\mutex : LockMutex(*worker\mutex) : value=*worker\finished : UnlockMutex(*worker\mutex) : EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.i Sent(*worker.Worker)
    Protected value.i
    If *worker\mutex : LockMutex(*worker\mutex) : value=*worker\sent : UnlockMutex(*worker\mutex) : EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.i Status(*worker.Worker,*lastSent.Quad)
    Protected value.i
    If Not *worker\mutex Or Not *lastSent : ProcedureReturn #False : EndIf
    LockMutex(*worker\mutex) : value=*worker\statusAttached : *lastSent\q=*worker\lastSent : UnlockMutex(*worker\mutex)
    ProcedureReturn value
  EndProcedure
  Procedure.i Quiescent(*worker.Worker)
    Protected value.i=#True
    If *worker\mutex
      LockMutex(*worker\mutex) : value=Bool(Not *worker\statusAttached And Not *worker\sourceBusy) : UnlockMutex(*worker\mutex)
    EndIf
    ProcedureReturn value
  EndProcedure
  Procedure.i DropInfo(*worker.Worker,*count.Quad)
    Protected reason.i
    If Not *worker\mutex Or Not *count : ProcedureReturn 0 : EndIf
    LockMutex(*worker\mutex) : *count\q=*worker\dropCount : reason=*worker\dropReason : UnlockMutex(*worker\mutex)
    ProcedureReturn reason
  EndProcedure
  Procedure DropDetails(*worker.Worker,*kind.Integer,*socketError.Integer,*bytesSent.Quad)
    If Not *worker\mutex Or Not *kind Or Not *socketError Or Not *bytesSent : ProcedureReturn : EndIf
    LockMutex(*worker\mutex)
    *kind\i=*worker\transportFailure : *socketError\i=*worker\socketError : *bytesSent\q=*worker\bytesSent
    UnlockMutex(*worker\mutex)
  EndProcedure
  Procedure.i Join(*worker.Worker)
    Protected result.i
    If Not *worker\thread Or Not Finished(*worker) : ProcedureReturn #False : EndIf
    WaitThread(*worker\thread) : *worker\thread=0
    result=Bool(*worker\state=#Stopped)
    FreeMutex(*worker\mutex) : *worker\mutex=0 : *worker\bind="" : *worker\source=0 : *worker\grant=0
    ProcedureReturn result
  EndProcedure
EndModule
