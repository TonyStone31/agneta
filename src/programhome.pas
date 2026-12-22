unit ProgramHome;

{$mode ObjFPC}{$H+}

// Where Agneta keeps its files: in folders beside the program, the same on a
// disk and on a USB stick.

//   vault/      the vault, its log, phone*.key, attachments and backups
//   settings/   the choices, the same on every computer
//   computers/  one file for each computer: where the window goes there
//   logs/       the diagnostic log

// Started from a USB stick on Linux or a Mac, the program first copies itself
// to a folder of this user on the computer and runs from there, with the
// folders still on the stick; Windows loads the whole program into memory
// itself. Pulling the stick out then cannot crash it; Agneta sees the folders
// go and ends.

interface

// The folder the program and the folders above are in, with a path delimiter.
function HomeFolder: string;
function VaultFolder: string;
function SettingsFile: string;
function LogFile: string;
// The file of this computer. Its name comes from the computer's own ID, made
// unreadable, so the stick does not tell which computers it has been in.
function ComputerFile: string;
// The program on the stick, when this one is the copy of it.
function ProgramFile: string;
function RunsFromStick: boolean;
// Where copies of attachments go for other programs, with a path delimiter:
// beside the running copy, in memory on Linux.
function OpenFilesFolder: string;
// The stick is gone.
function HomeGone: boolean;
// Holds the vault folder for this copy of Agneta while it runs. False when
// another copy holds it already.
function HoldVaultFolder: boolean;
// The top folder of the stick, with a path delimiter, when it runs from one.
function StickRoot: string;
// Ends the program now, without writing anything: for when the stick is gone.
procedure EndAtOnce;

implementation

uses
  {$IFDEF WINDOWS}Windows, Registry,{$ENDIF}
  {$IFDEF UNIX}BaseUnix, Unix,{$ENDIF}
  Classes, SysUtils, CoreProcs, VaultCrypt;

const
  HomeOption = '--home=';

var
  FHome, FProgram: string;
  FFromStick: boolean;
  FHold: TFileStream;

function HomeFolder: string;
begin
  Result := FHome;
end;

function VaultFolder: string;
begin
  Result := FHome + 'vault' + PathDelim;
end;

function SettingsFile: string;
begin
  Result := FHome + 'settings' + PathDelim + 'settings.xml';
end;

function LogFile: string;
begin
  Result := FHome + 'logs' + PathDelim + 'diagnostic.log';
end;

function ProgramFile: string;
begin
  Result := FProgram;
end;

function RunsFromStick: boolean;
begin
  Result := FFromStick;
end;

function HomeGone: boolean;
begin
  Result := FFromStick and not DirectoryExists(VaultFolder);
end;

function StickRoot: string;
{$IF DEFINED(LINUX)}
var
  L, Parts: TStringList;
  Line, Point: string;
begin
  Result := '';
  if not FFromStick then
    Exit;
  L := TStringList.Create;
  Parts := TStringList.Create;
  try
    try
      L.LoadFromFile('/proc/self/mountinfo');
    except
      Exit;
    end;
    Parts.Delimiter := ' ';
    Parts.StrictDelimiter := True;
    for Line in L do
    begin
      Parts.DelimitedText := Line;
      if Parts.Count < 5 then
        Continue;
      Point := IncludeTrailingPathDelimiter(StringReplace(Parts[4], '\040', ' ', [rfReplaceAll]));
      if (Copy(FHome, 1, Length(Point)) = Point) and (Length(Point) > Length(Result)) then
        Result := Point;
    end;
  finally
    Parts.Free;
    L.Free;
  end;
end;
{$ELSEIF DEFINED(DARWIN)}
var
  Rest: string;
begin
  Result := '';
  if not FFromStick or (Copy(FHome, 1, 9) <> '/Volumes/') then
    Exit;
  Rest := Copy(FHome, 10, MaxInt);
  Result := '/Volumes/' + Copy(Rest, 1, Pos('/', Rest));
end;
{$ELSE}
begin
  Result := '';
  if FFromStick then
    Result := IncludeTrailingPathDelimiter(ExtractFileDrive(FHome));
end;
{$ENDIF}

procedure EndAtOnce;
begin
  {$IFDEF WINDOWS}
  TerminateProcess(GetCurrentProcess, 0);
{$ELSE}
  fpExit(0);
{$ENDIF}
end;

{$IFDEF DARWIN}
function gethostuuid(id: PByte; wait: Pointer): longint; cdecl; external 'c';
{$ENDIF}

function HoldVaultFolder: boolean;
begin
  if FHold = nil then
  try
    ForceDirectories(VaultFolder);
    FHold := TFileStream.Create(VaultFolder + 'in-use.lock', fmCreate or fmShareExclusive);
  except
    FHold := nil;
  end;
  Result := FHold <> nil;
end;

function ComputerID: string;
{$IF DEFINED(WINDOWS)}
var
  R: TRegistry;
begin
  Result := '';
  R := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  try
    R.RootKey := HKEY_LOCAL_MACHINE;
    if R.OpenKeyReadOnly('SOFTWARE\Microsoft\Cryptography') then
      Result := R.ReadString('MachineGuid');
  finally
    R.Free;
  end;
end;
{$ELSEIF DEFINED(DARWIN)}
var
  ID: array[0..15] of byte;
  Wait: array[0..1] of PtrInt;
  I: integer;
begin
  Result := '';
  Wait[0] := 1;
  Wait[1] := 0;
  if gethostuuid(@ID[0], @Wait[0]) = 0 then
    for I := 0 to 15 do
      Result := Result + IntToHex(ID[I], 2);
end;
{$ELSE}
var
  L: TStringList;
  Name: string;
begin
  Result := '';
  for Name in ['/etc/machine-id', '/var/lib/dbus/machine-id'] do
    if (Result = '') and FileExists(Name) then
    begin
      L := TStringList.Create;
      try
        try
          L.LoadFromFile(Name);
          if L.Count > 0 then
            Result := Trim(L[0]);
        except
          Result := '';
        end;
      finally
        L.Free;
      end;
    end;
end;
{$ENDIF}

function ComputerFile: string;
var
  ID: string;
begin
  ID := ComputerID;
  if ID = '' then
    ID := GetEnvironmentVariable({$IFDEF WINDOWS}'COMPUTERNAME'{$ELSE}'HOSTNAME'{$ENDIF});
  Result := FHome + 'computers' + PathDelim + Copy(Sha256Hex(BytesOf('Agneta computer ' + ID)), 1, 16) + '.ini';
end;

// --- the program on a stick ------------------------------------------------

{$IF DEFINED(LINUX)}
function OnStick(const Path: string): boolean;
var
  S: Stat;
  Major, Minor: QWord;
  Link: string;
begin
  Result := False;
  if fpStat(Path, S) <> 0 then
    Exit;
  Major := ((S.st_dev shr 8) and $FFF) or ((S.st_dev shr 32) and not QWord($FFF));
  Minor := (S.st_dev and $FF) or ((S.st_dev shr 12) and not QWord($FF));
  Link := fpReadLink('/sys/dev/block/' + IntToStr(Major) + ':' + IntToStr(Minor));
  Result := Pos('/usb', Link) > 0;
end;
{$ELSEIF DEFINED(DARWIN)}
function OnStick(const Path: string): boolean;
begin
  Result := Copy(Path, 1, Length('/Volumes/')) = '/Volumes/';
end;
{$ELSEIF DEFINED(WINDOWS)}
type
  TStoragePropertyQuery = record
    PropertyId, QueryType: DWORD;
    Extra: array[0..0] of byte;
  end;
  TStorageDescriptor = record
    Version, Size: DWORD;
    DeviceType, DeviceTypeModifier, RemovableMedia, CommandQueueing: byte;
    VendorIdOffset, ProductIdOffset, ProductRevisionOffset, SerialNumberOffset: DWORD;
    BusType: DWORD;
    Rest: array[0..511] of byte;
  end;

const
  IOCTL_STORAGE_QUERY_PROPERTY = $2D1400;
  BusTypeUsb = 7;

function OnStick(const Path: string): boolean;
var
  Root: string;
  H: THandle;
  Query: TStoragePropertyQuery;
  Info: TStorageDescriptor;
  Got: DWORD;
begin
  Result := False;
  Root := ExtractFileDrive(Path);
  if (Length(Root) <> 2) or (Root[2] <> ':') then
    Exit;
  if GetDriveTypeW(PWideChar(WideString(Root + '\'))) = DRIVE_REMOVABLE then
    Exit(True);
  // a disk in a USB case counts as fixed
  H := CreateFileW(PWideChar(WideString('\\.\' + Root)), 0, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
  if H = INVALID_HANDLE_VALUE then
    Exit;
  try
    FillChar(Query, SizeOf(Query), 0);
    FillChar(Info, SizeOf(Info), 0);
    if DeviceIoControl(H, IOCTL_STORAGE_QUERY_PROPERTY, @Query, SizeOf(Query), @Info, SizeOf(Info), Got, nil) then
      Result := Info.BusType = BusTypeUsb;
  finally
    CloseHandle(H);
  end;
end;
{$ELSE}

function OnStick(const Path: string): boolean;
begin
  Result := False;
end;
{$ENDIF}

{$IFDEF WINDOWS}
function OpenFilesFolder: string;
begin
  Result := GetTempDir(False) + 'agneta-open' + PathDelim;
end;
{$ENDIF}

{$IFNDEF WINDOWS}
// What gets copied: the program file, or on a Mac its whole bundle.
function CopiedPart(const Original: string): string;
{$IFDEF DARWIN}
var
  At: integer;
begin
  At := Pos('.app/Contents/MacOS/', Original);
  if At > 0 then
    Result := Copy(Original, 1, At + 3)
  else
    Result := Original;
end;
  {$ELSE}
begin
  Result := Original;
end;
{$ENDIF}

function RunFolder: string;
begin
  {$IF DEFINED(LINUX)}
  // a folder in memory that only this user can read, where there is one
  Result := GetEnvironmentVariable('XDG_RUNTIME_DIR');
  if (Result = '') or not DirectoryExists(Result) then
    Result := GetTempDir(False) + 'agneta-' + IntToStr(fpGetUID);
  Result := IncludeTrailingPathDelimiter(Result) + 'agneta-run' + PathDelim;
  {$ELSE}
  Result := GetTempDir(False) + 'agneta-run' + PathDelim;
  {$ENDIF}
end;

function OpenFilesFolder: string;
begin
  Result := ExtractFilePath(ExcludeTrailingPathDelimiter(RunFolder)) + 'agneta-open' + PathDelim;
end;

function RunCopyOf(const Original: string): string;
begin
  Result := RunFolder + Copy(Original, Length(CopiedPart(Original)) - Length(ExtractFileName(CopiedPart(Original))) + 1, MaxInt);
end;

function SameFile(const A, B: string): boolean;
var
  SA, SB: TRawByteSearchRec;
begin
  Result := (FindFirst(A, faAnyFile, SA) = 0) and (FindFirst(B, faAnyFile, SB) = 0) and (SA.Size = SB.Size) and (SA.TimeStamp = SB.TimeStamp);
  FindClose(SA);
  FindClose(SB);
end;

procedure CopyOne(const Source, Target: string);
var
  InS, OutS: TFileStream;
  Fresh, Old: string;
begin
  ForceDirectories(ExtractFilePath(Target));
  Fresh := Target + '.' + Copy(RandomID, 1, 8) + '.new';
  InS := TFileStream.Create(Source, fmOpenRead or fmShareDenyNone);
  try
    OutS := TFileStream.Create(Fresh, fmCreate);
    try
      OutS.CopyFrom(InS, 0);
    finally
      OutS.Free;
    end;
  finally
    InS.Free;
  end;
  FileSetDate(Fresh, FileAge(Source));
  {$IFDEF UNIX}
  fpChmod(Fresh, &700);
  {$ENDIF}
  // a copy that runs cannot be written over, but it can be renamed
  if FileExists(Target) then
  begin
    Old := Target + '.' + Copy(RandomID, 1, 8) + '.old';
    if not RenameFile(Target, Old) then
      raise EInOutError.Create('The copy in use could not be replaced.');
    SysUtils.DeleteFile(Old);
  end;
  if not RenameFile(Fresh, Target) then
    raise EInOutError.Create('The copy could not be put in place.');
end;

procedure CopyTree(const Source, Target: string);
var
  S: TRawByteSearchRec;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Source) + AllFilesMask, faAnyFile, S) = 0 then
  try
    repeat
      if (S.Name = '.') or (S.Name = '..') then
        Continue;
      if (S.Attr and faDirectory) <> 0 then
        CopyTree(IncludeTrailingPathDelimiter(Source) + S.Name, IncludeTrailingPathDelimiter(Target) + S.Name)
      else if not SameFile(IncludeTrailingPathDelimiter(Source) + S.Name, IncludeTrailingPathDelimiter(Target) + S.Name) then
        CopyOne(IncludeTrailingPathDelimiter(Source) + S.Name, IncludeTrailingPathDelimiter(Target) + S.Name);
    until FindNext(S) <> 0;
  finally
    FindClose(S);
  end;
end;

// Runs the copy with the same options and the home on the stick, in this same
// process. Returns only when that could not be done; the program then runs
// from the stick itself.
procedure RunFromCopy(const Original: string);
var
  Copied: string;
  I: integer;
  Args: array of PChar;
  Kept: array of string;
begin
  Copied := RunCopyOf(Original);
  try
    ForceDirectories(RunFolder);
    fpChmod(RunFolder, &700);
    if DirectoryExists(CopiedPart(Original)) then
      CopyTree(CopiedPart(Original), RunFolder + ExtractFileName(CopiedPart(Original)))
    else if not SameFile(Original, Copied) then
      CopyOne(Original, Copied);
  except
    Exit;
  end;
  SetLength(Kept, ParamCount + 2);
  Kept[0] := Copied;
  for I := 1 to ParamCount do
    Kept[I] := ParamStr(I);
  Kept[ParamCount + 1] := HomeOption + FHome;
  SetLength(Args, Length(Kept) + 1);
  for I := 0 to High(Kept) do
    Args[I] := PChar(Kept[I]);
  Args[Length(Kept)] := nil;
  fpExecv(PChar(Copied), PPChar(@Args[0]));
end;
{$ENDIF}

procedure FindHome;
var
  I{$IFDEF DARWIN}, At{$ENDIF}: integer;
  Given: string;
begin
  FProgram := ExpandFileName(ParamStr(0));
  FHome := DataFolderOf(FProgram);
  Given := '';
  for I := 1 to ParamCount do
    if Copy(ParamStr(I), 1, Length(HomeOption)) = HomeOption then
      Given := Copy(ParamStr(I), Length(HomeOption) + 1, MaxInt);
  if Given <> '' then
  begin
    // the copy: the program it stands for is the one on the stick
    FHome := IncludeTrailingPathDelimiter(Given);
    FFromStick := True;
    {$IFDEF DARWIN}
    At := Pos('.app/Contents/MacOS/', FProgram);
    if At > 0 then
      FProgram := FHome + ExtractFileName(Copy(FProgram, 1, At + 3)) + Copy(FProgram, At + 4, MaxInt)
    else
    {$ENDIF}
    FProgram := FHome + ExtractFileName(FProgram);
    Exit;
  end;
  if OnStick(FHome) then
  begin
    FFromStick := True;
    // Windows does it itself, for a program marked so (see agneta.lpr)
    {$IFNDEF WINDOWS}
    RunFromCopy(FProgram);
    {$ENDIF}
  end;
end;

initialization
  FindHome;

finalization
  FHold.Free;

end.
