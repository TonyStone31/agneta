unit Hardening;

{$mode ObjFPC}{$H+}

// Keeps the memory of this program, with the open vault in it, out of crash
// dumps, away from other programs of the same user, and out of swap where the
// system allows it. Memory given back is wiped first, so a password does not
// stay behind in it after the vault is locked. In use from the start: this
// unit comes first in the program.

interface

implementation

{$IFDEF UNIX}
uses
  BaseUnix;
{$ENDIF}
{$IFDEF WINDOWS}
uses
  Windows;
{$ENDIF}

// --- memory given back is wiped first ----------------------------------------

var
  Plain: TMemoryManager;

procedure Wipe(P: Pointer);
begin
  if P <> nil then
    FillChar(P^, Plain.MemSize(P), 0);
end;

function WipedFreeMem(P: Pointer): PtrUInt;
begin
  Wipe(P);
  Result := Plain.FreeMem(P);
end;

function WipedFreeMemSize(P: Pointer; Size: PtrUInt): PtrUInt;
begin
  Wipe(P);
  Result := Plain.FreeMemSize(P, Size);
end;

// The heap would move a block without wiping the old place, so a block that
// grows moves here, and the old one is wiped.
function WipedReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
var
  Fresh: Pointer;
  Old: PtrUInt;
begin
  if (P = nil) or (Size = 0) then
  begin
    if P <> nil then
      Wipe(P);
    Result := Plain.ReAllocMem(P, Size);
    Exit;
  end;
  Old := Plain.MemSize(P);
  // it fits: the block stays, and is wiped whole when it is given back
  if Size <= Old then
    Exit(P);
  Fresh := Plain.GetMem(Size);
  Move(P^, Fresh^, Old);
  Wipe(P);
  Plain.FreeMem(P);
  P := Fresh;
  Result := Fresh;
end;

procedure WipeFreedMemory;
var
  Wiping: TMemoryManager;
begin
  GetMemoryManager(Plain);
  Wiping := Plain;
  Wiping.FreeMem := @WipedFreeMem;
  Wiping.FreeMemSize := @WipedFreeMemSize;
  Wiping.ReAllocMem := @WipedReAllocMem;
  SetMemoryManager(Wiping);
end;

{$IFDEF LINUX}
// --- Linux --------------------------------------------------------------------

const
  PR_SET_DUMPABLE = 4;
  M_PERTURB = -6;
  MCL_CURRENT = 1;
  MCL_FUTURE = 2;
  MCL_ONFAULT = 4;
  // pinning all memory only where the limit leaves room to grow (no limit
  // is the largest number)
  EnoughToPin = QWord(4) * 1024 * 1024 * 1024;

function prctl(Option: longint; A, B, C, D: culong): longint; cdecl; external 'c';
function mallopt(Param, Value: longint): longint; cdecl; external 'c';
function mlockall(Flags: longint): longint; cdecl; external 'c';

procedure Harden;
var
  Limit: TRLimit;
begin
  Limit.rlim_cur := 0;
  Limit.rlim_max := 0;
  fpSetRLimit(RLIMIT_CORE, @Limit);
  // nor can programs of the same user read its memory or attach to it
  prctl(PR_SET_DUMPABLE, 0, 0, 0, 0);
  // the C library, which the toolkit uses, overwrites what it gets back too
  mallopt(M_PERTURB, $5A);
  // no swap, when the system lets this user pin that much
  if (fpGetRLimit(RLIMIT_MEMLOCK, @Limit) = 0) and
    (QWord(Limit.rlim_cur) >= EnoughToPin) then
    mlockall(MCL_CURRENT or MCL_FUTURE or MCL_ONFAULT);
end;
{$ENDIF}

{$IFDEF DARWIN}
// --- Mac ----------------------------------------------------------------------

const
  PT_DENY_ATTACH = 31;

function ptrace(Request: longint; Pid: longint; Addr: Pointer; Data: longint): longint; cdecl; external 'c';

procedure Harden;
var
  Limit: TRLimit;
begin
  Limit.rlim_cur := 0;
  Limit.rlim_max := 0;
  fpSetRLimit(RLIMIT_CORE, @Limit);
  // no debugger can attach to it
  ptrace(PT_DENY_ATTACH, 0, nil, 0);
end;
{$ENDIF}

{$IFDEF WINDOWS}
// --- Windows ------------------------------------------------------------------

const
  SE_KERNEL_OBJECT = 6;
  DACL_SECURITY_INFORMATION = 4;
  ACL_REVISION = 2;
  PROCESS_TERMINATE_RIGHT = $0001;
  PROCESS_QUERY_LIMITED = $1000;
  SYNCHRONIZE_RIGHT = $00100000;
  SEM_FAILCRITICALERRORS = $0001;
  SEM_NOGPFAULTERRORBOX = $0002;

function SetSecurityInfo(Handle: THandle; ObjectType: DWORD; SecurityInfo: DWORD; Owner, Group: PSID;
  Dacl, Sacl: PACL): DWORD; stdcall; external 'advapi32.dll';
function ConvertStringSidToSidW(StringSid: PWideChar; var Sid: PSID): BOOL; stdcall; external 'advapi32.dll';

// Programs of the same user may see that Agneta runs, wait for it and end
// it, but not read its memory, write to it or attach a debugger. The owner
// rights entry takes away the owner's right to change this back.
procedure GuardProcess;
var
  Token: THandle;
  Info: array[0..511] of byte;
  Got: DWORD;
  User, System, OwnerRights: PSID;
  Acl: PACL;
  Size: DWORD;
begin
  User := nil;
  System := nil;
  OwnerRights := nil;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token) then
    Exit;
  try
    if not GetTokenInformation(Token, TokenUser, @Info[0], SizeOf(Info), Got) then
      Exit;
  finally
    CloseHandle(Token);
  end;
  User := PSIDAndAttributes(@Info[0])^.Sid;
  if not ConvertStringSidToSidW('S-1-5-18', System) or not ConvertStringSidToSidW('S-1-3-4', OwnerRights) then
    Exit;
  // the list, and three entries of at most 16 + 68 bytes each
  Size := 512;
  Acl := GetMem(Size);
  try
    if InitializeAcl(Acl, Size, ACL_REVISION) and
      AddAccessAllowedAce(Acl, ACL_REVISION, PROCESS_ALL_ACCESS, System) and
      AddAccessAllowedAce(Acl, ACL_REVISION, PROCESS_TERMINATE_RIGHT or PROCESS_QUERY_LIMITED or SYNCHRONIZE_RIGHT, User) and
      AddAccessAllowedAce(Acl, ACL_REVISION, PROCESS_QUERY_LIMITED or SYNCHRONIZE_RIGHT, OwnerRights) then
      SetSecurityInfo(GetCurrentProcess, SE_KERNEL_OBJECT, DACL_SECURITY_INFORMATION, nil, nil, Acl, nil);
  finally
    FreeMem(Acl);
    LocalFree(HLOCAL(System));
    LocalFree(HLOCAL(OwnerRights));
  end;
end;

// No report of a crash, which could carry a picture of the memory with it.
procedure NoCrashReports;
type
  TWerExclude = function(ExeName: PWideChar; AllUsers: BOOL): HRESULT; stdcall;
var
  Lib: HMODULE;
  Exclude: TWerExclude;
  Name: UnicodeString;
begin
  SetErrorMode(SEM_FAILCRITICALERRORS or SEM_NOGPFAULTERRORBOX);
  Lib := LoadLibraryW('wer.dll');
  if Lib = 0 then
    Exit;
  Pointer(Exclude) := GetProcAddress(Lib, 'WerAddExcludedApplication');
  if Assigned(Exclude) then
  begin
    SetLength(Name, MAX_PATH);
    SetLength(Name, GetModuleFileNameW(0, PWideChar(Name), MAX_PATH));
    Exclude(PWideChar(Name), False);
  end;
end;

procedure Harden;
begin
  GuardProcess;
  NoCrashReports;
end;
{$ENDIF}

{$IF not (DEFINED(LINUX) or DEFINED(DARWIN) or DEFINED(WINDOWS))}
procedure Harden;
begin
end;
{$ENDIF}

initialization
  WipeFreedMemory;
  Harden;

end.
