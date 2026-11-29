; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Video I/O belongs to a dedicated network worker, never the capture callback.
; On any error/timeout the caller must close the video socket, because a partial
; message cannot be replaced safely. PB exposes no socket send-timeout option.
DeclareModule VideoTransport
  Prototype.i ContinueFunction(*context)
  Declare.i SetSendTimeout(connection.i,timeoutMs.i)
  Declare.i SendFormat(connection.i,width.i,height.i,fpsNum.q,fpsDen.q,timeoutMs.i)
  Declare.i SendFrame(connection.i,*jpeg,length.i,sequence.q,timestamp.q,timeoutMs.i)
  Declare.i SendFrameCancelable(connection.i,*jpeg,length.i,sequence.q,timestamp.q,timeoutMs.i,keepGoing.ContinueFunction,*context)
  Declare FailureDetails(*kind.Integer,*socketError.Integer,*bytesSent.Quad)
  Declare.q RetryCount()
EndDeclareModule
Module VideoTransport
  ; The caller owns the sender thread; details are read by that thread before
  ; it records a disconnect. They contain counts/errors only, never frame data.
  ; Winsock fd_set stores one SOCKET at an 8-byte aligned offset on x64.
  Structure WriteSet
    count.l
    padding.l
    socket.i
  EndStructure
  Structure WaitTime
    seconds.l
    micros.l
  EndStructure
  Global failureKind.i, failureSocket.i, failureBytes.q, wouldBlockCount.q
  Procedure FailureDetails(*kind.Integer,*socketError.Integer,*bytesSent.Quad)
    *kind\i=failureKind : *socketError\i=failureSocket : *bytesSent\q=failureBytes
  EndProcedure
  Procedure.q RetryCount() : ProcedureReturn wouldBlockCount : EndProcedure
  Procedure.i WaitWritable(connection.i,waitMs.i)
    Protected set.WriteSet, timeout.WaitTime
    set\count=1 : set\socket=ConnectionID(connection)
    timeout\seconds=waitMs/1000 : timeout\micros=(waitMs%1000)*1000
    ProcedureReturn select_(0,0,@set,0,@timeout)
  EndProcedure
  Procedure.i SetSendTimeout(connection.i,timeoutMs.i)
    Protected value.l=timeoutMs
    If timeoutMs<1 Or timeoutMs>30000 : ProcedureReturn #False : EndIf
    ; Winsock SO_SNDTIMEO limits an individual blocking send.
    ProcedureReturn Bool(setsockopt_(ConnectionID(connection),$FFFF,$1005,@value,SizeOf(Long))=0)
  EndProcedure
  Procedure.i SendAll(connection.i,*bytes,length.i,deadline.q,keepGoing.ContinueFunction=0,*context=0)
    Protected done.i, amount.i, sent.i, remaining.i, socketError.i, ready.i, waitMs.i
    If Not *bytes Or length<1 : ProcedureReturn #False : EndIf
    While done<length
      If keepGoing And Not keepGoing(*context) : failureKind=1 : ProcedureReturn #False : EndIf
      remaining=deadline-ElapsedMilliseconds()
      If remaining>250 : remaining=250 : EndIf
      If remaining<=0 : failureKind=2 : ProcedureReturn #False : EndIf
      If Not SetSendTimeout(connection,remaining) : failureKind=3 : failureSocket=WSAGetLastError_() : ProcedureReturn #False : EndIf
      amount=length-done : If amount>65536 : amount=65536 : EndIf
      sent=SendNetworkData(connection,*bytes+done,amount)
      If sent<=0 Or sent>amount
        socketError=WSAGetLastError_()
        If sent<0 And socketError=10035
          ; Nonblocking send buffer is full: wait briefly, preserve the partial
          ; frame and recheck cancellation and the original overall deadline.
          wouldBlockCount+1 : waitMs=remaining : If waitMs>25 : waitMs=25 : EndIf
          ready=WaitWritable(connection,waitMs)
          If ready<0 : failureKind=4 : failureSocket=WSAGetLastError_() : ProcedureReturn #False : EndIf
          Continue
        EndIf
        failureKind=4 : failureSocket=socketError : ProcedureReturn #False
      EndIf
      done+sent : failureBytes+sent
    Wend
    ProcedureReturn #True
  EndProcedure
  Procedure.i SendFormat(connection.i,width.i,height.i,fpsNum.q,fpsDen.q,timeoutMs.i)
    Protected Dim packet.a(25)
    failureKind=0 : failureSocket=0 : failureBytes=0 : wouldBlockCount=0
    If timeoutMs<1 Or timeoutMs>30000 Or Not VideoWire::Format(@packet(0),26,width,height,fpsNum,fpsDen) : failureKind=5 : ProcedureReturn #False : EndIf
    ProcedureReturn SendAll(connection,@packet(0),26,ElapsedMilliseconds()+timeoutMs)
  EndProcedure
  Procedure.i SendFrameCancelable(connection.i,*jpeg,length.i,sequence.q,timestamp.q,timeoutMs.i,keepGoing.ContinueFunction,*context)
    Protected Dim header.a(31)
    Protected deadline.q
    failureKind=0 : failureSocket=0 : failureBytes=0 : wouldBlockCount=0
    If Not *jpeg Or timeoutMs<1 Or timeoutMs>30000 Or Not VideoWire::FrameHeader(@header(0),32,length,sequence,timestamp) : failureKind=5 : ProcedureReturn #False : EndIf
    deadline=ElapsedMilliseconds()+timeoutMs
    If Not SendAll(connection,@header(0),32,deadline,keepGoing,*context) : ProcedureReturn #False : EndIf
    ProcedureReturn SendAll(connection,*jpeg,length,deadline,keepGoing,*context)
  EndProcedure
  Procedure.i SendFrame(connection.i,*jpeg,length.i,sequence.q,timestamp.q,timeoutMs.i)
    ProcedureReturn SendFrameCancelable(connection,*jpeg,length,sequence,timestamp,timeoutMs,0,0)
  EndProcedure
EndModule
