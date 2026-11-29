; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; One bounded video frame at a time. Caller owns buffer and decodes before Consume.
DeclareModule VideoProtocol
  #MaxPayload=4194304
  #Capacity=#MaxPayload+12
  Structure Receiver
    memory.i
    used.i
    width.i
    height.i
    haveFormat.i
    haveSequence.i
    sequence.a[8]
  EndStructure
  Declare.i Init(*r.Receiver)
  Declare Close(*r.Receiver)
  Declare.i Feed(*r.Receiver,*data,length.i)
  Declare.i MessageLength(*r.Receiver)
  Declare.i Accept(*r.Receiver)
  Declare Consume(*r.Receiver)
EndDeclareModule
Module VideoProtocol
  Procedure.i U32(*p)
    ProcedureReturn PeekA(*p)*16777216+PeekA(*p+1)*65536+PeekA(*p+2)*256+PeekA(*p+3)
  EndProcedure
  Procedure.i Init(*r.Receiver)
    If *r\memory : ProcedureReturn #False : EndIf
    *r\memory=AllocateMemory(#Capacity)
    ProcedureReturn Bool(*r\memory<>0)
  EndProcedure
  Procedure Close(*r.Receiver)
    If *r\memory : FreeMemory(*r\memory) : *r\memory=0 : EndIf
    *r\used=0 : *r\haveFormat=0 : *r\haveSequence=0
  EndProcedure
  Procedure.i Feed(*r.Receiver,*data,length.i)
    If Not *r\memory Or length<0 Or length>#Capacity-*r\used Or (length And Not *data) : ProcedureReturn #False : EndIf
    If length : CopyMemory(*data,*r\memory+*r\used,length) : *r\used+length : EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure.i MessageLength(*r.Receiver)
    Protected *p=*r\memory, size.i
    If Not *p : ProcedureReturn -1 : EndIf
    If *r\used<12 : ProcedureReturn 0 : EndIf
    If PeekA(*p)<>78 Or PeekA(*p+1)<>75 Or PeekA(*p+2)<>86 Or PeekA(*p+3)<>50 Or PeekA(*p+4)<>1 Or PeekA(*p+5)<>0 : ProcedureReturn -1 : EndIf
    size=U32(*p+8)
    If size>#MaxPayload : ProcedureReturn -1 : EndIf
    If *r\used<size+12 : ProcedureReturn 0 : EndIf
    ProcedureReturn size+12
  EndProcedure
  ; 1 = format accepted, 2 = frame accepted; -1 = malformed.
  Procedure.i Accept(*r.Receiver)
    Protected length.i=MessageLength(*r), *p, kind.i, w.i, h.i, i.i, cmp.i, jpegSize.i
    Protected width.Integer, height.Integer
    If length<=0 : ProcedureReturn -1 : EndIf
    *p=*r\memory+12 : kind=PeekA(*r\memory+6)*256+PeekA(*r\memory+7)
    Select kind
      Case $101
        If length<>26 Or PeekA(*p)<>1 Or PeekA(*p+1)<>0 : ProcedureReturn -1 : EndIf
        w=PeekA(*p+2)*256+PeekA(*p+3) : h=PeekA(*p+4)*256+PeekA(*p+5)
        If w<1 Or h<1 Or w>8192 Or h>8192 Or w*h>33554432 Or U32(*p+6)=0 Or U32(*p+10)=0 : ProcedureReturn -1 : EndIf
        *r\width=w : *r\height=h : *r\haveFormat=1
        ProcedureReturn 1
      Case $102
        If Not *r\haveFormat Or length<33 : ProcedureReturn -1 : EndIf
        jpegSize=U32(*p+16)
        If jpegSize<1 Or jpegSize>#MaxPayload-20 Or jpegSize<>length-32 : ProcedureReturn -1 : EndIf
        If *r\haveSequence
          For i=0 To 7
            If PeekA(*p+i)>*r\sequence[i] : cmp=1 : Break : EndIf
            If PeekA(*p+i)<*r\sequence[i] : cmp=-1 : Break : EndIf
          Next
          If cmp<>1 : ProcedureReturn -1 : EndIf
        EndIf
        If Not JPEGFrame::Dimensions(*p+20,jpegSize,@width,@height) Or width\i<>*r\width Or height\i<>*r\height : ProcedureReturn -1 : EndIf
        CopyMemory(*p,@*r\sequence[0],8) : *r\haveSequence=1
        ProcedureReturn 2
    EndSelect
    ProcedureReturn -1
  EndProcedure
  Procedure Consume(*r.Receiver)
    Protected n.i=MessageLength(*r)
    If n>0
      *r\used-n
      If *r\used : MoveMemory(*r\memory+n,*r\memory,*r\used) : EndIf
    EndIf
  EndProcedure
EndModule
