; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; HIDBridge.pbi - PureBasic 6.41 x64. No input is sent on open or close.
; Include in a /THREAD build. All public operations are serialized by one mutex.
; The caller must initialize once, and stop all callers before Shutdown().
; After a transport/protocol failure the port is closed: an old reply must not
; be mistaken for the answer to a later command. Reconnection does not clear HID.

DeclareModule HIDBridge
  Enumeration 0
    #OK
    #NotInitialized
    #NotOpen
    #OpenFailed
    #BadArgument
    #InputNotCaptured
    #WriteFailed
    #ReadFailed
    #Timeout
    #BadHeader
    #BadCRC
    #DeviceError
    #ResetRequired
    #UnexpectedData
  EndEnumeration
  Declare.i Init()
  Declare Shutdown()
  Declare.i Open(portName.s)
  Declare Close()
  Declare.i Ping(*status)
  Declare.i BeginCapture()
  Declare.i EndCapture(*status)
  Declare.i Key(code.i, pressed.i, *status)
  Declare.i Button(button.i, pressed.i, *status)
  Declare.i Move(dx.i, dy.i, *status)
  Declare.i Wheel(delta.i, *status)
  Declare.i IsUncertain()
  Declare.i CRC16(*data, length.i)
  Declare BuildFrame(*frame, command.i, a.i, b.i, c.i, d.i)
  Declare.i ValidateResponse(*frame)
  Declare.s ErrorText(code.i)
EndDeclareModule

Module HIDBridge
  EnableExplicit
  Global mutex.i, port.i, captured.i, uncertain.i, heldButtons.i
  Global Dim heldKeys.a(255)

  Procedure.i CRC16(*data, length.i)
    Protected crc.i = $FFFF, i.i, bit.i
    For i = 0 To length - 1
      crc ! PeekA(*data + i)
      For bit = 1 To 8
        If crc & 1 : crc = (crc >> 1) ! $A001 : Else : crc >> 1 : EndIf
      Next
    Next
    ProcedureReturn crc & $FFFF
  EndProcedure

  Procedure BuildFrame(*frame, command.i, a.i, b.i, c.i, d.i)
    Protected crc.i
    PokeA(*frame, $33) : PokeA(*frame + 1, command)
    PokeA(*frame + 2, a) : PokeA(*frame + 3, b)
    PokeA(*frame + 4, c) : PokeA(*frame + 5, d)
    crc = CRC16(*frame, 6)
    PokeA(*frame + 6, crc >> 8) : PokeA(*frame + 7, crc & $FF)
  EndProcedure

  Procedure.i ValidateResponse(*frame)
    Protected code.i, crc.i
    If PeekA(*frame) <> $34 : ProcedureReturn #BadHeader : EndIf
    crc = (PeekA(*frame + 6) << 8) | PeekA(*frame + 7)
    If CRC16(*frame, 6) <> crc : ProcedureReturn #BadCRC : EndIf
    code = PeekA(*frame + 1)
    If (code & $80) = 0 : ProcedureReturn #DeviceError : EndIf
    If code & $40 : ProcedureReturn #ResetRequired : EndIf
    ProcedureReturn #OK
  EndProcedure

  Procedure.i Init()
    If mutex : ProcedureReturn #True : EndIf
    mutex = CreateMutex()
    ProcedureReturn Bool(mutex <> 0)
  EndProcedure

  Procedure CloseLocked()
    If port : CloseSerialPort(port) : port = 0 : EndIf
    captured = #False
  EndProcedure

  Procedure Close()
    If mutex
      LockMutex(mutex)
      ; Closing while captured cannot guarantee that remote keys are released.
      If captured : uncertain = #True : EndIf
      CloseLocked()
      UnlockMutex(mutex)
    EndIf
  EndProcedure

  Procedure Shutdown()
    If mutex
      Close()
      FreeMutex(mutex) : mutex = 0
    EndIf
  EndProcedure

  Procedure.i Open(portName.s)
    Protected result.i, count.i, received.i, started.q
    Dim discard.a(63)
    If mutex = 0 : ProcedureReturn #NotInitialized : EndIf
    If Len(portName) < 4 Or UCase(Left(portName, 3)) <> "COM" : ProcedureReturn #BadArgument : EndIf
    LockMutex(mutex)
    If port
      result = #OpenFailed
    Else
      port = OpenSerialPort(#PB_Any, portName, 115200, #PB_SerialPort_NoParity, 8, 1, #PB_SerialPort_NoHandshake, 1024, 1024)
      If port = 0
        result = #OpenFailed
      Else
        SetSerialPortStatus(port, #PB_SerialPort_DTR, 1)
        SerialPortTimeouts(port, 20, 30, 0, 1000, 0)
        ; The tested bridge needs startup time. Drain startup bytes, bounded.
        Delay(300)
        started = ElapsedMilliseconds()
        Repeat
          count = AvailableSerialPortInput(port)
          If count <= 0 : Break : EndIf
          If count > 64 : count = 64 : EndIf
          received = ReadSerialPortData(port, @discard(0), count)
          If received <= 0 : result = #ReadFailed : Break : EndIf
        Until ElapsedMilliseconds() - started >= 200
        If AvailableSerialPortInput(port) > 0 : result = #UnexpectedData : EndIf
        If result <> #OK : CloseLocked() : EndIf
      EndIf
    EndIf
    UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  ; Caller holds mutex. No retries: a timed-out command may have executed.
  Procedure.i ExchangeLocked(command.i, a.i, b.i, *status)
    Protected result.i, sent.i, got.i, n.i, available.i, started.q
    Dim tx.a(7) : Dim rx.a(7)
    If port = 0 : ProcedureReturn #NotOpen : EndIf
    If AvailableSerialPortInput(port) <> 0
      result = #UnexpectedData
    Else
      BuildFrame(@tx(0), command, a, b, 0, 0)
      sent = WriteSerialPortData(port, @tx(0), 8)
      If sent <> 8
        result = #WriteFailed
      Else
        started = ElapsedMilliseconds()
        While got < 8 And ElapsedMilliseconds() - started < 1000
          available = AvailableSerialPortInput(port)
          If available > 0
            n = 8 - got : If n > available : n = available : EndIf
            n = ReadSerialPortData(port, @rx(got), n)
            If n <= 0 : result = #ReadFailed : Break : EndIf
            got + n
          Else
            Delay(5)
          EndIf
        Wend
        If result = #OK
          If got <> 8 : result = #Timeout : Else : result = ValidateResponse(@rx(0)) : EndIf
        EndIf
        If result = #OK And *status : CopyMemory(@rx(1), *status, 5) : EndIf
      EndIf
    EndIf
    If result <> #OK
      ; A failed command may still have reached the device; never assume release.
      If captured Or command <> $01 : uncertain = #True : EndIf
      CloseLocked()
    EndIf
    ProcedureReturn result
  EndProcedure

  Procedure.i Ping(*status)
    Protected result.i
    If mutex = 0 : ProcedureReturn #NotInitialized : EndIf
    LockMutex(mutex) : result = ExchangeLocked($01, 0, 0, *status) : UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  Procedure.i BeginCapture()
    Protected result.i
    If mutex = 0 : ProcedureReturn #NotInitialized : EndIf
    LockMutex(mutex)
    If port = 0 : result = #NotOpen
    Else : captured = #True : result = #OK
    EndIf
    UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  ; PiKVM PS/2 Clear does not send keyboard key-up events. Release each
  ; locally tracked key and button explicitly before Clear. No key values are
  ; written to disk or logs. An interrupted exchange remains uncertain.
  Procedure.i ReleaseTrackedLocked(*status)
    Protected code.i, button.i, mask.i, bit.i, result.i
    ; Release regular keys first, then modifier keys, preserving chord ordering.
    For code = 1 To 255
      If (code < 77 Or code > 84) And heldKeys(code)
        result = ExchangeLocked($11, code, 0, *status)
        If result <> #OK : ProcedureReturn result : EndIf
        heldKeys(code) = 0
        ; Space out releases so normal PS/2 output can drain. This cannot
        ; guarantee delivery if the host inhibits the PS/2 clock.
        Delay(10)
      EndIf
    Next
    For code = 77 To 84
      If heldKeys(code)
        result = ExchangeLocked($11, code, 0, *status)
        If result <> #OK : ProcedureReturn result : EndIf
        heldKeys(code) = 0
        Delay(10)
      EndIf
    Next
    For button = 1 To 3
      bit = 1 << (button - 1)
      If heldButtons & bit
        Select button
          Case 1 : mask = $80
          Case 2 : mask = $40
          Case 3 : mask = $20
        EndSelect
        result = ExchangeLocked($13, mask, 0, *status)
        If result <> #OK : ProcedureReturn result : EndIf
        heldButtons & ~bit
        Delay(10)
      EndIf
    Next
    ProcedureReturn ExchangeLocked($10, 0, 0, *status)
  EndProcedure

  Procedure.i EndCapture(*status)
    Protected result.i
    If mutex = 0 : ProcedureReturn #NotInitialized : EndIf
    LockMutex(mutex)
    If captured
      result = ReleaseTrackedLocked(*status)
      If result = #OK : uncertain = #False : EndIf
      captured = #False
    Else
      result = #InputNotCaptured
    EndIf
    UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  Procedure.i InputCommand(command.i, a.i, b.i, *status)
    Protected result.i
    If mutex = 0 : ProcedureReturn #NotInitialized : EndIf
    LockMutex(mutex)
    If Not captured : result = #InputNotCaptured : Else : result = ExchangeLocked(command, a, b, *status) : EndIf
    UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  Procedure.i Key(code.i, pressed.i, *status)
    Protected result.i
    If code < 1 Or code > 255 Or (pressed <> 0 And pressed <> 1) : ProcedureReturn #BadArgument : EndIf
    If mutex = 0 : ProcedureReturn #NotInitialized : EndIf
    LockMutex(mutex)
    If Not captured
      result = #InputNotCaptured
    Else
      ; A write may reach the device even if its response is lost.
      If pressed : heldKeys(code) = 1 : EndIf
      result = ExchangeLocked($11, code, pressed, *status)
      If result = #OK And Not pressed : heldKeys(code) = 0 : EndIf
    EndIf
    UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  Procedure.i Button(button.i, pressed.i, *status)
    Protected mask.i, bit.i, result.i
    If pressed <> 0 And pressed <> 1 : ProcedureReturn #BadArgument : EndIf
    Select button
      Case 1 : mask = $80 : If pressed : mask | $08 : EndIf
      Case 2 : mask = $40 : If pressed : mask | $04 : EndIf
      Case 3 : mask = $20 : If pressed : mask | $02 : EndIf
      Default : ProcedureReturn #BadArgument
    EndSelect
    If mutex = 0 : ProcedureReturn #NotInitialized : EndIf
    bit = 1 << (button - 1)
    LockMutex(mutex)
    If Not captured
      result = #InputNotCaptured
    Else
      If pressed : heldButtons | bit : EndIf
      result = ExchangeLocked($13, mask, 0, *status)
      If result = #OK And Not pressed : heldButtons & ~bit : EndIf
    EndIf
    UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  Procedure.i Move(dx.i, dy.i, *status)
    If dx < -127 Or dx > 127 Or dy < -127 Or dy > 127 : ProcedureReturn #BadArgument : EndIf
    ProcedureReturn InputCommand($15, dx & $FF, dy & $FF, *status)
  EndProcedure

  Procedure.i Wheel(delta.i, *status)
    If delta < -127 Or delta > 127 : ProcedureReturn #BadArgument : EndIf
    ProcedureReturn InputCommand($14, 0, delta & $FF, *status)
  EndProcedure

  Procedure.i IsUncertain()
    Protected result.i
    If mutex = 0 : ProcedureReturn #True : EndIf
    LockMutex(mutex) : result = uncertain : UnlockMutex(mutex)
    ProcedureReturn result
  EndProcedure

  Procedure.s ErrorText(code.i)
    Select code
      Case #OK : ProcedureReturn "OK"
      Case #NotInitialized : ProcedureReturn "Not initialized"
      Case #NotOpen : ProcedureReturn "Port not open"
      Case #OpenFailed : ProcedureReturn "Port could not be opened"
      Case #BadArgument : ProcedureReturn "Invalid argument"
      Case #InputNotCaptured : ProcedureReturn "Input not captured"
      Case #WriteFailed : ProcedureReturn "Serial write failed or incomplete"
      Case #ReadFailed : ProcedureReturn "Serial read failed"
      Case #Timeout : ProcedureReturn "Response timeout"
      Case #BadHeader : ProcedureReturn "Invalid response header"
      Case #BadCRC : ProcedureReturn "Invalid response CRC"
      Case #DeviceError : ProcedureReturn "Device error or uncertain input state"
      Case #ResetRequired : ProcedureReturn "Device reports reset required"
      Case #UnexpectedData : ProcedureReturn "Unexpected serial input"
      Default : ProcedureReturn "Unknown error"
    EndSelect
  EndProcedure
EndModule
