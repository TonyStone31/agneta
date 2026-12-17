unit VaultLog;

{$mode ObjFPC}{$H+}

// What Agneta did, with the time. It names entries and never their values,
// and lies sealed beside the vault with a key that comes from the vault's. In
// the vault itself each call to the phone would change the vault, and that
// would be a reason for the next call.

interface

uses
  Classes, SysUtils;

type

  { TVaultLog }

  TVaultLog = class
  private
    FFileName: string;
    FKey: TBytes;
    FLines: TStringList;
    procedure Write;
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    // Reads the file, and puts what was noted while it was closed behind it.
    // Opened already, it goes on with a new key of the vault.
    procedure Open(const DataKey: TBytes);
    procedure Close;
    procedure Add(const Text: string);
    // As HTML, a heading for each day, the newest first.
    function Page: string;
    // yyyy-mm-dd hh:nn:ss and the text, the oldest first.
    property Lines: TStringList read FLines;
  end;

implementation

uses
  StrUtils, VaultCrypt;

const
  MostLines = 1000;
  SealName = 'log';
  DaySize = 10;

constructor TVaultLog.Create(const AFileName: string);
begin
  FFileName := AFileName;
  FLines := TStringList.Create;
end;

destructor TVaultLog.Destroy;
begin
  Close;
  FLines.Free;
  inherited Destroy;
end;

procedure TVaultLog.Open(const DataKey: TBytes);
var
  Earlier: TStringList;
  WasOpen: boolean;
begin
  WasOpen := FKey <> nil;
  FKey := HexToBytes(Sha256Hex(Concat(BytesOf('Agneta log'), DataKey)));
  if not WasOpen and FileExists(FFileName) then
  begin
    Earlier := TStringList.Create;
    try
      try
        Earlier.Text := BytesToText(OpenBlob(ReadFileBytes(FFileName), FKey, SealName));
      except
        // from before the vault was put back from a backup, for one
        RenameFile(FFileName, FFileName + '.old');
        Add('The earlier log does not belong to this vault. It was put aside.');
      end;
      Earlier.AddStrings(FLines);
      FLines.Assign(Earlier);
    finally
      Earlier.Free;
    end;
  end;
  Write;
end;

procedure TVaultLog.Close;
begin
  if FKey <> nil then
    FillChar(FKey[0], Length(FKey), 0);
  FKey := nil;
  FLines.Clear;
end;

procedure TVaultLog.Add(const Text: string);
begin
  FLines.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss ', Now) + StringReplace(AdjustLineBreaks(Text, tlbsLF), #10, ' ', [rfReplaceAll]));
  while FLines.Count > MostLines do
    FLines.Delete(0);
  if FKey <> nil then
    Write;
end;

// Nothing else stops when the log cannot be written.
procedure TVaultLog.Write;
begin
  try
    WriteFileSafely(FFileName, SealBlob(BytesOf(FLines.Text), FKey, SealName));
  except
    on Exception do ;
  end;
end;

function TVaultLog.Page: string;
var
  I: integer;
  Day: string;
begin
  Result := '';
  Day := '';
  for I := FLines.Count - 1 downto 0 do
  begin
    if Copy(FLines[I], 1, DaySize) <> Day then
    begin
      Day := Copy(FLines[I], 1, DaySize);
      Result := Result + '<h3>' + Day + '</h3>';
    end;
    Result := Result + '<p><b>' + Copy(FLines[I], DaySize + 2, 8) + '</b> ' + StringsReplace(Copy(FLines[I], DaySize + 11, MaxInt),
      ['&', '<', '>'], ['&amp;', '&lt;', '&gt;'], [rfReplaceAll]) + '</p>';
  end;
end;

end.
