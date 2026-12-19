unit LastPassImport;

{$mode ObjFPC}{$H+}

// Reads a LastPass CSV export into vault entries, and checks a saved vault
// against the export field by field.

interface

uses
  Classes, SysUtils, CsvText, VaultStore;

type

  { TLastPassImport }

  TLastPassImport = class
  private
    FHeader: array of string;
    FRows: TCsvRows;         // without the header
    FIDs: array of string;   // the entry made from each row
    FWarnings: TStringList;
    FDecodeEntities: boolean;
    FTurned: integer;
    function Value(Row: integer; const Column: string): string;
    function Clean(const S: string): string;
    procedure CheckRows;
  public
    constructor Create;
    destructor Destroy; override;
    // Both raise ECsvError when the file is not a LastPass export.
    procedure ReadFile(const FileName: string);
    procedure ReadText(const Source: string);
    function Count: integer;
    function NoteCount: integer;
    // Some export routes write & as &amp; and < as &lt;. True when the file
    // has such text; DecodeEntities turns it back.
    function HasEntities: boolean;
    property DecodeEntities: boolean read FDecodeEntities write FDecodeEntities;
    // A new entry from a row, owned by the caller.
    function MakeEntry(Row: integer): TVaultEntry;
    // Adds every row to Vault and returns how many. A note that is a bank card
    // or an address goes in as a card or a person. With SkipKnown, a row the
    // vault already holds in full is left out.
    function AddTo(Vault: TVault; SkipKnown: boolean): integer;
    // How many notes AddTo made cards and people of.
    property Turned: integer read FTurned;
    // Compares Vault, normally read back from disk, with the export. The list
    // has a line for each difference, so empty means nothing was lost.
    procedure Compare(Vault: TVault; Differences: TStrings);
    // Rows that were odd and deserve a look.
    property Warnings: TStringList read FWarnings;
  end;

const
  // LastPass puts this in the URL of a note
  SecureNoteURL = 'http://sn';

implementation

uses
  StrUtils, VaultCrypt, LastPassNotes;

const
  Columns: array[TCommonField] of string =
    ('name', 'url', 'username', 'password', 'totp', 'extra', 'grouping');
  Entities: array[0..5, 0..1] of string = (('&lt;', '<'), ('&gt;', '>'),
    ('&quot;', '"'), ('&#39;', ''''), ('&#039;', ''''), ('&amp;', '&'));

  { TLastPassImport }

constructor TLastPassImport.Create;
begin
  inherited Create;
  FWarnings := TStringList.Create;
end;

destructor TLastPassImport.Destroy;
begin
  FWarnings.Free;
  inherited Destroy;
end;

procedure TLastPassImport.ReadFile(const FileName: string);
begin
  ReadText(BytesToText(ReadFileBytes(FileName)));
end;

procedure TLastPassImport.ReadText(const Source: string);
var
  Field: TCommonField;
  I: integer;
begin
  FWarnings.Clear;
  FRows := ParseCsv(CsvToUtf8(Source));
  if Length(FRows) = 0 then
    raise ECsvError.Create('The file is empty.');
  SetLength(FHeader, Length(FRows[0].Fields));
  for I := 0 to High(FHeader) do
    FHeader[I] := LowerCase(Trim(FRows[0].Fields[I].Text));
  Delete(FRows, 0, 1);
  for Field in TCommonField do
  begin
    if Field = efTOTP then
      Continue;   // older exports have none
    if not MatchStr(Columns[Field], FHeader) then
      raise ECsvError.CreateFmt('This is not a LastPass export: it has no "%s" column.', [Columns[Field]]);
  end;
  SetLength(FIDs, 0);
  SetLength(FIDs, Length(FRows));
  CheckRows;
end;

procedure TLastPassImport.CheckRows;
var
  R, I: integer;
begin
  for R := 0 to High(FRows) do
  begin
    if Length(FRows[R].Fields) <> Length(FHeader) then
      FWarnings.Add(Format('Line %d: %d fields where the header has %d.', [FRows[R].Line, Length(FRows[R].Fields), Length(FHeader)]));
    for I := 0 to High(FRows[R].Fields) do
      if not FieldIsClear(FRows[R].Fields[I]) then
        FWarnings.Add(Format('Line %d: field %d has unusual quotes.', [FRows[R].Line, I + 1]));
  end;
end;

function TLastPassImport.Count: integer;
begin
  Result := Length(FRows);
end;

function TLastPassImport.NoteCount: integer;
var
  I: integer;
begin
  Result := 0;
  for I := 0 to High(FRows) do
    if Value(I, 'url') = SecureNoteURL then
      Inc(Result);
end;

function TLastPassImport.HasEntities: boolean;
var
  R, I, E: integer;
begin
  for R := 0 to High(FRows) do
    for I := 0 to High(FRows[R].Fields) do
      for E := 0 to High(Entities) do
        if Pos(Entities[E, 0], FRows[R].Fields[I].Text) > 0 then
          Exit(True);
  Result := False;
end;

function TLastPassImport.Clean(const S: string): string;
var
  E: integer;
begin
  Result := S;
  if FDecodeEntities then
    for E := 0 to High(Entities) do   // &amp; last, or &amp;lt; would turn twice
      Result := StringReplace(Result, Entities[E, 0], Entities[E, 1], [rfReplaceAll]);
end;

function TLastPassImport.Value(Row: integer; const Column: string): string;
var
  I: integer;
begin
  for I := 0 to High(FHeader) do
    if (FHeader[I] = Column) and (I <= High(FRows[Row].Fields)) then
      Exit(Clean(FRows[Row].Fields[I].Text));
  Result := '';
end;

function TLastPassImport.MakeEntry(Row: integer): TVaultEntry;
var
  Field: TCommonField;
  I: integer;
  Fav, Column, Text: string;

  procedure Keep(const AName, AValue: string);
  begin
    SetLength(Result.Extra, Length(Result.Extra) + 1);
    Result.Extra[High(Result.Extra)].Name := AName;
    Result.Extra[High(Result.Extra)].Value := AValue;
  end;

begin
  Result := TVaultEntry.Create;
  for Field in TCommonField do
    Result.Fill(Field, Value(Row, Columns[Field]));
  if Result[efURL] = SecureNoteURL then
  begin
    Result.Kind := ekNote;
    Result.Fill(efURL, '');
  end;
  Fav := Value(Row, 'fav');
  Result.Favorite := Fav = '1';
  if (Fav <> '') and (Fav <> '0') and (Fav <> '1') then
    Keep('fav', Fav);
  // whatever has no field of its own is kept beside the entry
  for I := 0 to High(FRows[Row].Fields) do
  begin
    Text := Clean(FRows[Row].Fields[I].Text);
    if I <= High(FHeader) then
      Column := FHeader[I]
    else
      Column := 'column ' + IntToStr(I + 1);
    if (Text <> '') and (Column <> 'fav') and not MatchStr(Column, Columns) then
      Keep(Column, Text);
  end;
end;

function SameEntry(A, B: TVaultEntry): boolean;
var
  Field: TCommonField;
  I: integer;
begin
  Result := (A.Kind = B.Kind) and (A.Favorite = B.Favorite) and (Length(A.Extra) = Length(B.Extra));
  for Field in TCommonField do
    Result := Result and (A[Field] = B[Field]);
  if Result then
    for I := 0 to High(A.Extra) do
      Result := Result and (A.Extra[I].Name = B.Extra[I].Name) and (A.Extra[I].Value = B.Extra[I].Value);
end;

// Got may be the card or person that was made of the note in the export.
function IsFrom(Wanted, Got: TVaultEntry): boolean;
var
  Made: TVaultEntry;
  Field: TEntryField;
begin
  if not (Got.Kind in [ekCard, ekPerson]) or (Wanted.Kind <> ekNote) then
    Exit(SameEntry(Wanted, Got));
  Made := EntryFromNote(Wanted);
  if Made = nil then
    Exit(False);
  Result := SameEntry(Made, Got);
  for Field in TEntryField do
    Result := Result and (Made[Field] = Got[Field]);
  Made.Free;
end;

function TLastPassImport.AddTo(Vault: TVault; SkipKnown: boolean): integer;
var
  R, I, Before: integer;
  E, Made: TVaultEntry;
  Taken: array of boolean;
begin
  Result := 0;
  FTurned := 0;
  Before := Vault.Entries.Count;
  // each entry of the vault stands for one row, so twins in the export stay twins
  Taken := nil;
  SetLength(Taken, Before);
  for R := 0 to High(FRows) do
  begin
    E := MakeEntry(R);
    FIDs[R] := E.ID;
    if SkipKnown then
      for I := 0 to Before - 1 do
        if not Taken[I] and (Vault.Entries[I].Deleted = '') and IsFrom(E, Vault.Entries[I]) then
        begin
          Taken[I] := True;
          FIDs[R] := Vault.Entries[I].ID;
          Break;
        end;
    if FIDs[R] <> E.ID then
      E.Free
    else
    begin
      // LastPass exports its cards and addresses as notes
      Made := nil;
      if E.Kind = ekNote then
        Made := EntryFromNote(E);
      if Made <> nil then
      begin
        E.Free;
        E := Made;
        FIDs[R] := E.ID;
        Inc(FTurned);
      end;
      Vault.Add(E);
      Inc(Result);
    end;
  end;
end;

procedure TLastPassImport.Compare(Vault: TVault; Differences: TStrings);
var
  R: integer;
  Wanted, Got: TVaultEntry;
begin
  for R := 0 to High(FRows) do
  begin
    Got := Vault.Find(FIDs[R]);
    if Got = nil then
    begin
      Differences.Add(Format('Line %d is not in the vault.', [FRows[R].Line]));
      Continue;
    end;
    Wanted := MakeEntry(R);
    try
      if not IsFrom(Wanted, Got) then
        Differences.Add(Format('Line %d (%s) differs from the export.', [FRows[R].Line, Got[efName]]));
    finally
      Wanted.Free;
    end;
  end;
end;

end.
