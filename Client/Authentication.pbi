; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; CNG is used because the PB Cipher library has no PBKDF2-HMAC API.
; NTSTATUS is signed 32-bit. Pointers and handles are native x64 values.
DeclareModule Authentication
  Declare.i Derive(*password, passwordSize.i, *salt, saltSize.i, iterations.q, *output)
  Declare.i Hmac(*key, keySize.i, *data, dataSize.i, *output)
  Declare.i Proof(*key, *username, nameSize.i, iterations.i, *salt, *challenge, *output)
  Declare.i RandomBytes(*output, size.i)
EndDeclareModule
Module Authentication
Import "bcrypt.lib"
  BCryptOpenAlgorithmProvider(*handle, *algorithm, *implementation, flags.l)
  BCryptCloseAlgorithmProvider(handle.i, flags.l)
  BCryptDeriveKeyPBKDF2(handle.i, *password, passwordSize.l, *salt, saltSize.l, iterations.q, *output, outputSize.l, flags.l)
  BCryptGenRandom(handle.i, *output, size.l, flags.l)
  BCryptCreateHash(handle.i, *hash, *object, objectSize.l, *secret, secretSize.l, flags.l)
  BCryptHashData(hash.i, *data, size.l, flags.l)
  BCryptFinishHash(hash.i, *output, size.l, flags.l)
  BCryptDestroyHash(hash.i)
EndImport
  Procedure.i Derive(*password, passwordSize.i, *salt, saltSize.i, iterations.q, *output)
    Protected handle.i, status.l
    If passwordSize < 1 Or passwordSize > 1024 Or saltSize < 1 Or iterations < 1 Or iterations > 2000000 : ProcedureReturn #False : EndIf
    status = BCryptOpenAlgorithmProvider(@handle, @"SHA256", 0, 8) ; BCRYPT_ALG_HANDLE_HMAC_FLAG
    If status <> 0 : ProcedureReturn #False : EndIf
    status = BCryptDeriveKeyPBKDF2(handle, *password, passwordSize, *salt, saltSize, iterations, *output, 32, 0)
    BCryptCloseAlgorithmProvider(handle, 0)
    ProcedureReturn Bool(status = 0)
  EndProcedure
  Procedure.i Hmac(*key, keySize.i, *data, dataSize.i, *output)
    Protected algorithm.i, hash.i, status.l
    If keySize < 1 Or keySize > 1024 Or dataSize < 0 Or dataSize > 4096 : ProcedureReturn #False : EndIf
    status = BCryptOpenAlgorithmProvider(@algorithm, @"SHA256", 0, 8)
    If status <> 0 : ProcedureReturn #False : EndIf
    status = BCryptCreateHash(algorithm, @hash, 0, 0, *key, keySize, 0)
    If status = 0
      status = BCryptHashData(hash, *data, dataSize, 0)
      If status = 0 : status = BCryptFinishHash(hash, *output, 32, 0) : EndIf
      BCryptDestroyHash(hash)
    EndIf
    BCryptCloseAlgorithmProvider(algorithm, 0)
    ProcedureReturn Bool(status = 0)
  EndProcedure
  Procedure.i Proof(*key, *username, nameSize.i, iterations.i, *salt, *challenge, *output)
    Protected Dim transcript.a(140)
    Protected pos.i, result.i
    If nameSize < 1 Or nameSize > 64 Or iterations < 100000 Or iterations > 2000000 : ProcedureReturn #False : EndIf
    PokeS(@transcript(0), "NovaKVM-v1-control", 18, #PB_Ascii | #PB_String_NoZero)
    pos=18 : transcript(pos)=0 : pos+1
    transcript(pos)=0 : transcript(pos+1)=nameSize : pos+2
    CopyMemory(*username,@transcript(pos),nameSize) : pos+nameSize
    transcript(pos)=(iterations>>24)&255 : transcript(pos+1)=(iterations>>16)&255
    transcript(pos+2)=(iterations>>8)&255 : transcript(pos+3)=iterations&255 : pos+4
    CopyMemory(*salt,@transcript(pos),16) : pos+16
    CopyMemory(*challenge,@transcript(pos),32) : pos+32
    result=Hmac(*key,32,@transcript(0),pos,*output)
    FillMemory(@transcript(0),141)
    ProcedureReturn result
  EndProcedure
  Procedure.i RandomBytes(*output, size.i)
    If size <= 0 Or size > 4096 : ProcedureReturn #False : EndIf
    ProcedureReturn Bool(BCryptGenRandom(0, *output, size, 2) = 0) ; system-preferred RNG
  EndProcedure
EndModule


