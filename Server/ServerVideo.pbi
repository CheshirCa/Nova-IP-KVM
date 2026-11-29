; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Headless DirectShow capture; PB Camera is not a USB video-capture API.
; Start/Stop must execute on the same dedicated thread. Stop the network
; consumer before Stop. Do not open a device without operator authorization.
DeclareModule ServerVideo
  Declare.i Start(device.s,width.i,height.i,fps.i)
  Declare.i Take(*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad)
  Declare.i Replaced()
  Declare.i Stop()
  Declare.s ErrorText()
EndDeclareModule
Module ServerVideo
Global mailbox.LatestFrame::Mailbox, callback.SampleCallback::Object
Global lastError.s, wantedWidth.i, wantedHeight.i, wantedInterval.q, ownerThread.i, comInitialized.i
Global graph.IGraphBuilder, builder.ICaptureGraphBuilder2, source.IBaseFilter
Global grabberFilter.IBaseFilter, nullFilter.IBaseFilter, grabber.ISampleGrabber
Global control.IMediaControl, config.IAMStreamConfig, deviceEnum.ICreateDevEnum
Global enumMon.IEnumMoniker, selected.IMoniker
Global g.GUID, iid.GUID, category.GUID, media.GUID, fmt1.GUID, fmt2.GUID

Procedure Guid(*out.GUID, value.s)
  CLSIDFromString_(@value,*out)
EndProcedure
Procedure.i Check(label.s, hr.l)
  If hr<0 : lastError=label+" HRESULT=0x"+RSet(Hex(hr & $FFFFFFFF),8,"0") : EndIf
  ProcedureReturn Bool(hr>=0)
EndProcedure
Procedure FreeMediaContents(*mt)
  Protected unknown.IUnknown, *format
  If *mt
    unknown=PeekI(*mt+64) : *format=PeekI(*mt+80)
    If unknown : unknown\Release() : EndIf
    If *format : CoTaskMemFree_(*format) : EndIf
  EndIf
EndProcedure
Procedure FreeMedia(*mt)
  If *mt : FreeMediaContents(*mt) : CoTaskMemFree_(*mt) : EndIf
EndProcedure
Procedure.i Cleanup()
  Protected hr.l
  If control
    hr=control\Stop()
    If Not Check("Stop graph",hr) : ProcedureReturn #False : EndIf
  EndIf
  If grabber And callback\mutex
    hr=grabber\SetCallback(0,0)
    If Not Check("Unregister callback",hr) : ProcedureReturn #False : EndIf
  EndIf
  If control : control\Release() : control=0 : EndIf
  If config : config\Release() : config=0 : EndIf
  If grabber : grabber\Release() : grabber=0 : EndIf
  If nullFilter : nullFilter\Release() : nullFilter=0 : EndIf
  If grabberFilter : grabberFilter\Release() : grabberFilter=0 : EndIf
  If source : source\Release() : source=0 : EndIf
  If builder : builder\Release() : builder=0 : EndIf
  If graph : graph\Release() : graph=0 : EndIf
  If selected : selected\Release() : selected=0 : EndIf
  If enumMon : enumMon\Release() : enumMon=0 : EndIf
  If deviceEnum : deviceEnum\Release() : deviceEnum=0 : EndIf
  ProcedureReturn #True
EndProcedure
Procedure.i FindDevice(wanted.s)
  Protected hr.l, mon.IMoniker, bag.IPropertyBag, value.VARIANT, fetched.l, name.s, matches.i
  Guid(@g,"{62BE5D10-60EB-11D0-BD3B-00A0C911CE86}")
  Guid(@iid,"{29840822-5B84-11D0-BD3B-00A0C911CE86}")
  hr=CoCreateInstance_(@g,0,1,@iid,@deviceEnum)
  If Not Check("Device enumerator",hr) : ProcedureReturn #False : EndIf
  Guid(@category,"{860BB310-5D01-11D0-BD3B-00A0C911CE86}")
  hr=deviceEnum\CreateClassEnumerator(@category,@enumMon,0)
  If hr<>0 : lastError="No video device" : ProcedureReturn #False : EndIf
  Guid(@iid,"{55272A00-42CB-11CE-8135-00AA004BB851}")
  While enumMon\Next(1,@mon,@fetched)=0
    bag=0 : name=""
    If mon\BindToStorage(0,0,@iid,@bag)>=0
      VariantInit_(@value)
      If bag\Read(@"FriendlyName",@value,0)>=0 And value\vt=8 : name=PeekS(value\bstrVal,-1,#PB_Unicode) : EndIf
      VariantClear_(@value) : bag\Release()
    EndIf
      If name=wanted
      matches+1
      If Not selected : selected=mon : selected\AddRef() : EndIf
    EndIf
    mon\Release()
  Wend
  If matches<>1 : lastError="Device name missing or ambiguous" : ProcedureReturn #False : EndIf
  ProcedureReturn #True
EndProcedure
Procedure.i ChooseFormat()
  Protected hr.l, count.l, capSize.l, i.i, *caps, *mt, *fmt, w.l, h.l, chosen.i, lo.q, hi.q
  Guid(@category,"{FB6C4281-0353-11D1-905F-0000C0CC16BA}") ; capture pin
  Guid(@media,"{73646976-0000-0010-8000-00AA00389B71}")
  Guid(@iid,"{C6E13340-30AC-11D0-A18C-00A0C9118956}")
  If Not Check("Capture IAMStreamConfig",builder\FindInterface(@category,@media,source,@iid,@config)) : ProcedureReturn #False : EndIf
  hr=config\GetNumberOfCapabilities(@count,@capSize)
  If hr<0 Or capSize<120 Or capSize>65536 Or count<0 Or count>4096 : ProcedureReturn #False : EndIf
  *caps=AllocateMemory(capSize)
  If Not *caps : ProcedureReturn #False : EndIf
  Guid(@fmt1,"{05589F80-C356-11CE-BF01-00AA0055595A}")
  Guid(@fmt2,"{F72A76A0-EB0A-11D0-ACE4-0000C0CC16BA}")
  For i=0 To count-1
    *mt=0 : hr=config\GetStreamCaps(i,@*mt,*caps)
    If hr>=0 And *mt
      *fmt=PeekI(*mt+80) : w=0 : h=0
      If *fmt And PeekL(*mt+72)>=88 And CompareMemory(*mt+44,@fmt1,16)
        w=PeekL(*fmt+52) : h=Abs(PeekL(*fmt+56))
      ElseIf *fmt And PeekL(*mt+72)>=112 And CompareMemory(*mt+44,@fmt2,16)
        w=PeekL(*fmt+76) : h=Abs(PeekL(*fmt+80))
      EndIf
      If Not chosen And PeekL(*mt+16)=$47504A4D And w=wantedWidth And h=wantedHeight
        lo=PeekQ(*caps+104) : hi=PeekQ(*caps+112)
        If lo>0 And lo<=wantedInterval And hi>=wantedInterval
          PokeQ(*fmt+40,wantedInterval)
          If Check("Set MJPG mode",config\SetFormat(*mt)) : chosen=#True : EndIf
        EndIf
      EndIf
      FreeMedia(*mt)
    EndIf
  Next
  FreeMemory(*caps)
  If Not chosen : lastError="Required MJPG mode unavailable" : EndIf
  ProcedureReturn chosen
EndProcedure
Procedure.i BuildGraph()
  Protected hr.l, actualWidth.l, actualHeight.l, actualInterval.q, *actualFormat
  Protected Dim mt.a(87)
  Guid(@g,"{E436EBB3-524F-11CE-9F53-0020AF0BA770}")
  Guid(@iid,"{56A868A9-0AD4-11CE-B03A-0020AF0BA770}")
  If Not Check("Graph",CoCreateInstance_(@g,0,1,@iid,@graph)) : ProcedureReturn #False : EndIf
  Guid(@g,"{BF87B6E1-8C27-11D0-B3F0-00AA003761C5}")
  Guid(@iid,"{93E5A4E0-2D50-11D2-ABFA-00A0C9C6E38D}")
  If Not Check("Graph builder",CoCreateInstance_(@g,0,1,@iid,@builder)) : ProcedureReturn #False : EndIf
  If Not Check("Set graph",builder\SetFiltergraph(graph)) : ProcedureReturn #False : EndIf
  Guid(@iid,"{56A86895-0AD4-11CE-B03A-0020AF0BA770}")
  If Not Check("Bind device",selected\BindToObject(0,0,@iid,@source)) : ProcedureReturn #False : EndIf
  If Not Check("Add device",graph\AddFilter(source,@"Capture")) Or Not ChooseFormat() : ProcedureReturn #False : EndIf
  Guid(@g,"{C1F400A0-3F08-11D3-9F0B-006008039E37}") ; Sample Grabber
  Guid(@iid,"{56A86895-0AD4-11CE-B03A-0020AF0BA770}") ; IBaseFilter
  If Not Check("Create Sample Grabber",CoCreateInstance_(@g,0,1,@iid,@grabberFilter)) : ProcedureReturn #False : EndIf
  If Not Check("Add Sample Grabber",graph\AddFilter(grabberFilter,@"Samples")) : ProcedureReturn #False : EndIf
  Guid(@iid,"{6B652FFF-11FE-4FCE-92AD-0266B5D7C78F}")
  If Not Check("ISampleGrabber",grabberFilter\QueryInterface(@iid,@grabber)) : ProcedureReturn #False : EndIf
  FillMemory(@mt(0),88)
  Guid(@g,"{73646976-0000-0010-8000-00AA00389B71}") : CopyMemory(@g,@mt(0),16)
  Guid(@g,"{47504A4D-0000-0010-8000-00AA00389B71}") : CopyMemory(@g,@mt(16),16)
  If Not Check("Set MJPG media type",grabber\SetMediaType(@mt(0))) : ProcedureReturn #False : EndIf
  If Not Check("Enable buffering",grabber\SetBufferSamples(1)) : ProcedureReturn #False : EndIf
  If Not SampleCallback::Init(@callback,@mailbox) : lastError="Callback initialization failed" : ProcedureReturn #False : EndIf
  If Not Check("Set frame callback",grabber\SetCallback(@callback,1)) : ProcedureReturn #False : EndIf
  Guid(@g,"{C1F400A4-3F08-11D3-9F0B-006008039E37}") ; Null Renderer
  Guid(@iid,"{56A86895-0AD4-11CE-B03A-0020AF0BA770}")
  If Not Check("Create Null Renderer",CoCreateInstance_(@g,0,1,@iid,@nullFilter)) : ProcedureReturn #False : EndIf
  If Not Check("Add Null Renderer",graph\AddFilter(nullFilter,@"Null")) : ProcedureReturn #False : EndIf
  Guid(@category,"{FB6C4281-0353-11D1-905F-0000C0CC16BA}")
  Guid(@media,"{73646976-0000-0010-8000-00AA00389B71}")
  If Not Check("Connect capture graph",builder\RenderStream(@category,@media,source,grabberFilter,nullFilter)) : ProcedureReturn #False : EndIf
  FillMemory(@mt(0),88)
  hr=grabber\GetConnectedMediaType(@mt(0))
  If Not Check("Connected type",hr) : ProcedureReturn #False : EndIf
  Guid(@g,"{47504A4D-0000-0010-8000-00AA00389B71}")
  hr=Bool(CompareMemory(@mt(16),@g,16))
  If hr
    *actualFormat=PeekI(@mt(0)+80)
    If *actualFormat And PeekL(@mt(0)+72)>=88 And CompareMemory(@mt(44),@fmt1,16)
      actualWidth=PeekL(*actualFormat+52) : actualHeight=Abs(PeekL(*actualFormat+56)) : actualInterval=PeekQ(*actualFormat+40)
    ElseIf *actualFormat And PeekL(@mt(0)+72)>=112 And CompareMemory(@mt(44),@fmt2,16)
      actualWidth=PeekL(*actualFormat+76) : actualHeight=Abs(PeekL(*actualFormat+80)) : actualInterval=PeekQ(*actualFormat+40)
    EndIf
  EndIf
  FreeMediaContents(@mt(0))
  If Not hr Or actualWidth<>wantedWidth Or actualHeight<>wantedHeight Or actualInterval<>wantedInterval
    lastError="Connected MJPG mode differs from requested settings" : ProcedureReturn #False
  EndIf
  Guid(@iid,"{56A868B1-0AD4-11CE-B03A-0020AF0BA770}")
  If Not Check("IMediaControl",graph\QueryInterface(@iid,@control)) : ProcedureReturn #False : EndIf
  ProcedureReturn Check("Run",control\Run())
EndProcedure


  Procedure.i Stop()
    If ownerThread And ownerThread<>GetCurrentThreadId_() : lastError="Stop called on wrong thread" : ProcedureReturn #False : EndIf
    If Not Cleanup() : ProcedureReturn #False : EndIf
    If callback\mutex And Not SampleCallback::Destroy(@callback)
      lastError="Callback references remain; mailbox retained" : ProcedureReturn #False
    EndIf
    LatestFrame::Close(@mailbox)
    If comInitialized : CoUninitialize_() : comInitialized=0 : EndIf
    ownerThread=0
    ProcedureReturn #True
  EndProcedure
  Procedure.i Start(device.s,width.i,height.i,fps.i)
    Protected hr.l
    lastError=""
    If ownerThread Or mailbox\mutex : lastError="Capture already active" : ProcedureReturn #False : EndIf
    If device="" Or width<1 Or width>8192 Or height<1 Or height>8192 Or width*height>33554432 Or fps<1 Or fps>120
      lastError="Invalid capture settings" : ProcedureReturn #False
    EndIf
    ownerThread=GetCurrentThreadId_()
    hr=CoInitializeEx_(0,0)
    If hr<0 : lastError="COM initialization failed" : ownerThread=0 : ProcedureReturn #False : EndIf
    comInitialized=1 : wantedWidth=width : wantedHeight=height : wantedInterval=10000000/fps
    If Not LatestFrame::Init(@mailbox)
      lastError="Frame mailbox allocation failed" : Stop() : ProcedureReturn #False
    EndIf
    If Not FindDevice(device) Or Not BuildGraph()
      Stop() : ProcedureReturn #False
    EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure.i Take(*destination,capacity.i,*length.Integer,*sequence.Quad,*timestamp.Quad)
    ProcedureReturn LatestFrame::Take(@mailbox,*destination,capacity,*length,*sequence,*timestamp)
  EndProcedure
  Procedure.i Replaced()
    ProcedureReturn LatestFrame::Replaced(@mailbox)
  EndProcedure
  Procedure.s ErrorText()
    ProcedureReturn lastError
  EndProcedure
EndModule
