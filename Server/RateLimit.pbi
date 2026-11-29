; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Bounded, monotonic-time login limiter. Callers serialize access.
DeclareModule RateLimit
  #MaxPeers=256
  Structure Peer
    address.s
    start.q
    blockedUntil.q
    failures.i
  EndStructure
  Structure Limiter
    peers.Peer[#MaxPeers]
    globalStart.q
    globalBlockedUntil.q
    globalFailures.i
  EndStructure
  Declare.i Allowed(*limiter.Limiter, address.s, now.q)
  Declare Failure(*limiter.Limiter, address.s, now.q)
EndDeclareModule
Module RateLimit
  Procedure.i Slot(*limiter.Limiter,address.s,now.q,create.i)
    Protected i.i, free.i=-1
    If address="" : ProcedureReturn -1 : EndIf
    For i=0 To #MaxPeers-1
      If *limiter\peers[i]\address=address : ProcedureReturn i : EndIf
      If *limiter\peers[i]\address="" Or (now>=*limiter\peers[i]\blockedUntil And now-*limiter\peers[i]\start>=60000)
        If free=-1 : free=i : EndIf
      EndIf
    Next
    If create And free>=0
      *limiter\peers[free]\address=address : *limiter\peers[free]\start=now
      *limiter\peers[free]\blockedUntil=0 : *limiter\peers[free]\failures=0
      ProcedureReturn free
    EndIf
    ProcedureReturn -1
  EndProcedure
  Procedure.i Allowed(*limiter.Limiter,address.s,now.q)
    Protected slot.i
    If now<0 Or now<*limiter\globalBlockedUntil : ProcedureReturn #False : EndIf
    ; Reserve before accepting an attempt; a full table fails closed.
    slot=Slot(*limiter,address,now,#True)
    If slot<0 Or now<*limiter\peers[slot]\blockedUntil : ProcedureReturn #False : EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure Failure(*limiter.Limiter,address.s,now.q)
    Protected slot.i=Slot(*limiter,address,now,#False)
    If slot<0 : ProcedureReturn : EndIf
    If now-*limiter\peers[slot]\start>=60000
      *limiter\peers[slot]\start=now : *limiter\peers[slot]\failures=0
    EndIf
    *limiter\peers[slot]\failures+1
    If *limiter\peers[slot]\failures>=5
      *limiter\peers[slot]\blockedUntil=now+60000
      *limiter\peers[slot]\start=now : *limiter\peers[slot]\failures=0
    EndIf
    If now-*limiter\globalStart>=60000
      *limiter\globalStart=now : *limiter\globalFailures=0
    EndIf
    *limiter\globalFailures+1
    If *limiter\globalFailures>=60
      *limiter\globalBlockedUntil=now+60000
      *limiter\globalStart=now : *limiter\globalFailures=0
    EndIf
  EndProcedure
EndModule
