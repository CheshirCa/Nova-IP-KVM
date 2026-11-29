; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Mapping confirmed by the project test script; this does not send any input.
DeclareModule ChannelMapping
  Declare.i KeyCode(channel.i)
EndDeclareModule
Module ChannelMapping
  Procedure.i KeyCode(channel.i)
    If channel >= 1 And channel <= 8 : ProcedureReturn channel + 26 : EndIf
    If channel >= 9 And channel <= 16 : ProcedureReturn channel - 8 : EndIf
    ProcedureReturn 0
  EndProcedure
EndModule
