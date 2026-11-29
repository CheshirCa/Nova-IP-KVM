; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Dedicated video-receiver worker. It never touches the control socket.
; The control-session owner must request stop before freeing this worker.
DeclareModule VideoReceiverWorker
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
    host.s
    port.i
    token.a[32]
    mailbox.LatestFrame::Mailbox
    width.i
    height.i
    formatSeen.i
    lastFrame.q
    count.q
    error.i
  EndStructure
  Declare.i Start(*worker.Worker,host.s,port.i,*token)
  Declare RequestStop(*worker.Worker)
  Declare.i State(*worker.Worker)
  Declare.i Finished(*worker.Worker)
  Declare.i FailureCode(*worker.Worker)
  Declare.i Take(*worker.Worker,*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad,*width.Integer,*height.Integer)
  Declare.i Join(*worker.Worker)
EndDeclareModule
Module VideoReceiverWorker
  Procedure.i IsStopping(*worker.Worker)
    Protected value.i
    LockMutex(*worker\mutex) : value=*worker\stopRequested : UnlockMutex(*worker\mutex)
    ProcedureReturn value
  EndProcedure
  Procedure Main(*worker.Worker)
    Protected session.VideoSession::State, result.i, size.i, count.q, failed.i, now.q
    If Not IsStopping(*worker)
      result=VideoSession::Start(@session,*worker\host,*worker\port,@*worker\token[0])
    EndIf
    FillMemory(@*worker\token[0],32)
    If result
      LockMutex(*worker\mutex) : *worker\state=#Running : UnlockMutex(*worker\mutex)
      While Not IsStopping(*worker)
        result=VideoSession::Poll(@session)
        ; Preserve the VideoSession error for the client status, without
        ; logging frame contents or session credentials.
        If result<0 : failed=100+session\error : Break : EndIf
        If result=1
          ; No frame from the previous format may be delivered afterwards.
          LatestFrame::Clear(@*worker\mailbox)
          LockMutex(*worker\mutex)
          *worker\width=session\parser\width : *worker\height=session\parser\height : *worker\formatSeen=1
          UnlockMutex(*worker\mutex)
          VideoSession::Consume(@session)
        ElseIf result=2
          size=VideoProtocol::MessageLength(@session\parser)-32
          count+1 : now=ElapsedMilliseconds()
          If Not LatestFrame::Put(@*worker\mailbox,session\parser\memory+32,size,count,now*1000)
            failed=2 : Break
          EndIf
          LockMutex(*worker\mutex)
          *worker\lastFrame=now : *worker\count=count
          UnlockMutex(*worker\mutex)
          VideoSession::Consume(@session)
        Else
          Delay(2)
        EndIf
      Wend
    ElseIf Not IsStopping(*worker)
      failed=3
    EndIf
    VideoSession::Stop(@session)
    LockMutex(*worker\mutex)
    If failed : *worker\state=#Failed : *worker\error=failed
    Else : *worker\state=#Stopped : EndIf
    *worker\finished=#True
    UnlockMutex(*worker\mutex)
  EndProcedure
  Procedure.i Start(*worker.Worker,host.s,port.i,*token)
    If *worker\thread Or *worker\mutex Or host="" Or port<1 Or port>65535 Or Not *token : ProcedureReturn #False : EndIf
    If Not LatestFrame::Init(@*worker\mailbox) : ProcedureReturn #False : EndIf
    *worker\mutex=CreateMutex()
    If Not *worker\mutex : LatestFrame::Close(@*worker\mailbox) : ProcedureReturn #False : EndIf
    *worker\host=host : *worker\port=port : CopyMemory(*token,@*worker\token[0],32)
    *worker\state=#Starting : *worker\stopRequested=0 : *worker\finished=0 : *worker\formatSeen=0
    *worker\width=0 : *worker\height=0 : *worker\lastFrame=0 : *worker\count=0 : *worker\error=0
    *worker\thread=CreateThread(@Main(),*worker)
    If Not *worker\thread
      FillMemory(@*worker\token[0],32) : FreeMutex(*worker\mutex) : *worker\mutex=0
      LatestFrame::Close(@*worker\mailbox) : *worker\host="" : ProcedureReturn #False
    EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure RequestStop(*worker.Worker)
    If *worker\mutex
      LockMutex(*worker\mutex) : *worker\stopRequested=#True : UnlockMutex(*worker\mutex)
    EndIf
  EndProcedure
  Procedure.i State(*worker.Worker)
    Protected result.i=#Failed
    If *worker\mutex : LockMutex(*worker\mutex) : result=*worker\state : UnlockMutex(*worker\mutex) : EndIf
    ProcedureReturn result
  EndProcedure
  Procedure.i Finished(*worker.Worker)
    Protected result.i=#True
    If *worker\mutex : LockMutex(*worker\mutex) : result=*worker\finished : UnlockMutex(*worker\mutex) : EndIf
    ProcedureReturn result
  EndProcedure
  Procedure.i FailureCode(*worker.Worker)
    Protected result.i
    If *worker\mutex : LockMutex(*worker\mutex) : result=*worker\error : UnlockMutex(*worker\mutex) : EndIf
    ProcedureReturn result
  EndProcedure
  Procedure.i Take(*worker.Worker,*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad,*width.Integer,*height.Integer)
    Protected result.i
    If Not *worker\mutex Or Not *width Or Not *height : ProcedureReturn -1 : EndIf
    ; Hold status mutex while taking the frame so dimensions cannot change
    ; between reading the metadata and consuming the mailbox.
    LockMutex(*worker\mutex)
    result=LatestFrame::Take(@*worker\mailbox,*destination,capacity,*length,*sequence,*timestamp)
    If result=1 : *width\i=*worker\width : *height\i=*worker\height : EndIf
    UnlockMutex(*worker\mutex)
    ProcedureReturn result
  EndProcedure
  Procedure.i Join(*worker.Worker)
    Protected result.i
    If Not *worker\thread Or Not Finished(*worker) : ProcedureReturn #False : EndIf
    WaitThread(*worker\thread) : *worker\thread=0
    result=Bool(*worker\state=#Stopped)
    LatestFrame::Close(@*worker\mailbox)
    FreeMutex(*worker\mutex) : *worker\mutex=0 : *worker\host=""
    ProcedureReturn result
  EndProcedure
EndModule
