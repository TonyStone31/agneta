{ Included by fidokeys.pas: the reports of a security key on Linux, through
  hidraw. The system gives the device of a key to whoever sits at the screen. }

const
  DevicesAt = '/sys/class/hidraw/';
  FidoUsagePage = $F1D0;

type

  { THidrawLine }

  THidrawLine = class(THidLine)
  private
    FHandle: cint;
  protected
    procedure WriteReport(const Report: TBytes); override;
    function ReadReport(out Report: TBytes; Milliseconds: integer): boolean; override;
  public
    constructor Create(const Device: string);
    destructor Destroy; override;
  end;

constructor THidrawLine.Create(const Device: string);
begin
  inherited Create;
  FHandle := fpOpen(Device, O_RDWR);
  if FHandle < 0 then
    raise EFidoKey.CreateFmt('Agneta cannot open the security key (error %d).', [fpGetErrno]);
end;

destructor THidrawLine.Destroy;
begin
  if FHandle >= 0 then
    fpClose(FHandle);
  inherited Destroy;
end;

procedure THidrawLine.WriteReport(const Report: TBytes);
var
  Numbered: TBytes;
begin
  // the number of the report goes ahead, and a key has only report 0
  Numbered := Concat(TBytes.Create(0), Report);
  if fpWrite(FHandle, Numbered[0], Length(Numbered)) <> Length(Numbered) then
    raise EFidoKey.CreateFmt('The security key takes nothing (error %d). Is it still in?', [fpGetErrno]);
end;

function THidrawLine.ReadReport(out Report: TBytes; Milliseconds: integer): boolean;
var
  Wait: tpollfd;
  Count: TSsize;
begin
  Report := nil;
  Wait.fd := FHandle;
  Wait.events := POLLIN;
  Wait.revents := 0;
  Result := fpPoll(@Wait, 1, Milliseconds) > 0;
  if not Result then
    Exit;
  SetLength(Report, ReportSize);
  Count := fpRead(FHandle, Report[0], ReportSize);
  if Count <= 0 then
    raise EFidoKey.Create('The security key is gone.');
  SetLength(Report, Count);
end;

// True when the first thing a HID device says about itself is that it is a
// FIDO key.
function IsFidoKey(const Descriptor: TBytes): boolean;
var
  At, Size, I: integer;
  Value: longword;
begin
  Result := False;
  At := 0;
  // short items: two bits for the size, then the kind; a collection (A0)
  // ends what is said about the device as a whole
  while (At < Length(Descriptor)) and (Descriptor[At] and $FC <> $A0) and (Descriptor[At] <> $FE) do
  begin
    Size := Descriptor[At] and 3;
    if Size = 3 then
      Size := 4;
    if At + Size >= Length(Descriptor) then
      Exit;
    Value := 0;
    for I := Size downto 1 do
      Value := Value shl 8 or Descriptor[At + I];
    // 04 is the usage page
    if (Descriptor[At] and $FC = $04) and (Value = FidoUsagePage) then
      Exit(True);
    Inc(At, 1 + Size);
  end;
end;

function ReadDescriptor(const FileName: string): TBytes;
var
  Handle: cint;
  Count: TSsize;
begin
  Result := nil;
  Handle := fpOpen(FileName, O_RDONLY);
  if Handle < 0 then
    Exit;
  SetLength(Result, 4096);
  Count := fpRead(Handle, Result[0], Length(Result));
  fpClose(Handle);
  SetLength(Result, Max(0, Count));
end;

function FidoKeysHere: TStringArray;
var
  Found: TSearchRec;
begin
  Result := nil;
  if FindFirst(DevicesAt + 'hidraw*', faAnyFile, Found) = 0 then
  try
    repeat
      if IsFidoKey(ReadDescriptor(DevicesAt + Found.Name + '/device/report_descriptor')) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := '/dev/' + Found.Name;
      end;
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

function OpenFidoKey(const Name: string): TFidoLine;
begin
  Result := THidrawLine.Create(Name);
end;
