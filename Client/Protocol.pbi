; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Network frame parser. It never allocates from an untrusted length.
DeclareModule Protocol
  #HeaderSize = 12
  #MaxPayload = 4096
  #Capacity = #HeaderSize + #MaxPayload
  Structure Parser
    bytes.a[#Capacity]
    used.i
  EndStructure
  Declare.i Feed(*parser.Parser, *input, length.i)
  Declare.i MessageLength(*parser.Parser)
  Declare.i MessageType(*parser.Parser)
  Declare Consume(*parser.Parser)
EndDeclareModule

Module Protocol
  Procedure.i Feed(*parser.Parser, *input, length.i)
    If length < 0 Or length > #Capacity - *parser\used
      ProcedureReturn #False
    EndIf
    If length
      CopyMemory(*input, @*parser\bytes[*parser\used], length)
      *parser\used + length
    EndIf
    ProcedureReturn #True
  EndProcedure

  ; Returns 0 when incomplete, -1 when invalid, otherwise full frame length.
  Procedure.i MessageLength(*parser.Parser)
    Protected n.i
    If *parser\used < #HeaderSize : ProcedureReturn 0 : EndIf
    If *parser\bytes[0] <> 78 Or *parser\bytes[1] <> 75 Or *parser\bytes[2] <> 86 Or *parser\bytes[3] <> 50 Or *parser\bytes[4] <> 1 Or *parser\bytes[5] <> 0
      ProcedureReturn -1
    EndIf
    n = *parser\bytes[8] * 16777216 + *parser\bytes[9] * 65536 + *parser\bytes[10] * 256 + *parser\bytes[11]
    If n > #MaxPayload : ProcedureReturn -1 : EndIf
    If *parser\used < #HeaderSize + n : ProcedureReturn 0 : EndIf
    ProcedureReturn #HeaderSize + n
  EndProcedure

  Procedure.i MessageType(*parser.Parser)
    If MessageLength(*parser) <= 0 : ProcedureReturn -1 : EndIf
    ProcedureReturn *parser\bytes[6] * 256 + *parser\bytes[7]
  EndProcedure

  Procedure Consume(*parser.Parser)
    Protected n.i = MessageLength(*parser)
    If n > 0
      *parser\used - n
      If *parser\used : MoveMemory(@*parser\bytes[n], @*parser\bytes[0], *parser\used) : EndIf
    EndIf
  EndProcedure
EndModule
