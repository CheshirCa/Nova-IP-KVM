; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

EnableExplicit
; Interactive local administration. Passwords are never command-line arguments
; or written to disk. Console mode is restored immediately after each prompt.
; WinAPI is needed because PureBasic Input() has no documented echo-off flag.
XIncludeFile "Authentication.pbi"
XIncludeFile "Identity.pbi"
XIncludeFile "UserStore.pbi"
XIncludeFile "UserStoreWrite.pbi"
Procedure.i ReadHidden(prompt.s,*result.String)
  Protected inputHandle.i, mode.l, restored.i, chars.l, count.i, readOk.i, *wide
  inputHandle=GetStdHandle_(-10)
  If inputHandle=0 Or inputHandle=-1 Or Not GetConsoleMode_(inputHandle,@mode) : ProcedureReturn #False : EndIf
  *wide=AllocateMemory(2052)
  If Not *wide : ProcedureReturn #False : EndIf
  If Not SetConsoleMode_(inputHandle,mode & ~$0004) : FreeMemory(*wide) : ProcedureReturn #False : EndIf
  Print(prompt)
  readOk=ReadConsole_(inputHandle,*wide,1025,@chars,0)
  restored=SetConsoleMode_(inputHandle,mode)
  PrintN("")
  count=chars
  While count>0 And (PeekU(*wide+2*(count-1))=13 Or PeekU(*wide+2*(count-1))=10) : count-1 : Wend
  If readOk And restored And chars<1025 And count>0 : *result\s=PeekS(*wide,count,#PB_Unicode) : EndIf
  FillMemory(*wide,2052) : FreeMemory(*wide)
  ProcedureReturn Bool(readOk And restored And chars<1025 And count>0)
EndProcedure
Procedure EraseString(*value.String)
  Protected size.i=StringByteLength(*value\s,#PB_Unicode)
  If size>0 : FillMemory(@*value\s,size) : EndIf
  *value\s=""
EndProcedure
Procedure.i Run(path.s)
  Protected name.s, nameBytes.i, index.i, size.i, *password, result.i
  Protected store.UserStore::Store, first.String, second.String, decoded.String
  Protected Dim encodedName.a(64)
If FileSize(path)>=0
  If Not UserStore::Load(path,@store) : PrintN("Cannot read user file") : ProcedureReturn 1 : EndIf
ElseIf FileSize(path)<>-1
  PrintN("Invalid users file path") : ProcedureReturn 1
EndIf
Print("User name: ") : name=Input()
nameBytes=StringByteLength(name,#PB_UTF8)
If nameBytes<1 Or nameBytes>64 Or Trim(name)<>name : PrintN("Invalid user name") : UserStore::Clear(@store) : ProcedureReturn 1 : EndIf
PokeS(@encodedName(0),name,-1,#PB_UTF8)
If Not Identity::Decode(@encodedName(0),nameBytes,@decoded) Or decoded\s<>name : PrintN("Invalid user name") : UserStore::Clear(@store) : ProcedureReturn 1 : EndIf
index=UserStore::Find(@store,name)
If index<0
  If store\count>=UserStore::#MaxUsers : PrintN("User limit reached") : UserStore::Clear(@store) : ProcedureReturn 1 : EndIf
  index=store\count : store\count+1 : store\users[index]\name=name
EndIf
If Not ReadHidden("Password: ",@first) Or Not ReadHidden("Repeat password: ",@second)
  EraseString(@first) : EraseString(@second) : UserStore::Clear(@store) : PrintN("Console input unavailable") : ProcedureReturn 1
EndIf
size=StringByteLength(first\s,#PB_UTF8)
If size<1 Or size>1024 Or first\s<>second\s
  EraseString(@first) : EraseString(@second) : UserStore::Clear(@store) : PrintN("Password mismatch or invalid length") : ProcedureReturn 1
EndIf
*password=AllocateMemory(size+1)
If Not *password : EraseString(@first) : EraseString(@second) : UserStore::Clear(@store) : ProcedureReturn 1 : EndIf
PokeS(*password,first\s,-1,#PB_UTF8)
EraseString(@first) : EraseString(@second)
store\users[index]\iterations=600000
If Authentication::RandomBytes(@store\users[index]\salt[0],16)
  result=Authentication::Derive(*password,size,@store\users[index]\salt[0],16,600000,@store\users[index]\key[0])
EndIf
FillMemory(*password,size+1) : FreeMemory(*password)
If result : result=UserStoreWrite::Save(path,@store) : EndIf
UserStore::Clear(@store)
If Not result : PrintN("Could not update verifier file; original preserved where possible") : ProcedureReturn 1 : EndIf
PrintN("User verifier saved. Only the owner and SYSTEM have access by default.")
ProcedureReturn 0
EndProcedure

Define path.s, result.i
OpenConsole()
If CountProgramParameters()<>1 : PrintN("Usage: KVMUser.exe <users.ini>") : End 2 : EndIf
path=ProgramParameter(0)
If Not UserStoreWrite::Lock(path) : PrintN("User file is locked or unavailable") : End 1 : EndIf
result=Run(path)
UserStoreWrite::Unlock()
End result
