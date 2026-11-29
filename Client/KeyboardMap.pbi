; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; PiKVM keymap.csv at commit 6881ef017bd143eeb36338734d95d5509ef5ac80.
; Input is an AT set-1 scan code; E0-prefixed keys use $E000 | scan.
; Power is intentionally not mapped. Some special keys need separate handling.
DeclareModule KeyboardMap
  Declare.i FromScan(scan.i)
EndDeclareModule
Module KeyboardMap
  Procedure.i FromScan(scan.i)
    Select scan
      Case $1E : ProcedureReturn 1 ; KeyA
      Case $30 : ProcedureReturn 2 ; KeyB
      Case $2E : ProcedureReturn 3 ; KeyC
      Case $20 : ProcedureReturn 4 ; KeyD
      Case $12 : ProcedureReturn 5 ; KeyE
      Case $21 : ProcedureReturn 6 ; KeyF
      Case $22 : ProcedureReturn 7 ; KeyG
      Case $23 : ProcedureReturn 8 ; KeyH
      Case $17 : ProcedureReturn 9 ; KeyI
      Case $24 : ProcedureReturn 10 ; KeyJ
      Case $25 : ProcedureReturn 11 ; KeyK
      Case $26 : ProcedureReturn 12 ; KeyL
      Case $32 : ProcedureReturn 13 ; KeyM
      Case $31 : ProcedureReturn 14 ; KeyN
      Case $18 : ProcedureReturn 15 ; KeyO
      Case $19 : ProcedureReturn 16 ; KeyP
      Case $10 : ProcedureReturn 17 ; KeyQ
      Case $13 : ProcedureReturn 18 ; KeyR
      Case $1F : ProcedureReturn 19 ; KeyS
      Case $14 : ProcedureReturn 20 ; KeyT
      Case $16 : ProcedureReturn 21 ; KeyU
      Case $2F : ProcedureReturn 22 ; KeyV
      Case $11 : ProcedureReturn 23 ; KeyW
      Case $2D : ProcedureReturn 24 ; KeyX
      Case $15 : ProcedureReturn 25 ; KeyY
      Case $2C : ProcedureReturn 26 ; KeyZ
      Case $2 : ProcedureReturn 27 ; Digit1
      Case $3 : ProcedureReturn 28 ; Digit2
      Case $4 : ProcedureReturn 29 ; Digit3
      Case $5 : ProcedureReturn 30 ; Digit4
      Case $6 : ProcedureReturn 31 ; Digit5
      Case $7 : ProcedureReturn 32 ; Digit6
      Case $8 : ProcedureReturn 33 ; Digit7
      Case $9 : ProcedureReturn 34 ; Digit8
      Case $A : ProcedureReturn 35 ; Digit9
      Case $B : ProcedureReturn 36 ; Digit0
      Case $1C : ProcedureReturn 37 ; Enter
      Case $1 : ProcedureReturn 38 ; Escape
      Case $E : ProcedureReturn 39 ; Backspace
      Case $F : ProcedureReturn 40 ; Tab
      Case $39 : ProcedureReturn 41 ; Space
      Case $C : ProcedureReturn 42 ; Minus
      Case $D : ProcedureReturn 43 ; Equal
      Case $1A : ProcedureReturn 44 ; BracketLeft
      Case $1B : ProcedureReturn 45 ; BracketRight
      Case $2B : ProcedureReturn 46 ; Backslash
      Case $27 : ProcedureReturn 47 ; Semicolon
      Case $28 : ProcedureReturn 48 ; Quote
      Case $29 : ProcedureReturn 49 ; Backquote
      Case $33 : ProcedureReturn 50 ; Comma
      Case $34 : ProcedureReturn 51 ; Period
      Case $35 : ProcedureReturn 52 ; Slash
      Case $3A : ProcedureReturn 53 ; CapsLock
      Case $3B : ProcedureReturn 54 ; F1
      Case $3C : ProcedureReturn 55 ; F2
      Case $3D : ProcedureReturn 56 ; F3
      Case $3E : ProcedureReturn 57 ; F4
      Case $3F : ProcedureReturn 58 ; F5
      Case $40 : ProcedureReturn 59 ; F6
      Case $41 : ProcedureReturn 60 ; F7
      Case $42 : ProcedureReturn 61 ; F8
      Case $43 : ProcedureReturn 62 ; F9
      Case $44 : ProcedureReturn 63 ; F10
      Case $57 : ProcedureReturn 64 ; F11
      Case $58 : ProcedureReturn 65 ; F12
      Case $54 : ProcedureReturn 66 ; PrintScreen
      Case $E052 : ProcedureReturn 67 ; Insert
      Case $E047 : ProcedureReturn 68 ; Home
      Case $E049 : ProcedureReturn 69 ; PageUp
      Case $E053 : ProcedureReturn 70 ; Delete
      Case $E04F : ProcedureReturn 71 ; End
      Case $E051 : ProcedureReturn 72 ; PageDown
      Case $E04D : ProcedureReturn 73 ; ArrowRight
      Case $E04B : ProcedureReturn 74 ; ArrowLeft
      Case $E050 : ProcedureReturn 75 ; ArrowDown
      Case $E048 : ProcedureReturn 76 ; ArrowUp
      Case $1D : ProcedureReturn 77 ; ControlLeft
      Case $2A : ProcedureReturn 78 ; ShiftLeft
      Case $38 : ProcedureReturn 79 ; AltLeft
      Case $E05B : ProcedureReturn 80 ; MetaLeft
      Case $E01D : ProcedureReturn 81 ; ControlRight
      Case $36 : ProcedureReturn 82 ; ShiftRight
      Case $E038 : ProcedureReturn 83 ; AltRight
      Case $E05C : ProcedureReturn 84 ; MetaRight
      Case $E046 : ProcedureReturn 85 ; Pause
      Case $46 : ProcedureReturn 86 ; ScrollLock
      Case $45 : ProcedureReturn 87 ; NumLock
      Case $E05D : ProcedureReturn 88 ; ContextMenu
      Case $E035 : ProcedureReturn 89 ; NumpadDivide
      Case $37 : ProcedureReturn 90 ; NumpadMultiply
      Case $4A : ProcedureReturn 91 ; NumpadSubtract
      Case $4E : ProcedureReturn 92 ; NumpadAdd
      Case $E01C : ProcedureReturn 93 ; NumpadEnter
      Case $4F : ProcedureReturn 94 ; Numpad1
      Case $50 : ProcedureReturn 95 ; Numpad2
      Case $51 : ProcedureReturn 96 ; Numpad3
      Case $4B : ProcedureReturn 97 ; Numpad4
      Case $4C : ProcedureReturn 98 ; Numpad5
      Case $4D : ProcedureReturn 99 ; Numpad6
      Case $47 : ProcedureReturn 100 ; Numpad7
      Case $48 : ProcedureReturn 101 ; Numpad8
      Case $49 : ProcedureReturn 102 ; Numpad9
      Case $52 : ProcedureReturn 103 ; Numpad0
      Case $53 : ProcedureReturn 104 ; NumpadDecimal
      Case $56 : ProcedureReturn 106 ; IntlBackslash
      Case $7D : ProcedureReturn 107 ; IntlYen
      Case $73 : ProcedureReturn 108 ; IntlRo
      Case $70 : ProcedureReturn 109 ; KanaMode
      Case $79 : ProcedureReturn 110 ; Convert
      Case $7B : ProcedureReturn 111 ; NonConvert
      Case $E020 : ProcedureReturn 112 ; AudioVolumeMute
      Case $E030 : ProcedureReturn 113 ; AudioVolumeUp
      Case $E02E : ProcedureReturn 114 ; AudioVolumeDown
      Case $5A : ProcedureReturn 115 ; F20
      Case $74 : ProcedureReturn 116 ; F21
      Case $E079 : ProcedureReturn 117 ; F22
      Case $6D : ProcedureReturn 118 ; F23
      Case $6F : ProcedureReturn 119 ; F24
      Case $5D : ProcedureReturn 120 ; F13
      Case $5E : ProcedureReturn 121 ; F14
      Case $5F : ProcedureReturn 122 ; F15
      Case $55 : ProcedureReturn 123 ; F16
      Case $E003 : ProcedureReturn 124 ; F17
      Case $E077 : ProcedureReturn 125 ; F18
      Case $E004 : ProcedureReturn 126 ; F19
    EndSelect
    ProcedureReturn 0
  EndProcedure
EndModule
