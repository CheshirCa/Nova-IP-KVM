; Copyright (C) CheshirCa 2026 https://t.me/cheshircanest
; Non-commercial use only. See LICENSE for complete terms.

; DPAPI protects the saved password for the current Windows user. PureBasic's
; preference library stores the non-secret fields but has no DPAPI equivalent.
DeclareModule ClientSettings
  Structure Values
    host.s
    port.s
    user.s
    password.s
    videoPort.s
  EndStructure
  Declare.s Path()
  Declare.i Save(*v.Values)
  Declare.i Load(*v.Values)
  Declare.i Remove()
EndDeclareModule

Module ClientSettings
  Import "Crypt32.lib"
    CryptProtectData(*input, description.p-unicode, *entropy, reserved.i, *prompt, flags.l, *output)
    CryptUnprotectData(*input, *description, *entropy, reserved.i, *prompt, flags.l, *output)
  EndImport
  Structure Blob
    size.l
    padding.l ; DATA_BLOB aligns its pointer to eight bytes on x64.
    *data
  EndStructure
  Procedure.s Path()
    CompilerIf Defined(KVMSettingsTest,#PB_Constant)
      ProcedureReturn GetCurrentDirectory()+"settings-selftest.ini"
    CompilerEndIf
    ProcedureReturn GetHomeDirectory()+"NovaKVM-v2.ini"
  EndProcedure
  Procedure.i Save(*v.Values)
    Protected input.Blob, output.Blob, encoded.s, i.i, ok.i
    input\size=StringByteLength(*v\password,#PB_Unicode) : input\data=@*v\password
    If input\size>0
      If Not CryptProtectData(@input,"Nova KVM",0,0,0,1,@output)
        CompilerIf Defined(KVMSettingsTest,#PB_Constant) : PrintN("DPAPI error: "+Str(GetLastError_())) : CompilerEndIf
        ProcedureReturn #False
      EndIf
      For i=0 To output\size-1 : encoded+RSet(Hex(PeekA(output\data+i)),2,"0") : Next
      LocalFree_(output\data)
    EndIf
    If Not CreatePreferences(Path(),#PB_Preference_NoSpace) : ProcedureReturn #False : EndIf
    PreferenceGroup("Connection")
    WritePreferenceString("Host",*v\host) : WritePreferenceString("Port",*v\port)
    WritePreferenceString("User",*v\user) : WritePreferenceString("VideoPort",*v\videoPort)
    WritePreferenceString("PasswordDPAPI",encoded)
    ClosePreferences()
    ProcedureReturn Bool(FileSize(Path())>=0)
  EndProcedure
  Procedure.i Load(*v.Values)
    Protected input.Blob, output.Blob, encoded.s, i.i, pair.s, n.i
    If Not OpenPreferences(Path(),0,#PB_UTF8) : ProcedureReturn #False : EndIf
    PreferenceGroup("Connection")
    *v\host=ReadPreferenceString("Host","") : *v\port=ReadPreferenceString("Port","")
    *v\user=ReadPreferenceString("User","") : *v\videoPort=ReadPreferenceString("VideoPort","")
    encoded=ReadPreferenceString("PasswordDPAPI","") : ClosePreferences()
    If encoded<>""
      If Len(encoded)%2 Or Len(encoded)>16384 : ProcedureReturn #False : EndIf
      input\size=Len(encoded)/2 : input\data=AllocateMemory(input\size)
      If Not input\data : ProcedureReturn #False : EndIf
      For i=0 To input\size-1
        pair=UCase(Mid(encoded,i*2+1,2))
        If FindString("0123456789ABCDEF",Left(pair,1))=0 Or FindString("0123456789ABCDEF",Right(pair,1))=0
          FreeMemory(input\data) : ProcedureReturn #False
        EndIf
        PokeA(input\data+i,Val("$"+pair))
      Next
      n=CryptUnprotectData(@input,0,0,0,0,1,@output) : FreeMemory(input\data)
      If Not n : ProcedureReturn #False : EndIf
      If output\size%2 Or output\size>2048 : FillMemory(output\data,output\size) : LocalFree_(output\data) : ProcedureReturn #False : EndIf
      *v\password=PeekS(output\data,output\size/2,#PB_Unicode)
      FillMemory(output\data,output\size) : LocalFree_(output\data)
    EndIf
    ProcedureReturn #True
  EndProcedure
  Procedure.i Remove()
    If FileSize(Path())=-1 : ProcedureReturn #True : EndIf
    ProcedureReturn DeleteFile(Path())
  EndProcedure
EndModule
