; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; Atomic verifier-file replacement. PB file APIs do not provide an explicit
; creation-time Windows DACL; WinAPI creates protected temporary/lock files.
; The file contains password-derived keys, never plaintext passwords.
DeclareModule UserStoreWrite
  Import "advapi32.lib"
    ConvertStringSecurityDescriptorToSecurityDescriptorW(*text,revision.l,*descriptor,*size)
  EndImport
  Declare.i Lock(path.s)
  Declare Unlock()
  Declare.i Save(path.s,*store.UserStore::Store)
EndDeclareModule
Module UserStoreWrite
  Procedure.s BytesHex(*bytes,length.i)
    Protected i.i, result.s
    For i=0 To length-1 : result+RSet(Hex(PeekA(*bytes+i),#PB_Byte),2,"0") : Next
    ProcedureReturn result
  EndProcedure
  Procedure.i CreateProtected(path.s)
    Protected descriptor.i, handle.i, attributes.SECURITY_ATTRIBUTES, ok.i
    If Not ConvertStringSecurityDescriptorToSecurityDescriptorW(@"D:P(A;;FA;;;SY)(A;;FA;;;OW)",1,@descriptor,0) : ProcedureReturn #False : EndIf
    attributes\nLength=SizeOf(SECURITY_ATTRIBUTES) : attributes\lpSecurityDescriptor=descriptor
    handle=CreateFile_(@path,#GENERIC_WRITE,0,@attributes,#CREATE_NEW,#FILE_ATTRIBUTE_NORMAL,0)
    If handle<>#INVALID_HANDLE_VALUE : CloseHandle_(handle) : ok=#True : EndIf
    LocalFree_(descriptor)
    ProcedureReturn ok
  EndProcedure
  Global lockedPath.s
  Procedure.i Lock(path.s)
    If path="" Or lockedPath<>"" : ProcedureReturn #False : EndIf
    If Not CreateProtected(path+".lock") : ProcedureReturn #False : EndIf
    lockedPath=path
    ProcedureReturn #True
  EndProcedure
  Procedure Unlock()
    If lockedPath<>"" : DeleteFile(lockedPath+".lock") : lockedPath="" : EndIf
  EndProcedure
  Procedure.i Save(path.s,*store.UserStore::Store)
    Protected tempPath.s, f.i, i.i, valid.i=#True, ownsLock.i
    Protected verify.UserStore::Store
    If path="" Or *store\count<1 Or *store\count>UserStore::#MaxUsers : ProcedureReturn #False : EndIf
    If lockedPath<>path
      If lockedPath<>"" Or Not Lock(path) : ProcedureReturn #False : EndIf
      ownsLock=#True
    EndIf
    tempPath=path+".tmp-"+Hex(GetCurrentProcessId_())
    If Not CreateProtected(tempPath)
      If ownsLock : Unlock() : EndIf
      ProcedureReturn #False
    EndIf
    f=OpenFile(#PB_Any,tempPath,#PB_UTF8 | #PB_File_NoBuffering)
    If Not f
      valid=#False
    Else
      If Not WriteStringN(f,"[Users]",#PB_UTF8) Or Not WriteStringN(f,"Count="+Str(*store\count),#PB_UTF8) : valid=#False : EndIf
      For i=0 To *store\count-1
        If Not WriteStringN(f,"[User"+Str(i+1)+"]",#PB_UTF8) Or Not WriteStringN(f,"Name="+*store\users[i]\name,#PB_UTF8) Or Not WriteStringN(f,"Iterations="+Str(*store\users[i]\iterations),#PB_UTF8) Or Not WriteStringN(f,"SaltHex="+BytesHex(@*store\users[i]\salt[0],16),#PB_UTF8) Or Not WriteStringN(f,"KeyHex="+BytesHex(@*store\users[i]\key[0],32),#PB_UTF8)
          valid=#False : Break
        EndIf
      Next
      CloseFile(f)
    EndIf
    ; Refuse to replace the original if its serialization does not round-trip.
    If valid And Not UserStore::Load(tempPath,@verify) : valid=#False : EndIf
    If valid And verify\count<>*store\count : valid=#False : EndIf
    If valid
      For i=0 To *store\count-1
        If verify\users[i]\name<>*store\users[i]\name Or verify\users[i]\iterations<>*store\users[i]\iterations Or Not CompareMemory(@verify\users[i]\salt[0],@*store\users[i]\salt[0],16) Or Not CompareMemory(@verify\users[i]\key[0],@*store\users[i]\key[0],32)
          valid=#False : Break
        EndIf
      Next
    EndIf
    UserStore::Clear(@verify)
    If valid And Not MoveFileEx_(@tempPath,@path,9) : valid=#False : EndIf
    If Not valid : DeleteFile(tempPath) : EndIf
    If ownsLock : Unlock() : EndIf
    ProcedureReturn valid
  EndProcedure
EndModule
