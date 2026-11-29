; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Server-only verifier store. The contents are authentication secrets.
; Format: [Users] Count=N; [User1] Name, Iterations, SaltHex, KeyHex.
; Never log values of SaltHex or KeyHex. No passwords are stored here.
DeclareModule UserStore
  #MaxUsers=64
  Structure User
    name.s
    iterations.i
    salt.a[16]
    key.a[32]
  EndStructure
  Structure Store
    count.i
    users.User[#MaxUsers]
  EndStructure
  Declare.i Load(path.s, *store.Store)
  Declare.i Find(*store.Store, name.s)
  Declare Clear(*store.Store)
EndDeclareModule
Module UserStore
  Procedure.i Nibble(c.i)
    If c>=48 And c<=57 : ProcedureReturn c-48 : EndIf
    If c>=65 And c<=70 : ProcedureReturn c-55 : EndIf
    If c>=97 And c<=102 : ProcedureReturn c-87 : EndIf
    ProcedureReturn -1
  EndProcedure
  Procedure.i DecodeHex(value.s,*output,size.i)
    Protected i.i, high.i, low.i
    If Len(value)<>size*2 : ProcedureReturn #False : EndIf
    For i=0 To size-1
      high=Nibble(Asc(Mid(value,2*i+1,1))) : low=Nibble(Asc(Mid(value,2*i+2,1)))
      If high<0 Or low<0 : ProcedureReturn #False : EndIf
      PokeA(*output+i,high*16+low)
    Next
    ProcedureReturn #True
  EndProcedure
  Procedure Clear(*store.Store)
    Protected i.i
    For i=0 To #MaxUsers-1
      *store\users[i]\name=""
      *store\users[i]\iterations=0
      FillMemory(@*store\users[i]\salt[0],16)
      FillMemory(@*store\users[i]\key[0],32)
    Next
    *store\count=0
  EndProcedure
  Procedure.i Find(*store.Store,name.s)
    Protected i.i
    For i=0 To *store\count-1
      If *store\users[i]\name=name : ProcedureReturn i : EndIf
    Next
    ProcedureReturn -1
  EndProcedure
  Procedure.i Load(path.s,*store.Store)
    Protected count.i, i.i, j.i, c.i, valid.i=#True, name.s, saltHex.s, keyHex.s
    Clear(*store)
    If Not OpenPreferences(path,0,#PB_UTF8) : ProcedureReturn #False : EndIf
    PreferenceGroup("Users") : count=ReadPreferenceLong("Count",-1)
    If count<1 Or count>#MaxUsers : valid=#False : EndIf
    If valid
      For i=0 To count-1
        PreferenceGroup("User"+Str(i+1))
        name=ReadPreferenceString("Name","")
        If StringByteLength(name,#PB_UTF8)<1 Or StringByteLength(name,#PB_UTF8)>64 Or Find(*store,name)>=0 : valid=#False : Break : EndIf
        For j=1 To Len(name)
          c=Asc(Mid(name,j,1))
          If c<32 Or (c>=127 And c<=159) : valid=#False : Break : EndIf
        Next
        If Not valid : Break : EndIf
        *store\users[i]\name=name
        *store\users[i]\iterations=ReadPreferenceLong("Iterations",-1)
        saltHex=ReadPreferenceString("SaltHex","") : keyHex=ReadPreferenceString("KeyHex","")
        If *store\users[i]\iterations<100000 Or *store\users[i]\iterations>2000000 Or Not DecodeHex(saltHex,@*store\users[i]\salt[0],16) Or Not DecodeHex(keyHex,@*store\users[i]\key[0],32)
          valid=#False : Break
        EndIf
        *store\count+1
      Next
    EndIf
    saltHex="" : keyHex=""
    ClosePreferences()
    If Not valid : Clear(*store) : EndIf
    ProcedureReturn valid
  EndProcedure
EndModule
