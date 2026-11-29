; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Non-GUI client session. Call Tick frequently from a dedicated network owner.
; Start may block on connect. The supplied password is copied to allocated RAM,
; cleared after challenge processing or on any failure, and is never logged.
DeclareModule ClientSession
  Structure Session
    connection.i
    parser.Protocol::Parser
    stage.i
    user.s
    password.i
    passwordSize.i
    deadline.q
    interval.i
    timeout.i
    testMode.i
    video.i
    hid.i
    captured.i
    token.a[32]
    channelNames.s[17]
    pingPending.i
    pingSent.q
    nextPing.q
    nonce.q
    lastError.i
    actionReady.i
    actionKind.i
    actionArgument.i
    actionResult.i
  EndStructure
  Declare.i Start(*s.Session,host.s,port.i,user.s,*password,passwordSize.i)
  Declare.i Tick(*s.Session)
  Declare.i Send(*s.Session,kind.i,*payload,length.i)
  Declare Stop(*s.Session,notify.i)
EndDeclareModule
Module ClientSession
  Procedure WipePassword(*s.Session)
    If *s\password
      FillMemory(*s\password,*s\passwordSize)
      FreeMemory(*s\password) : *s\password=0 : *s\passwordSize=0
    EndIf
  EndProcedure
  Procedure Stop(*s.Session,notify.i)
    Protected i.i
    If *s\connection
      If notify And *s\stage=5 : ControlTransport::Send(*s\connection,$29,0,0) : EndIf
      CloseNetworkConnection(*s\connection) : *s\connection=0
    EndIf
    WipePassword(*s)
    FillMemory(@*s\token[0],32)
    For i=1 To 16 : *s\channelNames[i]="" : Next
    *s\user="" : *s\stage=0 : *s\parser\used=0 : *s\captured=0
    FillMemory(@*s\parser\bytes[0],Protocol::#Capacity) : *s\actionReady=0 : *s\testMode=0
    *s\pingPending=0 : *s\video=0 : *s\hid=0
  EndProcedure
  Procedure.i Fail(*s.Session,code.i)
    Stop(*s,#False) : *s\lastError=code
    ProcedureReturn #False
  EndProcedure
  Procedure.i Start(*s.Session,host.s,port.i,user.s,*password,passwordSize.i)
    Protected nameLength.i, decoded.String
    Protected Dim hello.a(66)
    If *s\connection Or passwordSize<1 Or passwordSize>1024 Or Not *password Or port<1 Or port>65535 : ProcedureReturn #False : EndIf
    nameLength=StringByteLength(user,#PB_UTF8)
    If nameLength<1 Or nameLength>64 : ProcedureReturn #False : EndIf
    PokeS(@hello(2),user,-1,#PB_UTF8)
    If Not Identity::Decode(@hello(2),nameLength,@decoded) Or decoded\s<>user : ProcedureReturn #False : EndIf
    *s\password=AllocateMemory(passwordSize)
    If Not *s\password : ProcedureReturn #False : EndIf
    CopyMemory(*password,*s\password,passwordSize) : *s\passwordSize=passwordSize : *s\user=user
    *s\connection=OpenNetworkConnection(host,port,#PB_Network_TCP,5000)
    If Not *s\connection : ProcedureReturn Fail(*s,1) : EndIf
    If Not ControlTransport::DisableNagle(*s\connection) : ProcedureReturn Fail(*s,2) : EndIf
    hello(0)=0 : hello(1)=nameLength
    If Not ControlTransport::Send(*s\connection,$10,@hello(0),nameLength+2) : ProcedureReturn Fail(*s,3) : EndIf
    *s\stage=1 : *s\deadline=ElapsedMilliseconds()+30000 : *s\lastError=0
    ProcedureReturn #True
  EndProcedure
  Procedure.i ProcessFrame(*s.Session)
    Protected length.i=Protocol::MessageLength(@*s\parser)-12, kind.i=Protocol::MessageType(@*s\parser)
    Protected *body=@*s\parser\bytes[12], iterations.i, i.i, count.i, pos.i, channel.i, nameLength.i
    Protected name.String
    Protected Dim proof.a(31)
    Protected Dim pong.a(7)
    If kind=1 : ProcedureReturn #False : EndIf
    Select *s\stage
      Case 1
        If kind<>$11 Or length<>52 : ProcedureReturn #False : EndIf
        If Not ClientAuth::Respond(*s\user,*s\password,*s\passwordSize,*body,length,@proof(0)) : ProcedureReturn #False : EndIf
        WipePassword(*s)
        If Not ControlTransport::Send(*s\connection,$12,@proof(0),32) : FillMemory(@proof(0),32) : ProcedureReturn #False : EndIf
        FillMemory(@proof(0),32) : *s\stage=2
      Case 2
        If kind<>$13 Or length<>32 : ProcedureReturn #False : EndIf
        CopyMemory(*body,@*s\token[0],32) : *s\stage=3
      Case 3
        If kind<>$14 Or length<>12 : ProcedureReturn #False : EndIf
        *s\interval=PeekA(*body)*16777216+PeekA(*body+1)*65536+PeekA(*body+2)*256+PeekA(*body+3)
        *s\timeout=PeekA(*body+4)*16777216+PeekA(*body+5)*65536+PeekA(*body+6)*256+PeekA(*body+7)
        If *s\interval<500 Or *s\interval>5000 Or *s\timeout<2000 Or *s\timeout>30000 Or *s\timeout<3**s\interval : ProcedureReturn #False : EndIf
        If PeekA(*body+8) Or PeekA(*body+9) Or PeekA(*body+10) Or PeekA(*body+11)>1 : ProcedureReturn #False : EndIf
        *s\testMode=PeekA(*body+11) : *s\nextPing=ElapsedMilliseconds()+*s\interval : *s\stage=4
      Case 4
        If kind<>$2A Or length<1 : ProcedureReturn #False : EndIf
        count=PeekA(*body) : pos=1
        If count>16 : ProcedureReturn #False : EndIf
        For i=1 To count
          If pos+2>length : ProcedureReturn #False : EndIf
          channel=PeekA(*body+pos) : nameLength=PeekA(*body+pos+1) : pos+2
          If channel<1 Or channel>16 Or nameLength<1 Or nameLength>128 Or pos+nameLength>length Or *s\channelNames[channel]<>"" : ProcedureReturn #False : EndIf
          If Not Identity::Decode(*body+pos,nameLength,@name) : ProcedureReturn #False : EndIf
          *s\channelNames[channel]=name\s : pos+nameLength
        Next
        If pos<>length : ProcedureReturn #False : EndIf
        *s\stage=5
      Case 5
        Select kind
          Case $20
            If length<>4 Or PeekA(*body)>2 Or PeekA(*body+1)>2 Or PeekA(*body+2)>1 Or PeekA(*body+3)<>0 : ProcedureReturn #False : EndIf
            *s\video=PeekA(*body) : *s\hid=PeekA(*body+1) : *s\captured=PeekA(*body+2)
          Case 3
            If length<>8 Or Not *s\pingPending : ProcedureReturn #False : EndIf
            For i=0 To 7 : pong(i)=PeekA(*body+i) : Next
            For i=0 To 7
              If pong(i)<>((*s\nonce >> ((7-i)*8))&255) : ProcedureReturn #False : EndIf
            Next
            *s\pingPending=0
          Case $28
            If length<>4 Or PeekA(*body+2)>2 Or PeekA(*body+3)<>0 : ProcedureReturn #False : EndIf
            *s\actionKind=PeekA(*body) : *s\actionArgument=PeekA(*body+1)
            *s\actionResult=PeekA(*body+2) : *s\actionReady=#True
          Default
            ProcedureReturn #False
        EndSelect
      Default
        ProcedureReturn #False
    EndSelect
    ProcedureReturn #True
  EndProcedure
  Procedure.i Send(*s.Session,kind.i,*payload,length.i)
    If *s\stage<>5 : ProcedureReturn #False : EndIf
    If Not ControlTransport::Send(*s\connection,kind,*payload,length) : ProcedureReturn Fail(*s,4) : EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure.i Tick(*s.Session)
    Protected event.i,n.i,available.i,length.i,iterations.i,i.i,now.q
    Protected Dim chunk.a(4095)
    Protected Dim nonceBytes.a(7)
    If Not *s\connection : ProcedureReturn #False : EndIf
    now=ElapsedMilliseconds()
    If *s\stage<5 And now>=*s\deadline : ProcedureReturn Fail(*s,5) : EndIf
    If *s\stage=5
      If *s\pingPending And now-*s\pingSent>=*s\timeout : ProcedureReturn Fail(*s,6) : EndIf
      If Not *s\pingPending And now>=*s\nextPing
        *s\nonce+1
        For i=0 To 7 : nonceBytes(i)=(*s\nonce >> ((7-i)*8))&255 : Next
        If Not ControlTransport::Send(*s\connection,2,@nonceBytes(0),8) : ProcedureReturn Fail(*s,7) : EndIf
        *s\pingPending=1 : *s\pingSent=now : *s\nextPing=now+*s\interval
      EndIf
    EndIf
    event=NetworkClientEvent(*s\connection)
    If event=#PB_NetworkEvent_Disconnect : ProcedureReturn Fail(*s,8) : EndIf
    If event=#PB_NetworkEvent_Data
      available=Protocol::#Capacity-*s\parser\used : If available>4096 : available=4096 : EndIf
      If available<=0 : ProcedureReturn Fail(*s,9) : EndIf
      n=ReceiveNetworkData(*s\connection,@chunk(0),available)
      If n<=0 Or Not Protocol::Feed(@*s\parser,@chunk(0),n) : ProcedureReturn Fail(*s,10) : EndIf
    EndIf
    For iterations=1 To 32
      length=Protocol::MessageLength(@*s\parser)
      If length<0 : ProcedureReturn Fail(*s,11) : EndIf
      If length=0 : Break : EndIf
      If Not ProcessFrame(*s) : ProcedureReturn Fail(*s,12) : EndIf
      Protocol::Consume(@*s\parser)
    Next
    ProcedureReturn #True
  EndProcedure
EndModule
