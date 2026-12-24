unit VaultExport;

{$mode ObjFPC}{$H+}

// Writes everything in the vault for other programs: a CSV file with the
// columns of LastPass, or the unencrypted JSON of Bitwarden. Both are plain
// text. What was written is read again and compared entry by entry.

interface

uses
  Classes, SysUtils, VaultStore;

type
  TExportFormat = (xfCsv, xfBitwarden);

  { TVaultExport }

  TVaultExport = class
  private
    FVault: TVault;
    FFormat: TExportFormat;
    FFolder: string;
    FFiles: TStringList;
    FProblems: TStringList;
    function Csv: string;
    function Json: string;
    procedure CheckCsv(const Source: string);
    procedure CheckJson(const Source: string);
    procedure WriteFiles(const FileName: string);
    procedure RemoveFiles;
  public
    constructor Create(AVault: TVault; AFormat: TExportFormat);
    destructor Destroy; override;
    function Text: string;
    // Raises EVaultError when Source does not hold every entry as it is.
    procedure Check(const Source: string);
    // What this format has no place for, one text each.
    procedure LeftOut(Lines: TStrings);
    function AttachmentCount: integer;
    // Replaces FileName. With Attachments, they go into a new folder beside
    // it. On any failure nothing new is left, and FileName is as it was.
    procedure Save(const FileName: string; Attachments: boolean);
    // After Save: where the attachments are, or '', and their names there.
    property Folder: string read FFolder;
    property Files: TStringList read FFiles;
    // Attachments that could not be opened.
    property Problems: TStringList read FProblems;
  end;

const
  ExportExtension: array[TExportFormat] of string = ('.csv', '.json');

// A name for a file that is no path and no hidden file, at most 180 bytes.
function PlainFileName(const Name: string): string;

implementation

uses
  {$IFDEF UNIX} BaseUnix, {$ENDIF}
  StrUtils, LazUTF8, fpjson, jsonparser, jsonscanner, CsvText, LastPassImport, LastPassNotes, PayCards, VaultCrypt;

const
  CsvHeader = 'url,username,password,totp,extra,name,grouping,fav';
  // from Bitwarden's documentation
  TypeLogin = 1;
  TypeNote = 2;
  TypeCard = 3;
  TypeIdentity = 4;
  FieldText = 0;
  FieldHidden = 1;
  // Bitwarden's importer takes no more
  BitwardenPasswords = 5;
  // its limit is 10000 characters once encrypted
  BitwardenNotes = 7400;
  NameBytes = 180;

function Shorter(const S: string; Bytes: integer): string;
begin
  Result := S;
  if Length(Result) <= Bytes then
    Exit;
  // not in the middle of a character
  while (Bytes > 0) and (Ord(Result[Bytes + 1]) and $C0 = $80) do
    Dec(Bytes);
  SetLength(Result, Bytes);
end;

function PlainFileName(const Name: string): string;
var
  I: integer;
  Ext: string;
begin
  Result := Name;
  for I := 1 to Length(Result) do
    if Result[I] in [#0..#31, #127, '/', '\', ':', '*', '?', '"', '<', '>', '|'] then
      Result[I] := '_';
  Result := TrimLeftSet(Result, ['.', ' ']);
  Ext := Shorter(ExtractFileExt(Result), 20);
  Result := Shorter(ChangeFileExt(Result, ''), NameBytes - Length(Ext)) + Ext;
  Result := TrimRightSet(Result, ['.', ' ']);
  if Result = '' then
    Result := 'No name';
end;

// The ID of an entry the way Bitwarden writes one.
function DashedID(const ID: string): string;
begin
  Result := Copy(ID, 1, 8) + '-' + Copy(ID, 9, 4) + '-' + Copy(ID, 13, 4) + '-' + Copy(ID, 17, 4) + '-' + Copy(ID, 21, MaxInt);
end;

// LastPass puts \ between a folder and the one in it, Bitwarden /.
function BitwardenFolder(const Group: string): string;
begin
  Result := StringReplace(Group, '\', '/', [rfReplaceAll]);
end;

// What Bitwarden's item has no place for, so it goes into fields of its own.
function OtherFields(Entry: TVaultEntry): TJSONArray;

  procedure Add(const AName, AValue: string; AKind: integer);
  begin
    if AValue <> '' then
      OtherFields.Add(TJSONObject.Create(['name', AName, 'value', AValue, 'type', AKind]));
  end;

var
  Extra: TExtraValue;
begin
  Result := TJSONArray.Create;
  if Entry.Kind <> ekLogin then
  begin
    Add('url', Entry[efURL], FieldText);
    Add('username', Entry[efUsername], FieldText);
    Add('password', Entry[efPassword], FieldHidden);
    Add('totp', Entry[efTOTP], FieldHidden);
  end;
  Add('PIN', Entry[efPin], FieldHidden);
  Add('Birthday', Entry[efBirthday], FieldText);
  for Extra in Entry.Extra do
    Add(Extra.Name, Extra.Value, FieldText);
end;

// What Bitwarden has under "card" or "identity".
function OwnFields(Entry: TVaultEntry): TJSONObject;

  procedure Add(const AName, AValue: string);
  begin
    if AValue = '' then
      OwnFields.Add(AName, TJSONNull.Create)
    else
      OwnFields.Add(AName, AValue);
  end;

var
  Brand: string;
  Year, Month: integer;
begin
  Result := TJSONObject.Create;
  if Entry.Kind = ekCard then
  begin
    Brand := CardBrand(CardDigits(Entry[efCardNumber]));
    // its own word for it
    if Brand = 'American Express' then
      Brand := 'Amex';
    Add('cardholderName', Entry[efHolder]);
    Add('brand', Brand);
    Add('number', Entry[efCardNumber]);
    if ReadExpiry(Entry[efExpiry], Year, Month) then
    begin
      Add('expMonth', IntToStr(Month));
      Add('expYear', IntToStr(Year));
    end
    else
    begin
      Add('expMonth', '');
      Add('expYear', '');
    end;
    Add('code', Entry[efCardCode]);
  end
  else
  begin
    Add('title', '');
    Add('firstName', Entry[efFirstName]);
    Add('middleName', Entry[efMiddleName]);
    Add('lastName', Entry[efLastName]);
    Add('address1', Entry[efStreet]);
    Add('address2', Entry[efStreet2]);
    Add('address3', '');
    Add('city', Entry[efCity]);
    Add('state', Entry[efRegion]);
    Add('postalCode', Entry[efPostCode]);
    Add('country', Entry[efCountry]);
    Add('company', Entry[efCompany]);
    Add('email', Entry[efEmail]);
    Add('phone', Entry[efPhone]);
    Add('ssn', '');
    Add('username', '');
    Add('passportNumber', '');
    Add('licenseNumber', '');
  end;
end;

{ TVaultExport }

constructor TVaultExport.Create(AVault: TVault; AFormat: TExportFormat);
begin
  inherited Create;
  FVault := AVault;
  FFormat := AFormat;
  FFiles := TStringList.Create;
  FProblems := TStringList.Create;
end;

destructor TVaultExport.Destroy;
begin
  FFiles.Free;
  FProblems.Free;
  inherited Destroy;
end;

function TVaultExport.Text: string;
begin
  if FFormat = xfCsv then
    Result := Csv
  else
    Result := Json;
end;

procedure TVaultExport.Check(const Source: string);
begin
  if FFormat = xfCsv then
    CheckCsv(Source)
  else
    CheckJson(Source);
end;

function TVaultExport.Csv: string;
var
  Entry: TVaultEntry;
  Lines: TStringList;
  Address: string;
begin
  Lines := TStringList.Create;
  try
    Lines.LineBreak := #10;
    Lines.Add(CsvHeader);
    for Entry in FVault.Entries do
    begin
      if Entry.Deleted <> '' then
        Continue;
      Address := Entry[efURL];
      if Entry.Kind <> ekLogin then
        Address := SecureNoteURL;
      // always in quotes, so nothing depends on guessing
      Lines.Add(QuoteCsv(Address) + ',' + QuoteCsv(Entry[efUsername]) + ',' + QuoteCsv(Entry[efPassword]) + ',' + QuoteCsv(Entry[efTOTP]) +
        ',' + QuoteCsv(NoteFromEntry(Entry)) + ',' + QuoteCsv(Entry[efName]) + ',' + QuoteCsv(Entry[efGroup]) + ',' + IntToStr(Ord(Entry.Favorite)));
    end;
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

// Read by the import, as that is how it would come back. A card or a person is
// a note there, with a line for each field.
procedure TVaultExport.CheckCsv(const Source: string);
var
  Import: TLastPassImport;
  Entry, Got: TVaultEntry;
  Field: TCommonField;
  Row: integer;
  Same: boolean;
begin
  Import := TLastPassImport.Create;
  try
    Import.ReadText(Source);
    if (Import.Count <> FVault.LiveCount) or (Import.Warnings.Count > 0) then
      raise EVaultError.CreateFmt('The export has %d entries where the vault has %d.', [Import.Count, FVault.LiveCount]);
    Row := 0;
    for Entry in FVault.Entries do
    begin
      if Entry.Deleted <> '' then
        Continue;
      Got := Import.MakeEntry(Row);
      try
        Same := ((Got.Kind = ekLogin) = (Entry.Kind = ekLogin)) and (Got.Favorite = Entry.Favorite) and (Got[efNotes] = NoteFromEntry(Entry));
        for Field in TCommonField do
          if (Field <> efNotes) and ((Field <> efURL) or (Entry.Kind = ekLogin)) then
            Same := Same and (Got[Field] = Entry[Field]);
      finally
        Got.Free;
      end;
      if not Same then
        raise EVaultError.CreateFmt('"%s" does not read back as it is in the vault.', [Entry[efName]]);
      Inc(Row);
    end;
  finally
    Import.Free;
  end;
end;

function TVaultExport.Json: string;
var
  Root, Item, Login: TJSONObject;
  Folders, Items, List: TJSONArray;
  FolderIDs: TStringList;
  Entry: TVaultEntry;
  I: integer;

  function OrNull(const S: string): TJSONData;
  begin
    if S = '' then
      Result := TJSONNull.Create
    else
      Result := TJSONString.Create(S);
  end;

  function FolderID(const Group: string): string;
  begin
    if Group = '' then
      Exit('');
    Result := FolderIDs.Values[BytesToHex(BytesOf(Group))];
    if Result <> '' then
      Exit;
    Result := DashedID(RandomID);
    FolderIDs.Values[BytesToHex(BytesOf(Group))] := Result;
    Folders.Add(TJSONObject.Create(['id', Result, 'name', Group]));
  end;

begin
  FolderIDs := TStringList.Create;
  Root := TJSONObject.Create;
  try
    Root.Add('encrypted', False);
    Folders := TJSONArray.Create;
    Root.Add('folders', Folders);
    Items := TJSONArray.Create;
    Root.Add('items', Items);
    for Entry in FVault.Entries do
    begin
      if Entry.Deleted <> '' then
        Continue;
      Item := TJSONObject.Create;
      Items.Add(Item);
      List := TJSONArray.Create;
      Item.Add('passwordHistory', List);
      // the newest first, as Bitwarden takes only some
      for I := High(Entry.History) downto 0 do
        if Entry.History[I].Field = FieldKeys[efPassword] then
          List.Add(TJSONObject.Create(['lastUsedDate', Entry.History[I].When, 'password', Entry.History[I].Value]));
      Item.Add('revisionDate', OrNull(Entry.Modified));
      Item.Add('creationDate', OrNull(Entry.Created));
      Item.Add('deletedDate', TJSONNull.Create);
      Item.Add('id', DashedID(Entry.ID));
      Item.Add('organizationId', TJSONNull.Create);
      Item.Add('folderId', OrNull(FolderID(BitwardenFolder(Entry[efGroup]))));
      Item.Add('reprompt', 0);
      Item.Add('name', Entry[efName]);
      Item.Add('notes', OrNull(Entry[efNotes]));
      Item.Add('favorite', Entry.Favorite);
      Item.Add('fields', OtherFields(Entry));
      if Entry.Kind = ekNote then
      begin
        Item.Add('type', TypeNote);
        Item.Add('secureNote', TJSONObject.Create(['type', 0]));
      end
      else if Entry.Kind = ekCard then
      begin
        Item.Add('type', TypeCard);
        Item.Add('card', OwnFields(Entry));
      end
      else if Entry.Kind = ekPerson then
      begin
        Item.Add('type', TypeIdentity);
        Item.Add('identity', OwnFields(Entry));
      end
      else
      begin
        Item.Add('type', TypeLogin);
        Login := TJSONObject.Create;
        Item.Add('login', Login);
        List := TJSONArray.Create;
        Login.Add('uris', List);
        if Entry[efURL] <> '' then
          List.Add(TJSONObject.Create(['match', nil, 'uri', Entry[efURL]]));
        Login.Add('username', OrNull(Entry[efUsername]));
        Login.Add('password', OrNull(Entry[efPassword]));
        Login.Add('totp', OrNull(Entry[efTOTP]));
      end;
      Item.Add('collectionIds', TJSONNull.Create);
    end;
    Result := Root.FormatJSON;
  finally
    Root.Free;
    FolderIDs.Free;
  end;
end;

procedure TVaultExport.CheckJson(const Source: string);
var
  Parser: TJSONParser;
  Root: TJSONData;
  Items: TJSONArray;
  Item: TJSONObject;
  Entry: TVaultEntry;
  Row: integer;

// '' for null and for what is not there
  function Value(Data: TJSONData; const Path: string): string;
  var
    Found: TJSONData;
  begin
    Result := '';
    Found := Data.FindPath(Path);
    if (Found <> nil) and (Found.JSONType <> jtNull) then
      Result := Found.AsString;
  end;

  function NameOfFolder(const ID: string): string;
  var
    Folder: TJSONEnum;
  begin
    Result := '';
    if ID <> '' then
      for Folder in Root.FindPath('folders') do
        if Value(Folder.Value, 'id') = ID then
          Exit(Value(Folder.Value, 'name'));
  end;

  function Same: boolean;
  var
    Wanted, List: TJSONArray;
    Own: TJSONObject;
    I, Passwords: integer;
  begin
    Result := (Value(Item, 'name') = Entry[efName]) and (Value(Item, 'notes') = Entry[efNotes]) and (Item.Get('favorite', False) = Entry.Favorite) and
      (Item.Get('type', 0) = Ord(Entry.Kind) + TypeLogin) and (NameOfFolder(Value(Item, 'folderId')) = BitwardenFolder(Entry[efGroup]));
    if Entry.Kind = ekLogin then
      Result := Result and (Value(Item, 'login.uris[0].uri') = Entry[efURL]) and (Value(Item, 'login.username') = Entry[efUsername]) and
        (Value(Item, 'login.password') = Entry[efPassword]) and (Value(Item, 'login.totp') = Entry[efTOTP]);
    if Entry.Kind in [ekCard, ekPerson] then
    begin
      Own := OwnFields(Entry);
      if Entry.Kind = ekCard then
        Result := Result and (Item.Objects['card'].AsJSON = Own.AsJSON)
      else
        Result := Result and (Item.Objects['identity'].AsJSON = Own.AsJSON);
      Own.Free;
    end;
    Wanted := OtherFields(Entry);
    Result := Result and (Item.Arrays['fields'].AsJSON = Wanted.AsJSON);
    Wanted.Free;
    List := Item.Arrays['passwordHistory'];
    Passwords := 0;
    for I := High(Entry.History) downto 0 do
      if Entry.History[I].Field = FieldKeys[efPassword] then
      begin
        Result := Result and (Passwords < List.Count) and (Value(List[Passwords], 'password') = Entry.History[I].Value);
        Inc(Passwords);
      end;
    Result := Result and (Passwords = List.Count);
  end;

begin
  Root := nil;
  Parser := TJSONParser.Create(Source, [joUTF8, joStrict]);
  try
    Root := Parser.Parse;
    Items := (Root as TJSONObject).Arrays['items'];
    if Items.Count <> FVault.LiveCount then
      raise EVaultError.CreateFmt('The export has %d entries where the vault has %d.', [Items.Count, FVault.LiveCount]);
    Row := 0;
    for Entry in FVault.Entries do
    begin
      if Entry.Deleted <> '' then
        Continue;
      Item := Items.Objects[Row];
      if not Same then
        raise EVaultError.CreateFmt('"%s" does not read back as it is in the vault.', [Entry[efName]]);
      Inc(Row);
    end;
  finally
    Root.Free;
    Parser.Free;
  end;
end;

function TVaultExport.AttachmentCount: integer;
var
  Entry: TVaultEntry;
begin
  Result := 0;
  for Entry in FVault.Entries do
    if Entry.Deleted = '' then
      Inc(Result, Length(Entry.Attachments));
end;

procedure TVaultExport.LeftOut(Lines: TStrings);
var
  Entry: TVaultEntry;
  Old: TOldValue;
  Trash, Earlier, Programs, Extra, NoteURLs, ManyPasswords, LongNotes, Passwords, Forms: integer;

  procedure Add(Count: integer; const AText: string);
  begin
    if Count > 0 then
      Lines.Add(Format(AText, [Count]));
  end;

begin
  Trash := 0;
  Earlier := 0;
  Programs := 0;
  Extra := 0;
  NoteURLs := 0;
  ManyPasswords := 0;
  LongNotes := 0;
  Forms := 0;
  for Entry in FVault.Entries do
  begin
    if Entry.Deleted <> '' then
    begin
      Inc(Trash);
      Continue;
    end;
    Passwords := 0;
    for Old in Entry.History do
      if Old.Field = FieldKeys[efPassword] then
        Inc(Passwords);
    Inc(Earlier, Length(Entry.History));
    if FFormat = xfBitwarden then
      Dec(Earlier, Passwords);
    Inc(ManyPasswords, Ord(Passwords > BitwardenPasswords));
    Inc(LongNotes, Ord(Length(Entry[efNotes]) > BitwardenNotes));
    Inc(Extra, Length(Entry.Extra));
    Inc(Forms, Ord(Entry.Kind in [ekCard, ekPerson]));
    Inc(Programs, Ord(Length(Entry.Programs) > 0));
    Inc(NoteURLs, Ord((Entry.Kind <> ekLogin) and (Entry[efURL] <> '')));
  end;
  Add(Trash, 'Entries in the trash: %d. Restore those you want to take along.');
  if FFormat = xfCsv then
  begin
    Add(Earlier, 'Earlier passwords and other earlier values: %d.');
    Add(Extra, 'Fields that came from an import and have no column: %d.');
    Add(NoteURLs, 'Addresses of notes: %d.');
    Add(Forms, 'Bank cards and people as such: %d. They become notes with a line for each field.');
    Lines.Add('The dates when entries were made and changed.');
  end
  else
  begin
    Add(Earlier, 'Earlier values that are not passwords: %d.');
    Add(ManyPasswords, 'Entries with more than ' + IntToStr(BitwardenPasswords) + ' earlier passwords: %d. The file has them all, but Bitwarden takes the newest ' +
      IntToStr(BitwardenPasswords) + '.');
    Add(LongNotes, 'Very long notes: %d. They are in the file, but Bitwarden may refuse it because of them.');
  end;
  Add(Programs, 'The programs a login was used in: %d entries.');
end;

procedure TVaultExport.WriteFiles(const FileName: string);
var
  Entry: TVaultEntry;
  Data: TBytes;
  I, N: integer;
  Base, Wanted, Name, Ext: string;
  Taken: TStringList;
begin
  Base := ChangeFileExt(FileName, '') + '-attachments';
  FFolder := Base;
  N := 1;
  while FileExists(FFolder) or DirectoryExists(FFolder) do
  begin
    Inc(N);
    FFolder := Base + ' ' + IntToStr(N);
  end;
  if {$IFDEF UNIX} FpMkdir(FFolder, &700) <> 0 {$ELSE} not CreateDir(FFolder) {$ENDIF} then
  begin
    Wanted := FFolder;
    FFolder := '';
    raise EVaultError.CreateFmt('The folder %s could not be made.', [Wanted]);
  end;
  FFolder := IncludeTrailingPathDelimiter(FFolder);
  Taken := TStringList.Create;
  try
    for Entry in FVault.Entries do
    begin
      if Entry.Deleted <> '' then
        Continue;
      for I := 0 to High(Entry.Attachments) do
      begin
        // a damaged one does not keep the others from getting out
        try
          Data := FVault.AttachmentData(Entry, I);
        except
          on E: Exception do
          begin
            FProblems.Add(Entry[efName] + ': ' + E.Message);
            Continue;
          end;
        end;
        Wanted := PlainFileName(Shorter(Entry[efName], 60) + ' - ' + Entry.Attachments[I].Name);
        Ext := ExtractFileExt(Wanted);
        Name := Wanted;
        N := 1;
        // some disks take A and a for the same
        while (Taken.IndexOf(UTF8LowerCase(Name)) >= 0) or FileExists(FFolder + Name) do
        begin
          Inc(N);
          Name := ChangeFileExt(Wanted, '') + ' (' + IntToStr(N) + ')' + Ext;
        end;
        Taken.Add(UTF8LowerCase(Name));
        WriteFileSafely(FFolder + Name, Data);
        FFiles.Add(Name);
      end;
    end;
  finally
    Taken.Free;
  end;
end;

procedure TVaultExport.RemoveFiles;
var
  Name: string;
begin
  if FFolder = '' then
    Exit;
  for Name in FFiles do
    DeleteFile(FFolder + Name);
  RemoveDir(FFolder);
  FFiles.Clear;
  FFolder := '';
end;

procedure TVaultExport.Save(const FileName: string; Attachments: boolean);
var
  Source: string;
begin
  FFiles.Clear;
  FProblems.Clear;
  FFolder := '';
  if SameFileName(ExpandFileName(FileName), ExpandFileName(FVault.FileName)) then
    raise EVaultError.Create('That is the vault itself.');
  // checked first, so a bad export never takes the place of an older one
  Source := Text;
  Check(Source);
  try
    if Attachments and (AttachmentCount > 0) then
      WriteFiles(FileName);
    // reads it back itself before the older one goes
    WriteFileSafely(FileName, BytesOf(Source));
  except
    RemoveFiles;
    raise;
  end;
end;

end.
