; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Pure relative mouse position and packet splitting, independent of UI/COM.
DeclareModule MouseMotion
  Structure State
    x.i
    y.i
    inside.i
  EndStructure
  Declare Reset(*state.State)
  Declare.i Contains(x.i, y.i, left.i, top.i, width.i, height.i)
  Declare Update(*state.State, inside.i, x.i, y.i, *dx.Integer, *dy.Integer)
  Declare FilterWarp(*dx.Integer, *dy.Integer, width.i, height.i, screenHeight.i)
  Declare.i Chunk(value.i)
  Declare.i Scale(delta.i, source.i, viewport.i, *remainder.Integer)
EndDeclareModule
Module MouseMotion
  EnableExplicit
  Procedure Reset(*state.State)
    *state\inside = #False
  EndProcedure
  Procedure.i Contains(x.i, y.i, left.i, top.i, width.i, height.i)
    ProcedureReturn Bool(width > 0 And height > 0 And x >= left And x < left + width And y >= top And y < top + height)
  EndProcedure
  Procedure Update(*state.State, inside.i, x.i, y.i, *dx.Integer, *dy.Integer)
    *dx\i = 0 : *dy\i = 0
    If Not inside : Reset(*state) : ProcedureReturn : EndIf
    If *state\inside
      *dx\i = x - *state\x : *dy\i = y - *state\y
    EndIf
    *state\x = x : *state\y = y : *state\inside = #True
  EndProcedure
  ; Convert local pixels to source-video pixels while retaining fractional
  ; movement. This improves speed matching; PS/2 acceleration can still drift.
  Procedure.i Scale(delta.i, source.i, viewport.i, *remainder.Integer)
    Protected total.i, scaled.i
    If source <= 0 Or viewport <= 0 : *remainder\i = 0 : ProcedureReturn delta : EndIf
    total = delta * source + *remainder\i
    scaled = total / viewport
    *remainder\i = total - scaled * viewport
    ProcedureReturn scaled
  EndProcedure
  ; Ignore jumps too large for the active area; these usually come from RDP warps.
  Procedure FilterWarp(*dx.Integer, *dy.Integer, width.i, height.i, screenHeight.i)
    Protected limitX.i = width / 4, limitY.i = height / 4, screenLimit.i = screenHeight / 6
    If limitX > screenLimit : limitX = screenLimit : EndIf
    If limitY > screenLimit : limitY = screenLimit : EndIf
    If limitX <= 0 Or limitY <= 0 Or Abs(*dx\i) >= limitX Or Abs(*dy\i) >= limitY
      *dx\i = 0 : *dy\i = 0
    EndIf
  EndProcedure
  Procedure.i Chunk(value.i)
    If value > 127 : ProcedureReturn 127 : EndIf
    If value < -127 : ProcedureReturn -127 : EndIf
    ProcedureReturn value
  EndProcedure
EndModule
