; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Explicit wire encoding for video messages; caller serializes socket writes.
DeclareModule VideoWire
  Declare.i Format(*out,capacity.i,width.i,height.i,fpsNumerator.q,fpsDenominator.q)
  Declare.i FrameHeader(*out,capacity.i,jpegSize.i,sequence.q,timestamp.q)
EndDeclareModule
Module VideoWire
  Procedure Put16(*p,value.i)
    PokeA(*p,(value>>8)&255) : PokeA(*p+1,value&255)
  EndProcedure
  Procedure Put32(*p,value.q)
    PokeA(*p,(value>>24)&255) : PokeA(*p+1,(value>>16)&255)
    PokeA(*p+2,(value>>8)&255) : PokeA(*p+3,value&255)
  EndProcedure
  Procedure Put64(*p,value.q)
    Protected i.i
    For i=0 To 7 : PokeA(*p+i,(value>>((7-i)*8))&255) : Next
  EndProcedure
  Procedure Header(*out,kind.i,length.i)
    PokeA(*out,78) : PokeA(*out+1,75) : PokeA(*out+2,86) : PokeA(*out+3,50)
    PokeA(*out+4,1) : PokeA(*out+5,0) : Put16(*out+6,kind) : Put32(*out+8,length)
  EndProcedure
  Procedure.i Format(*out,capacity.i,width.i,height.i,fpsNumerator.q,fpsDenominator.q)
    If Not *out Or capacity<26 Or width<1 Or width>8192 Or height<1 Or height>8192 Or width*height>33554432 Or fpsNumerator<1 Or fpsNumerator>$FFFFFFFF Or fpsDenominator<1 Or fpsDenominator>$FFFFFFFF : ProcedureReturn #False : EndIf
    Header(*out,$101,14) : PokeA(*out+12,1) : PokeA(*out+13,0)
    Put16(*out+14,width) : Put16(*out+16,height)
    Put32(*out+18,fpsNumerator) : Put32(*out+22,fpsDenominator)
    ProcedureReturn #True
  EndProcedure
  Procedure.i FrameHeader(*out,capacity.i,jpegSize.i,sequence.q,timestamp.q)
    If Not *out Or capacity<32 Or jpegSize<1 Or jpegSize>4194284 Or sequence<0 Or timestamp<0 : ProcedureReturn #False : EndIf
    Header(*out,$102,jpegSize+20) : Put64(*out+12,sequence) : Put64(*out+20,timestamp)
    Put32(*out+28,jpegSize)
    ProcedureReturn #True
  EndProcedure
EndModule
