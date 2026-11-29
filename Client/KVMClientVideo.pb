; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

EnableExplicit
; Experimental video client; optional DPAPI-protected saved credentials.
; WinAPI is needed for physical scan codes and relative Raw Input: PB canvas
; events expose virtual keys and pointer coordinates instead.
XIncludeFile "Protocol.pbi"
XIncludeFile "Authentication.pbi"
XIncludeFile "Identity.pbi"
XIncludeFile "ControlTransport.pbi"
XIncludeFile "ClientAuth.pbi"
XIncludeFile "ClientSession.pbi"
XIncludeFile "KeyboardMap.pbi"
XIncludeFile "MouseMotion.pbi"
XIncludeFile "JPEGFrame.pbi"
XIncludeFile "VideoProtocol.pbi"
XIncludeFile "VideoSession.pbi"
XIncludeFile "LatestFrame.pbi"
XIncludeFile "VideoReceiverWorker.pbi"
XIncludeFile "ClientSettings.pbi"

Enumeration
  #Host : #Port : #User : #Password : #Connect : #Disconnect : #OSD : #CAD
  #Area : #Status : #VideoPort : #SaveSettings : #AuthorLink : #ChannelBase=100
EndEnumeration
Structure RawDevice
  usagePage.w
  usage.w
  flags.l
  target.i
EndStructure
Global session.ClientSession::Session, oldProc.i, rawOn.i, hooked.i, cursorClipped.i
Global keyboardHook.i
Global captured.i, pendingCapture.i, skipLeftUp.i, wasReady.i
Global queuedAction.i, queuedArgument.i
Global videoWorker.VideoReceiverWorker::Worker, *frameBuffer, videoStarted.i, videoHost.s, videoPort.i
Global frameTime.q, videoImage.i
Global Dim keys.a(255)
Declare ReleaseInput()
Declare SendPair(kind.i, a.i, b.i)
Declare.i VideoReady()

Procedure SetStatus(text.s)
  SetGadgetText(#Status,text)
EndProcedure
Procedure.i SaveSettings()
  Protected values.ClientSettings::Values, ok.i
  values\host=GetGadgetText(#Host) : values\port=GetGadgetText(#Port)
  values\user=GetGadgetText(#User) : values\password=GetGadgetText(#Password)
  values\videoPort=GetGadgetText(#VideoPort)
  ok=ClientSettings::Save(@values) : values\password=""
  ProcedureReturn ok
EndProcedure
Procedure StopRaw()
  Protected device.RawDevice
  If rawOn
    device\usagePage=1 : device\usage=2 : device\flags=1 : device\target=0
    RegisterRawInputDevices_(@device,1,SizeOf(RawDevice)) : rawOn=0
  EndIf
EndProcedure
Procedure.i StartRaw()
  Protected device.RawDevice
  device\usagePage=1 : device\usage=2 : device\target=WindowID(0)
  rawOn=Bool(RegisterRawInputDevices_(@device,1,SizeOf(RawDevice)))
  ProcedureReturn rawOn
EndProcedure
; Return the displayed image rectangle in Canvas client coordinates.
Procedure.i VideoBounds(*bounds.RECT)
  Protected client.RECT, width.i, height.i, drawWidth.i, drawHeight.i
  If Not GetClientRect_(GadgetID(#Area),@client) : ProcedureReturn #False : EndIf
  width=client\right-client\left : height=client\bottom-client\top
  If Not videoImage Or width<1 Or height<1 : ProcedureReturn #False : EndIf
  drawWidth=width : drawHeight=width*ImageHeight(videoImage)/ImageWidth(videoImage)
  If drawHeight>height : drawHeight=height : drawWidth=height*ImageWidth(videoImage)/ImageHeight(videoImage) : EndIf
  If drawWidth<1 Or drawHeight<1 : ProcedureReturn #False : EndIf
  *bounds\left=(width-drawWidth)/2 : *bounds\top=(height-drawHeight)/2
  *bounds\right=*bounds\left+drawWidth : *bounds\bottom=*bounds\top+drawHeight
  ProcedureReturn #True
EndProcedure
; Canvas mouse events alone cannot confine the Windows cursor. Use ClipCursor
; only while this window owns input and always release it on every exit path.
Procedure.i ClipInputCursor()
  Protected bounds.RECT, topLeft.POINT, bottomRight.POINT
  If Not VideoBounds(@bounds) : ProcedureReturn #False : EndIf
  topLeft\x=bounds\left : topLeft\y=bounds\top
  bottomRight\x=bounds\right : bottomRight\y=bounds\bottom
  If Not ClientToScreen_(GadgetID(#Area),@topLeft) Or Not ClientToScreen_(GadgetID(#Area),@bottomRight) : ProcedureReturn #False : EndIf
  bounds\left=topLeft\x : bounds\top=topLeft\y
  bounds\right=bottomRight\x : bounds\bottom=bottomRight\y
  If bounds\right<=bounds\left Or bounds\bottom<=bounds\top : ProcedureReturn #False : EndIf
  cursorClipped=Bool(ClipCursor_(@bounds))
  ProcedureReturn cursorClipped
EndProcedure
Procedure ReleaseInput()
  If keyboardHook : UnhookWindowsHookEx_(keyboardHook) : keyboardHook=0 : EndIf
  If cursorClipped : ClipCursor_(0) : cursorClipped=0 : EndIf
  If captured : SetGadgetAttribute(#Area,#PB_Canvas_Cursor,#PB_Cursor_Default) : EndIf
  If (captured Or pendingCapture Or session\captured) And session\stage=5
    ClientSession::Send(@session,$22,0,0)
  EndIf
  captured=0 : pendingCapture=0 : skipLeftUp=0
  FillMemory(@keys(0),256)
  StopRaw()
EndProcedure
Procedure SendPair(kind.i,a.i,b.i)
  Protected Dim dataBytes.a(1)
  If Not captured Or session\stage<>5 : ProcedureReturn : EndIf
  If Not VideoReady() : ReleaseInput() : ProcedureReturn : EndIf
  dataBytes(0)=a & 255 : dataBytes(1)=b & 255
  If Not ClientSession::Send(@session,kind,@dataBytes(0),2) : ReleaseInput() : EndIf
EndProcedure
Procedure RawMouse(handle.i)
  Protected Dim buffer.a(63)
  Protected size.l=64, n.l, dx.i, dy.i, x.i, y.i
  If Not captured Or Not rawOn : ProcedureReturn : EndIf
  n=GetRawInputData_(handle,$10000003,@buffer(0),@size,24)
  If n<48 Or PeekL(@buffer(0))<>0 Or (PeekU(@buffer(24)) & 1) : ProcedureReturn : EndIf
  dx=PeekL(@buffer(36)) : dy=PeekL(@buffer(40))
  While dx Or dy
    x=MouseMotion::Chunk(dx) : y=MouseMotion::Chunk(dy)
    SendPair($25,x,y)
    If Not captured : Break : EndIf
    dx-x : dy-y
  Wend
EndProcedure
; The low-level hook is installed only during explicit capture. Windows handles
; system shortcuts before Canvas events. Post to the window without network I/O
; in the hook, and ignore events as soon as focus or capture is lost.
Procedure.i KeyboardHook(code.i, message.i, *data)
  Protected scan.i, flags.i, key.i, down.i
  If code>=0 And *data And captured And GetForegroundWindow_()=WindowID(0) And GetFocus_()=GadgetID(#Area)
    If message=#WM_KEYDOWN Or message=#WM_KEYUP Or message=#WM_SYSKEYDOWN Or message=#WM_SYSKEYUP
      scan=PeekL(*data+4) : flags=PeekL(*data+8)
      If flags & 1 : scan | $E000 : EndIf
      key=KeyboardMap::FromScan(scan)
      If key
        down=Bool(message=#WM_KEYDOWN Or message=#WM_SYSKEYDOWN)
        If PostMessage_(WindowID(0),#WM_APP+17,key,down) : ProcedureReturn 1 : EndIf
      EndIf
    EndIf
  EndIf
  ProcedureReturn CallNextHookEx_(keyboardHook,code,message,*data)
EndProcedure
Procedure.i WindowCallback(hwnd.i,message.i,wparam.i,lparam.i)
  Select message
    Case #WM_INPUT : RawMouse(lparam)
    Case #WM_APP+17
      If captured And GetForegroundWindow_()=WindowID(0) And GetFocus_()=GadgetID(#Area) And wparam>0 And wparam<256
        If lparam And Not keys(wparam)
          keys(wparam)=1 : SendPair($23,wparam,1)
        ElseIf Not lparam And keys(wparam)
          keys(wparam)=0 : SendPair($23,wparam,0)
        EndIf
        If keys(81) And keys(83) : ReleaseInput() : SetStatus("Input released: right Ctrl+Alt") : EndIf
      EndIf
      ProcedureReturn 0
    Case #WM_ACTIVATE : If (wparam & $FFFF)=0 : ReleaseInput() : EndIf
    Case #WM_SIZE,#WM_MOVE,#WM_ENTERSIZEMOVE : If captured Or pendingCapture : ReleaseInput() : EndIf
  EndSelect
  ProcedureReturn #PB_ProcessPureBasicEvents
EndProcedure
Procedure.i CanvasCallback(hwnd.i,message.i,wparam.i,lparam.i)
  Protected scan.i, code.i, down.i
  If message=#WM_KILLFOCUS : ReleaseInput() : EndIf
  If captured
    Select message
      Case #WM_GETDLGCODE : ProcedureReturn #DLGC_WANTALLKEYS
      Case #WM_KEYDOWN,#WM_KEYUP,#WM_SYSKEYDOWN,#WM_SYSKEYUP
        If (GetKeyState_(#VK_RCONTROL) & $8000) And (GetKeyState_(#VK_RMENU) & $8000)
          ReleaseInput() : SetStatus("Input released: right Ctrl+Alt") : ProcedureReturn 0
        EndIf
        scan=(lparam>>16)&$FF : If lparam & $01000000 : scan | $E000 : EndIf
        code=KeyboardMap::FromScan(scan) : down=Bool(message=#WM_KEYDOWN Or message=#WM_SYSKEYDOWN)
        If code>0
          If down And Not keys(code) : keys(code)=1 : SendPair($23,code,1)
          ElseIf Not down And keys(code) : keys(code)=0 : SendPair($23,code,0) : EndIf
        EndIf
        ProcedureReturn 0
      Case #WM_CHAR,#WM_SYSCHAR,#WM_DEADCHAR,#WM_SYSDEADCHAR : ProcedureReturn 0
    EndSelect
  EndIf
  ProcedureReturn CallWindowProc_(oldProc,hwnd,message,wparam,lparam)
EndProcedure
Procedure.i TabHook(code.i,removeFlag.i,*msg.MSG)
  Protected down.i
  If code>=0 And removeFlag=#PM_REMOVE And *msg And captured And *msg\hwnd=GadgetID(#Area)
    If (*msg\message=#WM_KEYDOWN Or *msg\message=#WM_SYSKEYDOWN) And (GetKeyState_(#VK_RCONTROL) & $8000) And (GetKeyState_(#VK_RMENU) & $8000)
      *msg\message=#WM_NULL : ReleaseInput() : SetStatus("Input released: right Ctrl+Alt")
    EndIf
  EndIf
  If code>=0 And removeFlag=#PM_REMOVE And *msg And captured And *msg\hwnd=GadgetID(#Area) And *msg\wParam=#VK_TAB
    If *msg\message=#WM_KEYDOWN Or *msg\message=#WM_KEYUP
      down=Bool(*msg\message=#WM_KEYDOWN) : *msg\message=#WM_NULL
      If down And Not keys(40) : keys(40)=1 : SendPair($23,40,1)
      ElseIf Not down And keys(40) : keys(40)=0 : SendPair($23,40,0) : EndIf
    EndIf
  EndIf
  ProcedureReturn CallNextHookEx_(hooked,code,removeFlag,*msg)
EndProcedure
Procedure.i VideoReady()
  ProcedureReturn Bool(session\stage=5 And session\video=1 And videoWorker\thread And VideoReceiverWorker::State(@videoWorker)=VideoReceiverWorker::#Running And frameTime>0 And ElapsedMilliseconds()-frameTime<3000)
EndProcedure
Procedure DrawVideo()
  Protected width.i=GadgetWidth(#Area), height.i=GadgetHeight(#Area), bounds.RECT
  If width<1 Or height<1 : ProcedureReturn : EndIf
  If StartDrawing(CanvasOutput(#Area))
    Box(0,0,width,height,RGB(35,35,35))
    If VideoBounds(@bounds)
      DrawImage(ImageID(videoImage),bounds\left,bounds\top,bounds\right-bounds\left,bounds\bottom-bounds\top)
    Else
      DrawingMode(#PB_2DDrawing_Transparent)
      DrawText(20,20,"No current video frames. Signal availability is unknown.",RGB(255,255,255))
      DrawText(20,45,"Right Ctrl+Alt releases input.",RGB(255,210,70))
    EndIf
    StopDrawing()
  EndIf
EndProcedure
Procedure ClearVideo()
  frameTime=0
  If videoImage : FreeImage(videoImage) : videoImage=0 : EndIf
  DrawVideo()
EndProcedure
Procedure ResizeClient()
  Protected width.i=WindowWidth(0), height.i=WindowHeight(0)
  If width<100 Or height<160 : ProcedureReturn : EndIf
  ResizeGadget(#Area,10,110,width-20,height-160)
  ResizeGadget(#Status,10,height-40,width-245,30)
  ResizeGadget(#AuthorLink,width-225,height-40,215,22)
  DrawVideo()
EndProcedure
Procedure PollVideo()
  Protected length.Integer, sequence.Quad, timestamp.Quad, width.Integer, height.Integer
  Protected result.i, img.i, failure.i
  If videoWorker\thread
    If VideoReceiverWorker::Finished(@videoWorker)
      failure=VideoReceiverWorker::FailureCode(@videoWorker)
      ReleaseInput() : ClearVideo() : VideoReceiverWorker::Join(@videoWorker)
      If session\stage=5 And failure : SetStatus("Video connection stopped; diagnostic code "+Str(failure)) : EndIf
    Else
      result=VideoReceiverWorker::Take(@videoWorker,*frameBuffer,LatestFrame::#MaxBytes,@length,@sequence,@timestamp,@width,@height)
      If result=1
        img=JPEGFrame::Decode(*frameBuffer,length\i,width\i,height\i)
        If img And ElapsedMilliseconds()-timestamp\q/1000<3000
          If videoImage And captured
            If ImageWidth(videoImage)<>ImageWidth(img) Or ImageHeight(videoImage)<>ImageHeight(img) : ReleaseInput() : EndIf
          EndIf
          If videoImage : FreeImage(videoImage) : EndIf
          If Not frameTime And Not captured : SetStatus("Receiving video frames; target signal availability is unknown") : EndIf
          videoImage=img : frameTime=timestamp\q/1000
          DrawVideo()
        Else
          If img : FreeImage(img) : EndIf
          ReleaseInput() : ClearVideo()
          If session\stage=5 : SetStatus("Video frame invalid, decode failed, or arrived too late") : EndIf
        EndIf
      EndIf
    EndIf
  EndIf
  If frameTime And ElapsedMilliseconds()-frameTime>=3000
    ReleaseInput() : ClearVideo()
    If session\stage=5
      If session\video<>1 : SetStatus("No frames: server reports video unavailable")
      Else : SetStatus("No recent decoded frames; server still reports video active") : EndIf
    EndIf
  EndIf
EndProcedure
Procedure Connect()
  Protected pw.s, *bytes, count.i, ok.i, port.i
  If session\connection Or videoWorker\thread : ProcedureReturn : EndIf
  videoHost=GetGadgetText(#Host) : videoPort=Val(GetGadgetText(#VideoPort)) : videoStarted=0
  If videoPort<1 Or videoPort>65535 : SetStatus("Invalid video port") : ProcedureReturn : EndIf
  port=Val(GetGadgetText(#Port)) : pw=GetGadgetText(#Password)
  If GetGadgetState(#SaveSettings)
    If Not SaveSettings() : MessageRequester("Nova KVM","Could not save connection settings.",#PB_MessageRequester_Error) : EndIf
  Else
    SetGadgetText(#Password,"")
  EndIf
  count=StringByteLength(pw,#PB_UTF8)
  If count<1 Or count>1024 : pw="" : SetStatus("Invalid password length") : ProcedureReturn : EndIf
  *bytes=AllocateMemory(count+1)
  If Not *bytes : pw="" : ProcedureReturn : EndIf
  PokeS(*bytes,pw,-1,#PB_UTF8) : pw=""
  ok=ClientSession::Start(@session,GetGadgetText(#Host),port,GetGadgetText(#User),*bytes,count)
  FillMemory(*bytes,count+1) : FreeMemory(*bytes)
  If ok : SetStatus("Authenticating...") : Else : SetStatus("Connection failed") : EndIf
EndProcedure
Procedure Disconnect()
  ReleaseInput() : ClientSession::Stop(@session,#True) : VideoReceiverWorker::RequestStop(@videoWorker)
  videoStarted=0 : queuedAction=0 : ClearVideo() : wasReady=0 : SetStatus("Disconnected")
EndProcedure
Procedure RequestAction(action.i,argument.i)
  Protected Dim packet.a(1)
  Protected ready.i=VideoReady()
  If session\stage<>5 Or session\hid<>1 : ProcedureReturn : EndIf
  If action<>2 And Not ready : SetStatus("Action blocked: no current video") : ProcedureReturn : EndIf
  If session\captured Or captured Or pendingCapture
    queuedAction=action : queuedArgument=argument
    ReleaseInput() : SetStatus("Waiting for input release...") : ProcedureReturn
  EndIf
  ReleaseInput()
  packet(0)=action : packet(1)=argument
  ; The protocol flag permits channel requests when video is unavailable.
  If action=2 And ready : packet(1)=argument & 127 : EndIf
  If ClientSession::Send(@session,$27,@packet(0),2) : SetStatus("Action requested; verify target separately") : EndIf
EndProcedure
Procedure RefreshUI()
  Protected enabled.i, i.i, inputReady.i
  If queuedAction
    If session\stage<>5 Or session\hid<>1
      queuedAction=0
    ElseIf Not session\captured And Not captured And Not pendingCapture
      i=queuedAction : queuedAction=0 : RequestAction(i,queuedArgument)
    EndIf
  EndIf
  enabled=Bool(session\stage=5 And session\hid=1)
  If enabled And Not wasReady : SetStatus("Connected. Video frames and target signal are separate states.") : EndIf
  wasReady=enabled
  DisableGadget(#Connect,Bool(session\connection<>0 Or videoWorker\thread<>0))
  DisableGadget(#Disconnect,Bool(session\connection=0))
  DisableGadget(#OSD,Bool(Not enabled Or Not VideoReady())) : DisableGadget(#CAD,Bool(Not enabled Or Not VideoReady()))
  For i=1 To 16
    DisableGadget(#ChannelBase+i,1-enabled)
    If session\channelNames[i]<>"" : GadgetToolTip(#ChannelBase+i,session\channelNames[i]) : EndIf
  Next
  If session\stage=5 And session\testMode
    Disconnect() : SetStatus("This video client requires a production-policy server") : ProcedureReturn
  EndIf
  If session\stage=5 And Not videoStarted
    videoStarted=1
    If Not VideoReceiverWorker::Start(@videoWorker,videoHost,videoPort,@session\token[0]) : SetStatus("Video connection could not be started") : EndIf
  EndIf
  If (captured Or pendingCapture) And Not VideoReady() : ReleaseInput() : SetStatus("Input released: no current video") : EndIf
  If pendingCapture And session\captured
    pendingCapture=0
    inputReady=0
    If GetForegroundWindow_()=WindowID(0) And GetFocus_()=GadgetID(#Area)
      If StartRaw() And ClipInputCursor()
        keyboardHook=SetWindowsHookEx_(13,@KeyboardHook(),GetModuleHandle_(0),0)
        inputReady=Bool(keyboardHook)
      EndIf
    EndIf
    If inputReady
      captured=1 : SetGadgetAttribute(#Area,#PB_Canvas_Cursor,#PB_Cursor_Invisible)
      SetStatus("Captured: release with right Ctrl+Alt")
    Else
      ReleaseInput() : SetStatus("Capture failed or focus lost")
    EndIf
  EndIf
  If captured And (session\stage<>5 Or session\hid<>1 Or Not session\captured)
    ReleaseInput() : SetStatus("Input released or connection lost")
  EndIf
  If session\actionReady
    If session\actionResult=0 : SetStatus("Sequence sent. Verify target separately.")
    Else : SetStatus("Sequence rejected or failed; target state may be uncertain.") : EndIf
    session\actionReady=0
  EndIf
EndProcedure

Define event.i, gadget.i, typ.i, i.i, channel.i, delta.i, mouseX.i, mouseY.i, bounds.RECT
Dim wheel.a(0)
If Not OpenWindow(0,0,0,950,650,"Nova KVM video client - experimental",#PB_Window_SystemMenu | #PB_Window_MinimizeGadget | #PB_Window_MaximizeGadget | #PB_Window_SizeGadget | #PB_Window_ScreenCentered) : End 1 : EndIf
WindowBounds(0,950,410,#PB_Ignore,#PB_Ignore)
TextGadget(#PB_Any,10,12,32,20,"Host") : StringGadget(#Host,45,8,150,25,"127.0.0.1")
TextGadget(#PB_Any,200,12,30,20,"Port") : StringGadget(#Port,235,8,60,25,"15900")
TextGadget(#PB_Any,300,12,35,20,"User") : StringGadget(#User,340,8,100,25,"")
TextGadget(#PB_Any,445,12,60,20,"Password") : StringGadget(#Password,510,8,100,25,"",#PB_String_Password)
ButtonGadget(#Connect,620,8,85,25,"Connect") : ButtonGadget(#Disconnect,710,8,100,25,"Disconnect")
TextGadget(#PB_Any,820,12,65,20,"Video port") : StringGadget(#VideoPort,885,8,55,25,"15901")
ButtonGadget(#OSD,10,42,80,26,"OSD") : ButtonGadget(#CAD,95,42,110,26,"Ctrl+Alt+Del")
CheckBoxGadget(#SaveSettings,220,45,190,22,"Save settings")
For i=1 To 16 : ButtonGadget(#ChannelBase+i,10+(i-1)*50,76,45,26,Str(i)) : Next
; PB_Canvas_ClipMouse releases clipping on every mouse-button up, which would
; undo our longer-lived ClipCursor restriction during input capture.
CanvasGadget(#Area,10,110,930,490,#PB_Canvas_Border | #PB_Canvas_Keyboard | #PB_Canvas_DrawFocus)
TextGadget(#Status,10,610,705,30,"Disconnected. Video signal availability is unknown.")
HyperLinkGadget(#AuthorLink,725,610,215,22,"https://t.me/cheshircanest",RGB(0,90,180),#PB_HyperLink_Underline)
Define saved.ClientSettings::Values
If FileSize(ClientSettings::Path())>=0
  If ClientSettings::Load(@saved)
    SetGadgetText(#Host,saved\host) : SetGadgetText(#Port,saved\port)
    SetGadgetText(#User,saved\user) : SetGadgetText(#Password,saved\password)
    SetGadgetText(#VideoPort,saved\videoPort) : SetGadgetState(#SaveSettings,#PB_Checkbox_Checked)
    saved\password=""
  Else
    MessageRequester("Nova KVM","Could not load saved settings or decrypt the password.",#PB_MessageRequester_Warning)
  EndIf
EndIf
DrawVideo()
oldProc=SetWindowLongPtr_(GadgetID(#Area),#GWLP_WNDPROC,@CanvasCallback())
If oldProc : hooked=SetWindowsHookEx_(#WH_GETMESSAGE,@TabHook(),0,GetCurrentThreadId_()) : EndIf
If Not oldProc Or Not hooked : SetStatus("Input capture unavailable") : EndIf
UseJPEGImageDecoder()
*frameBuffer=AllocateMemory(LatestFrame::#MaxBytes)
If Not *frameBuffer : End 1 : EndIf
SetWindowCallback(@WindowCallback(),0) : AddWindowTimer(0,1,20) : RefreshUI()
Repeat
  event=WaitWindowEvent()
  Select event
    Case #PB_Event_SizeWindow : ResizeClient()
    Case #PB_Event_Timer
      If session\connection
        If Not ClientSession::Tick(@session) : ReleaseInput() : SetStatus("Connection lost or authentication failed") : EndIf
      EndIf
      If session\stage<>5 And videoWorker\thread : VideoReceiverWorker::RequestStop(@videoWorker) : EndIf
      PollVideo() : RefreshUI()
    Case #PB_Event_Gadget
      gadget=EventGadget() : typ=EventType()
      Select gadget
        Case #Connect : Connect()
        Case #Disconnect : Disconnect()
        ; RunProgram documents executable/file associations, not URL handling.
        Case #AuthorLink
          If ShellExecute_(WindowID(0),"open","https://t.me/cheshircanest",0,0,1)<=32 : SetStatus("Could not open the link") : EndIf
        Case #SaveSettings
          If Not GetGadgetState(#SaveSettings) And Not ClientSettings::Remove()
            SetGadgetState(#SaveSettings,#PB_Checkbox_Checked)
            MessageRequester("Nova KVM","Could not remove saved connection settings.",#PB_MessageRequester_Error)
          EndIf
        Case #OSD : RequestAction(1,0)
        Case #CAD : RequestAction(3,0)
        Case #Area
          If typ=#PB_EventType_LostFocus : ReleaseInput() : EndIf
          If typ=#PB_EventType_LeftButtonDown And Not captured
            If session\stage=5 And session\hid=1 And VideoReady() And oldProc And hooked
              mouseX=GetGadgetAttribute(#Area,#PB_Canvas_MouseX) : mouseY=GetGadgetAttribute(#Area,#PB_Canvas_MouseY)
              If VideoBounds(@bounds) And mouseX>=bounds\left And mouseX<bounds\right And mouseY>=bounds\top And mouseY<bounds\bottom
                SetActiveGadget(#Area)
                If ClientSession::Send(@session,$21,0,0) : pendingCapture=1 : skipLeftUp=1 : EndIf
              EndIf
            EndIf
          ElseIf typ=#PB_EventType_LeftButtonUp And skipLeftUp
            skipLeftUp=0
          ElseIf captured
            Select typ
              Case #PB_EventType_LeftButtonDown : SendPair($24,1,1)
              Case #PB_EventType_LeftButtonUp : SendPair($24,1,0)
              Case #PB_EventType_RightButtonDown : SendPair($24,2,1)
              Case #PB_EventType_RightButtonUp : SendPair($24,2,0)
              Case #PB_EventType_MiddleButtonDown : SendPair($24,3,1)
              Case #PB_EventType_MiddleButtonUp : SendPair($24,3,0)
              Case #PB_EventType_MouseWheel
                delta=GetGadgetAttribute(#Area,#PB_Canvas_WheelDelta)
                If delta>127 : delta=127 : ElseIf delta< -127 : delta= -127 : EndIf
                If Not VideoReady() : ReleaseInput()
                ElseIf delta : wheel(0)=delta & 255 : ClientSession::Send(@session,$26,@wheel(0),1) : EndIf
            EndSelect
          EndIf
        Default
          If gadget>#ChannelBase And gadget<=#ChannelBase+16
            channel=gadget-#ChannelBase : RequestAction(2,channel | $80)
          EndIf
      EndSelect
  EndSelect
Until event=#PB_Event_CloseWindow
If GetGadgetState(#SaveSettings) And Not SaveSettings()
  MessageRequester("Nova KVM","Could not save connection settings.",#PB_MessageRequester_Error)
EndIf
Disconnect()
While videoWorker\thread
  If VideoReceiverWorker::Finished(@videoWorker) : VideoReceiverWorker::Join(@videoWorker) : Break : EndIf
  Delay(10)
Wend
FreeMemory(*frameBuffer)
If hooked : UnhookWindowsHookEx_(hooked) : EndIf
If oldProc : SetWindowLongPtr_(GadgetID(#Area),#GWLP_WNDPROC,oldProc) : EndIf
End 0


