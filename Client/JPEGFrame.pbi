; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Inspect complete JPEG marker structure and dimensions before decoding.
; Not a replacement for an isolated, hardened decoder.
DeclareModule JPEGFrame
  Declare.i Dimensions(*bytes,length.i,*width.Integer,*height.Integer)
  Declare.i Decode(*bytes,length.i,expectedWidth.i,expectedHeight.i)
EndDeclareModule
Module JPEGFrame
  Procedure.i Dimensions(*bytes,length.i,*width.Integer,*height.Integer)
    Protected pos.i=2, marker.i, segment.i, w.i, h.i, found.i, inScan.i, components.i
    *width\i=0 : *height\i=0
    If Not *bytes Or length<12 Or length>4194284 : ProcedureReturn #False : EndIf
    If PeekA(*bytes)<>$FF Or PeekA(*bytes+1)<>$D8 : ProcedureReturn #False : EndIf
    While pos<length
      If inScan
        ; Entropy data may contain stuffed FF 00 and restart markers.
        While pos<length And PeekA(*bytes+pos)<>$FF : pos+1 : Wend
      ElseIf PeekA(*bytes+pos)<>$FF
        ProcedureReturn #False
      EndIf
      If pos>=length : ProcedureReturn #False : EndIf
      While pos<length And PeekA(*bytes+pos)=$FF : pos+1 : Wend
      If pos>=length : ProcedureReturn #False : EndIf
      marker=PeekA(*bytes+pos) : pos+1
      If inScan And marker=0 : Continue : EndIf
      If inScan And marker>=$D0 And marker<=$D7 : Continue : EndIf
      If marker=$D9
        If pos<>length Or Not found Or Not inScan : ProcedureReturn #False : EndIf
        *width\i=w : *height\i=h
        ProcedureReturn #True
      EndIf
      inScan=#False
      If marker=0 Or marker=$D8 Or (marker>=$D0 And marker<=$D7) : ProcedureReturn #False : EndIf
      If marker=$01 : Continue : EndIf
      If pos+2>length : ProcedureReturn #False : EndIf
      segment=PeekA(*bytes+pos)*256+PeekA(*bytes+pos+1)
      If segment<2 Or segment>length-pos : ProcedureReturn #False : EndIf
      If (marker>=$C0 And marker<=$C3) Or (marker>=$C5 And marker<=$C7) Or (marker>=$C9 And marker<=$CB) Or (marker>=$CD And marker<=$CF)
        If found Or segment<11 : ProcedureReturn #False : EndIf
        components=PeekA(*bytes+pos+7)
        If components<1 Or segment<>8+3*components : ProcedureReturn #False : EndIf
        h=PeekA(*bytes+pos+3)*256+PeekA(*bytes+pos+4)
        w=PeekA(*bytes+pos+5)*256+PeekA(*bytes+pos+6)
        If w<1 Or h<1 Or w>8192 Or h>8192 Or w*h>33554432 : ProcedureReturn #False : EndIf
        found=#True
      EndIf
      If marker=$DA
        If Not found Or segment<6 : ProcedureReturn #False : EndIf
        inScan=#True
      EndIf
      pos+segment
    Wend
    ProcedureReturn #False
  EndProcedure
  Procedure.i Decode(*bytes,length.i,expectedWidth.i,expectedHeight.i)
    Protected width.Integer, height.Integer, image.i
    If Not Dimensions(*bytes,length,@width,@height) Or width\i<>expectedWidth Or height\i<>expectedHeight : ProcedureReturn 0 : EndIf
    image=CatchImage(#PB_Any,*bytes,length)
    If image And (ImageWidth(image)<>width\i Or ImageHeight(image)<>height\i)
      FreeImage(image) : image=0
    EndIf
    ProcedureReturn image
  EndProcedure
EndModule
