unit VaultStore;

{$mode ObjFPC}{$H+}

// The vault: entries in memory, and the encrypted files on disk.

// Each entry has an ID that never changes, the time of its last change and
// its earlier values. A deleted entry stays in the vault for TrashDays, then
// only its ID is kept. That is what two copies of a vault need to be merged.

// Attachments are files of their own in a folder beside the vault. One is
// written once and never changed; its key is in the vault.

interface

uses
  Classes, SysUtils, fgl, fpjson, VaultCrypt;

const
  MadeKept = 50;        // generated passwords that are remembered
  TrashDays = 30;       // a deleted entry can be restored this long
  DeadBlobDays = 60;    // longer than any backup that may still name it
  BackupDays = 30;      // one backup a day for this long
  BackupsKept = 10;     // and always this many of the newest
  HistoryKept = 50;     // earlier values per entry
  MaxAttachmentSize = 100 * 1024 * 1024;

type
  // the phones of one computer, each by the ID of its key
  TOwnIDs = array of TBytes;

  // Somebody else wrote the file since it was read.
  EVaultChanged = class(EVaultError);
  // Changes from a copy of another vault.
  EOtherVault = class(EVaultError);
  // A file from a later Agneta, which this one cannot read. It is never taken
  // for a damaged one: nothing may be put in its place.
  ENewerVault = class(EVaultError);

  TEntryKind = (ekLogin, ekNote, ekCard, ekPerson);
  TEntryField = (efName, efURL, efUsername, efPassword, efTOTP, efNotes, efGroup,
    // a payment card: digits only, and the last month it is good for as yyyy-mm
    efHolder, efCardNumber, efExpiry, efCardCode, efPin,
    // a person, for forms that ask who and where; the birthday is yyyy-mm-dd
    efFirstName, efMiddleName, efLastName, efCompany, efBirthday, efEmail, efPhone,
    efStreet, efStreet2, efCity, efRegion, efPostCode, efCountry,
    // a login's passkey, as passkeys.pas writes it
    efPasskey);
  // What every entry has had from the start.
  TCommonField = efName..efGroup;
  TEntryFields = set of TEntryField;

  // A column of an import that Agneta has no field for.
  TExtraValue = record
    Name, Value: string;
  end;

  TOldValue = record
    When, Field, Value: string;
  end;

  TAttachment = record
    ID, Name, Key, Sha256, Added: string;
    Size: int64;
  end;

  // Made by the generator. Site is the address without the page, the name of a
  // program, or empty.
  TMadePassword = record
    Password, Site, When: string;
  end;
  TMadePasswords = array of TMadePassword;

  TMark = record   // something gone, and when
    ID, When: string;
  end;
  TMarks = array of TMark;

  // A site nobody is asked about saving a login for, or one that was taken
  // off that list again (Off). Of two copies the later one counts.
  TQuietSite = record
    Host, When: string;
    Off: boolean;
  end;
  TQuietSites = array of TQuietSite;

  { TVaultEntry }

  TVaultEntry = class
  private
    FValues: array[TEntryField] of string;
    function GetValue(Field: TEntryField): string;
    procedure SetStamp(const Part, Stamp: string);
    procedure Remember(const When, Field, Value: string);
  public
    ID: string;
    Kind: TEntryKind;
    Favorite: boolean;
    Created, Modified: string;   // UTC, yyyy-mm-ddThh:nn:ss.zzzZ
    Deleted: string;             // when it went to the trash, or ''
    PasswordSet: string;         // when this password was set; '' if not known
    Extra: array of TExtraValue;
    History: array of TOldValue;
    Attachments: array of TAttachment;
    Programs: array of string;   // it was used in; not web sites
    // When a part was last changed, by its name in the file. Two copies of an
    // entry are merged by these.
    Stamps: TMarks;
    constructor Create;
    // Changes a value. The old one goes to the history.
    procedure Change(Field: TEntryField; const Value: string);
    // Sets a value without a trace, for entries that are being made.
    procedure Fill(Field: TEntryField; const Value: string);
    // Marks it as changed now. Part is the name it has in the file, or '' when
    // the part is not merged.
    procedure Touch(const Part: string);
    function StampOf(const Part: string): string;
    // Takes what was changed later in another copy of this entry. A value that
    // loses goes to the history.
    procedure TakeChanges(Other: TVaultEntry);
    procedure CopyFrom(Source: TVaultEntry);
    function UsedIn(const ProgramName: string): boolean;
    // False when there is nothing new to keep.
    function AddProgram(const ProgramName: string): boolean;
    // False when it was not there.
    function RemoveProgram(const ProgramName: string): boolean;
    function HasAttachment(const BlobID: string): boolean;
    // For the lists: the name, or else the address.
    function Title: string;
    property Values[Field: TEntryField]: string read GetValue; default;
  end;

  TVaultEntries = specialize TFPGObjectList<TVaultEntry>;

  // A group of entries that is shared with other people. It is a vault file of
  // its own with its own key, and the own vault keeps that key, so whoever
  // opens the own vault has the shared ones too. Nothing of the own vault is
  // in the shared file: only the entries that were moved there.
  TSharedGroup = record
    ID: string;      // 32 hex digits, the VaultID of its file
    Name: string;
    Key: TBytes;     // opens its file
    Mine: boolean;   // made here; only its maker adds and removes people
    When: string;    // since when the own vault has it
  end;
  TSharedGroups = array of TSharedGroup;

  { TVault }

  TVault = class
  private
    FEntries: TVaultEntries;
    FFileName: string;
    FLock: TVaultLock;
    FTombstones, FDeadBlobs: TMarks;
    FShared: TSharedGroups;
    FSharedGone: TMarks;   // groups that were taken out, so an older copy does not bring them back
    FIsShared: boolean;    // this is the file of a shared group, not somebody's own vault
    FIsOldFormat: boolean;
    FLookups, FIcons: TStringList;
    FSeen: string;   // SHA-256 of the file as this vault last read or wrote it
    FKnown: TStringList;   // ID=Modified of the entries in that file
    FChanges: string;
    FKeyed: string;   // when the key to the entries was made, or ''
    FVaultID: string;   // the same in every copy of this vault, '' in old ones
    FQuiet: TQuietSites;
    procedure TakeQuiet(const Theirs: TQuietSites);
    function TakeEntries(Theirs: TVault): boolean;
    procedure TakeMade(const Theirs: TMadePasswords);
    function FindChanges: string;
    function ToJson: string;
    procedure FromJson(const Json: string);
    {$IFNDEF ANDROID}
    procedure FromOldFormat(const Data: TBytes; const Password: string);
    {$ENDIF}
    procedure DropExpired;
    procedure DropDeadBlobs(const OldestBackup: string);
    procedure SealBlobsAgain;
    procedure DropIcons;
    procedure BackUp(const Data: TBytes);
    function PruneBackups: string;
    function BlobFile(const ID: string): string;
    procedure Revive(const Attachment: TAttachment);
    procedure LoadSealed(const Data: TBytes; const ALock: TVaultLock);
    procedure SetPassword(const Value: string);
  public
    // What the generator made, the newest first.
    Made: TMadePasswords;
    // Goes up with each save, here and on the phone.
    Revision: integer;
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    // Replaces what is in memory. Raises EVaultLocked for a wrong password.
    procedure Load(const APassword: string);
    // Takes over what another vault of the same file loaded, for example in a thread.
    procedure TakeFrom(Fresh: TVault);
    procedure LoadWithKey(Index: integer; const Secret: TBytes);
    // Reads the file again with the lock that is open now.
    procedure Reload;
    // The ways into the file on disk, without opening it.
    function LockInFile: TVaultLock;
    function IsPassword(const Value: string): boolean;
    // Keeps a backup of the file it replaces. Raises on any failure, and the
    // file on disk is then the one from before. EVaultChanged when that is
    // not the file this vault came from.
    // Ready is a file that has all of this in it already, from TakeChanges.
    procedure Save(const Ready: TBytes = nil);
    // The next Save replaces whatever is there.
    procedure AllowOverwrite;
    // All of it as Save would write it, and back. ASeen is from the same time.
    function Sealed: TBytes;
    procedure TakeSealed(const Data: TBytes; ASeen: string);
    // Merges another copy of this vault that was changed elsewhere: its
    // entries, and what was removed there. True when this one is different
    // now. Raises with nothing changed when the copy does not open; one with
    // another master password needs that. Own are the IDs of the phones here. Same
    // says that Data has all of this too, and is as good as a new file.
    function TakeChanges(const Data: TBytes; const Own: TOwnIDs; out Same: boolean; const APassword: string = ''): boolean;
    // One change as the phone app writes it, a JSON object: "id" of the entry,
    // and the values that are to be different, by their names in the file.
    // "new" makes an entry with this ID; "kind" is one of KindKeys then. "trash"
    // moves it to the trash or back. "program" is one more it was used in,
    // "dropprogram" one it is no longer offered in. "purge" alone takes a deleted
    // entry out for good, or all of them when "id" is empty. "made" alone is a
    // password from the generator, for "madefor", and "dropmade" forgets one.
    // "attach" is an object for a file the phone sealed (see TakeAttachment),
    // and "dropattach" the ID of one to take off.
    procedure ApplyChange(const Json: string);
    // Overwrites the key in memory. The vault can only be freed after that.
    procedure WipeKey;

    function Add(Entry: TVaultEntry): TVaultEntry;
    function Find(const ID: string): TVaultEntry;
    procedure MoveToTrash(Entry: TVaultEntry);
    procedure Restore(Entry: TVaultEntry);
    // Takes a deleted entry out for good and frees it, or all of them for nil.
    // The files of attachments stay until no backup can name them.
    procedure Purge(Entry: TVaultEntry);
    // An entry with this ID was here and is gone for good.
    function HasTombstone(const ID: string): boolean;

    // The shared groups this vault has the keys of.
    property Shared: TSharedGroups read FShared;
    // This vault is the file of a shared group. It is merged only with copies
    // of itself, and keeps no keys of other groups.
    property IsShared: boolean read FIsShared;
    // -1 when it has none with this ID.
    function SharedIndex(const ID: string): integer;
    // Keeps the key of a group, one made here or one somebody gave.
    procedure AddShared(const Group: TSharedGroup);
    // Lets go of a group for good, on every device with this vault.
    procedure DropShared(const ID: string);
    // Opens the file of a shared group, which has no password: Key is all there is.
    procedure LoadShared(const Key: TBytes);
    // Moves an entry into another vault, a shared group or back out of one.
    // There it is as it was, with its earlier values and its files; here it is
    // gone for good, on every device with this vault. Not from the trash.
    procedure MoveTo(Entry: TVaultEntry; Target: TVault);
    // Whole days until a deleted entry goes by itself.
    function DaysLeft(Entry: TVaultEntry): integer;
    function LiveCount: integer;

    procedure Attach(Entry: TVaultEntry; const SourceFile: string);
    function AttachmentData(Entry: TVaultEntry; Index: integer): TBytes;
    procedure RemoveAttachment(Entry: TVaultEntry; Index: integer);
    // Back where it was, when that could not be saved.
    procedure PutBackAttachment(Entry: TVaultEntry; Index: integer; const Attachment: TAttachment);
    // Adds the one From describes: id, name, key, sha256, size.
    procedure TakeAttachment(Entry: TVaultEntry; From: TJSONObject);

    function AttachmentDir: string;
    function BackupDir: string;
    property FileName: string read FFileName;
    // A new master password takes all security keys away.
    property Password: string write SetPassword;
    property Lock: TVaultLock read FLock write FLock;
    property Entries: TVaultEntries read FEntries;
    // SHA-256 of the file this vault was last the same as, or ''.
    property Seen: string read FSeen;
    // Copies of one vault share it; another vault is never merged in.
    property VaultID: string read FVaultID;
    // Two copies with the same one are the same file.
    function RevisionText: string;
    // The names of the entries that were new or different in the last save.
    property Changes: string read FChanges;
    // Answers about leaked addresses, one text each.
    property Lookups: TStringList read FLookups;
    // host=PNG in Base64, or host= for a site that was asked and has none.
    property Icons: TStringList read FIcons;
    // Nil when there is none.
    function IconOf(Entry: TVaultEntry): TBytes;
    function IconAsked(const Host: string): boolean;
    procedure SetIcon(const Host: string; const Icon: TBytes);
    procedure AddMade(const APassword, Site: string);
    // The sites, by their hosts, where no login is offered to be saved.
    function QuietSites: TStringArray;
    // Puts a host on that list or takes it off. False when it was so already.
    function SetQuietSite(const Host: string; Quiet: boolean): boolean;
    // The login a password is saved in, or nil.
    function LoginWith(const APassword: string): TVaultEntry;
    // Loaded from a file of an earlier format; the next Save writes the new one.
    property IsOldFormat: boolean read FIsOldFormat;
  end;

const
  KindKeys: array[TEntryKind] of string = ('login', 'note', 'card', 'person');
  FieldKeys: array[TEntryField] of string =
    ('name', 'url', 'username', 'password', 'totp', 'notes', 'group', 'holder', 'cardnumber', 'expiry', 'cardcode', 'pin', 'firstname',
    'middlename', 'lastname', 'company', 'birthday', 'email', 'phone', 'street', 'street2', 'city', 'region', 'postcode', 'country', 'passkey');
  // The ones a kind of entry has of its own.
  CardFields = [efHolder..efPin];
  PersonFields = [efFirstName..efCountry];
  // Hidden on the screen until asked for, and cleared from the clipboard.
  SecretFields = [efPassword, efTOTP, efCardNumber, efCardCode, efPin, efPasskey];
  FavoritePart = 'favorite';
  DeletedPart = 'deleted';
  ProgramsPart = 'programs';

// A new, empty vault for a shared group, sealed, and what the own vault keeps
// of it. No password opens the file: only the key in Group does.
function NewSharedVault(const Name: string; out Group: TSharedGroup): TBytes;
function UtcStamp: string;
function StampToUtc(const Stamp: string): TDateTime;

implementation

uses
  Math, DateUtils, StrUtils, Base64, SiteMatch, RecoveryWords, jsonparser, jsonscanner
  {$IFNDEF ANDROID}, LastPassImport{$ENDIF};

const
  // 2 has cards and people, 3 passkeys, 4 the keys of shared groups. A vault
  // is written with the lowest number it needs. An Agneta that does not know
  // them refuses the file, where it would otherwise read cards as logins and
  // save them without their numbers, or save logins without their passkeys,
  // or a vault without the keys to what is shared.
  VaultFormat = 4;
  PasskeyFormat = 3;
  CardFormat = 2;
  FirstFormat = 1;
  StampFormat = 'yyyy-mm-dd"T"hh":"nn":"ss"."zzz"Z"';
  BackupPrefix = 'vault-';

function UtcStamp: string;
begin
  Result := FormatDateTime(StampFormat, LocalTimeToUniversal(Now));
end;

function StampToUtc(const Stamp: string): TDateTime;
begin
  if not TryISO8601ToDate(Stamp, Result, True) then
    Result := 0;
end;

// Entries from before there were kinds are logins.
function KindNamed(const Key: string): TEntryKind;
var
  I: integer;
begin
  I := IndexStr(Key, KindKeys);
  if (I < 0) and (Key <> '') then
    raise ENewerVault.Create('This vault was saved by a newer Agneta. Update Agneta here first.');
  Result := TEntryKind(Max(I, 0));
end;

function OlderThan(const Stamp: string; Days: integer): boolean;
var
  T: TDateTime;
begin
  T := StampToUtc(Stamp);
  Result := (T > 0) and (LocalTimeToUniversal(Now) - T > Days);
end;

{ TVaultEntry }

constructor TVaultEntry.Create;
begin
  inherited Create;
  ID := RandomID;
  Created := UtcStamp;
  Modified := Created;
end;

function TVaultEntry.GetValue(Field: TEntryField): string;
begin
  Result := FValues[Field];
end;

procedure TVaultEntry.Fill(Field: TEntryField; const Value: string);
begin
  FValues[Field] := Value;
  // LastPass exports some empty fields as this character. Vaults that took it
  // over come clean here too.
  if Value = #16 then
    FValues[Field] := '';
end;

procedure TVaultEntry.Change(Field: TEntryField; const Value: string);
begin
  if FValues[Field] = Value then
    Exit;
  Touch(FieldKeys[Field]);
  Remember(Modified, FieldKeys[Field], FValues[Field]);
  FValues[Field] := Value;
  if Field = efPassword then
    PasswordSet := Modified;
end;

procedure TVaultEntry.CopyFrom(Source: TVaultEntry);
begin
  FValues := Source.FValues;
  ID := Source.ID;
  Kind := Source.Kind;
  Favorite := Source.Favorite;
  Created := Source.Created;
  Modified := Source.Modified;
  Deleted := Source.Deleted;
  PasswordSet := Source.PasswordSet;
  Extra := Copy(Source.Extra);
  History := Copy(Source.History);
  Attachments := Copy(Source.Attachments);
  Programs := Copy(Source.Programs);
  Stamps := Copy(Source.Stamps);
end;

procedure TVaultEntry.Touch(const Part: string);
var
  Now: string;
begin
  Now := UtcStamp;
  // also after a change that came from a device whose clock is ahead
  if (Now <= Modified) and (StampToUtc(Modified) > 0) then
    Now := FormatDateTime(StampFormat, IncMilliSecond(StampToUtc(Modified)));
  Modified := Now;
  if Part <> '' then
    SetStamp(Part, Now);
end;

// Its place, or -1.
function MarkOf(const ID: string; const Marks: TMarks): integer;
begin
  Result := High(Marks);
  while (Result >= 0) and (Marks[Result].ID <> ID) do
    Dec(Result);
end;

procedure TVaultEntry.SetStamp(const Part, Stamp: string);
var
  I: integer;
begin
  I := MarkOf(Part, Stamps);
  if I < 0 then
  begin
    I := Length(Stamps);
    SetLength(Stamps, I + 1);
    Stamps[I].ID := Part;
  end;
  Stamps[I].When := Stamp;
end;

function TVaultEntry.StampOf(const Part: string): string;
var
  I: integer;
begin
  I := MarkOf(Part, Stamps);
  if I >= 0 then
    Exit(Stamps[I].When);
  Result := '';
  // from before there were stamps
  if Part = DeletedPart then
    Result := Deleted;
end;

// Keeps an earlier value, in the order of time.
procedure TVaultEntry.Remember(const When, Field, Value: string);
var
  Old: TOldValue;
  I: integer;
begin
  if Value = '' then
    Exit;
  Old.When := When;
  Old.Field := Field;
  Old.Value := Value;
  I := Length(History);
  while (I > 0) and (History[I - 1].When > When) do
    Dec(I);
  Insert(Old, History, I);
  if Length(History) > HistoryKept then
    Delete(History, 0, 1);
end;

procedure TVaultEntry.TakeChanges(Other: TVaultEntry);
var
  Field: TEntryField;
  Old: TOldValue;
  Lost, Key, DeletedAt, LiveUntil: string;

  function InHistory(const AField, AValue, AWhen: string): boolean;
  var
    H: TOldValue;
  begin
    Result := False;
    for H in History do
      if (H.Field = AField) and (H.Value = AValue) and ((AWhen = '') or (H.When = AWhen)) then
        Exit(True);
  end;

  // Says whether the other copy has the later one, and keeps its time then.
  function IsLater(const Part: string): boolean;
  begin
    Result := Other.StampOf(Part) > StampOf(Part);
    if Result then
      SetStamp(Part, Other.StampOf(Part));
  end;

begin
  // one copy is in the trash: what was used after that stays
  LiveUntil := '';
  DeletedAt := '';
  if (Deleted = '') <> (Other.Deleted = '') then
    if Deleted = '' then
    begin
      LiveUntil := Modified;
      DeletedAt := Other.StampOf(DeletedPart);
    end
    else
    begin
      LiveUntil := Other.Modified;
      DeletedAt := StampOf(DeletedPart);
    end;
  for Old in Other.History do
    if not InHistory(Old.Field, Old.Value, Old.When) then
      Remember(Old.When, Old.Field, Old.Value);
  for Field in TEntryField do
  begin
    Key := FieldKeys[Field];
    Lost := Other[Field];
    // a tie has to end the same way on each computer
    if IsLater(Key) or ((Other.StampOf(Key) = StampOf(Key)) and (Other[Field] > FValues[Field])) then
    begin
      Lost := FValues[Field];
      FValues[Field] := Other[Field];
      if Field = efPassword then
        PasswordSet := Other.PasswordSet;
    end;
    if (Lost <> FValues[Field]) and not InHistory(Key, Lost, '') then
      Remember(StampOf(Key), Key, Lost);
  end;
  if IsLater(FavoritePart) then
    Favorite := Other.Favorite;
  if IsLater(ProgramsPart) then
    Programs := Copy(Other.Programs);
  if IsLater(DeletedPart) then
    Deleted := Other.Deleted;
  if LiveUntil > DeletedAt then
  begin
    Deleted := '';
    SetStamp(DeletedPart, LiveUntil);
  end;
  if Other.Modified > Modified then
    Modified := Other.Modified;
end;

function TVaultEntry.UsedIn(const ProgramName: string): boolean;
begin
  Result := (ProgramName <> '') and MatchStr(ProgramName, Programs);
end;

function TVaultEntry.AddProgram(const ProgramName: string): boolean;
begin
  Result := (ProgramName <> '') and not UsedIn(ProgramName);
  if not Result then
    Exit;
  Insert(ProgramName, Programs, Length(Programs));
  Touch(ProgramsPart);
end;

function TVaultEntry.RemoveProgram(const ProgramName: string): boolean;
var
  I: integer;
begin
  Result := False;
  for I := High(Programs) downto 0 do
    if Programs[I] = ProgramName then
    begin
      Delete(Programs, I, 1);
      Result := True;
    end;
  if Result then
    Touch(ProgramsPart);
end;

function TVaultEntry.HasAttachment(const BlobID: string): boolean;
var
  A: TAttachment;
begin
  Result := False;
  for A in Attachments do
    Result := Result or (A.ID = BlobID);
end;

function TVaultEntry.Title: string;
begin
  Result := Self[efName];
  if Result = '' then
    Result := Self[efURL];
  if Result = '' then
    Result := '(no name)';
end;

{ TVault }

constructor TVault.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
  FEntries := TVaultEntries.Create(True);
  FLookups := TStringList.Create;
  FIcons := TStringList.Create;
  FKnown := TStringList.Create;
  // a new vault; a file that is read brings its own
  FVaultID := BytesToHex(RandomBytes(16));
end;

destructor TVault.Destroy;
begin
  FEntries.Free;
  FLookups.Free;
  FIcons.Free;
  FKnown.Free;
  inherited Destroy;
end;

function TVault.AttachmentDir: string;
begin
  Result := ExtractFilePath(FFileName) + 'vaultattachments' + PathDelim;
end;

function TVault.BackupDir: string;
begin
  Result := ExtractFilePath(FFileName) + 'vaultbackups' + PathDelim;
end;

function TVault.BlobFile(const ID: string): string;
begin
  // the name comes out of the vault, so it is checked before it is a path
  if (Length(ID) <> 32) or (Length(HexToBytes(ID)) <> 16) then
    raise EVaultError.Create('Bad attachment name in the vault.');
  Result := AttachmentDir + ID + '.attachment';
end;

function TVault.ToJson: string;
var
  Root, O: TJSONObject;
  List, Sub: TJSONArray;
  E: TVaultEntry;
  F: TEntryField;
  Old: TOldValue;
  X: TExtraValue;
  A: TAttachment;
  New: TMadePassword;
  Q: TQuietSite;
  G: TSharedGroup;
  M: TMark;

  function Marks(const A: array of TMark): TJSONArray;
  var
    M: TMark;
  begin
    Result := TJSONArray.Create;
    for M in A do
      Result.Add(TJSONObject.Create(['id', M.ID, 'when', M.When]));
  end;

  function Texts(const A: array of string): TJSONArray;
  var
    S: string;
  begin
    Result := TJSONArray.Create;
    for S in A do
      Result.Add(S);
  end;

  function FormatNeeded: integer;
  var
    Entry: TVaultEntry;
  begin
    Result := FirstFormat;
    if FIsShared or (Length(FShared) + Length(FSharedGone) > 0) then
      Exit(VaultFormat);
    for Entry in FEntries do
      if Entry[efPasskey] <> '' then
        Exit(PasskeyFormat)
      else if Entry.Kind in [ekCard, ekPerson] then
        Result := CardFormat;
  end;

  // An empty list is left out.
  procedure Put(Where: TJSONObject; const Key: string; AList: TJSONArray);
  begin
    if AList.Count > 0 then
      Where.Add(Key, AList)
    else
      AList.Free;
  end;

begin
  Root := TJSONObject.Create;
  try
    Root.Add('format', FormatNeeded);
    Root.Add('revision', Revision);
    List := TJSONArray.Create;
    Root.Add('entries', List);
    for E in FEntries do
    begin
      O := TJSONObject.Create;
      List.Add(O);
      O.Add('id', E.ID);
      O.Add('kind', KindKeys[E.Kind]);
      for F in TEntryField do
        if (F <= High(TCommonField)) or (E[F] <> '') then
          O.Add(FieldKeys[F], E[F]);
      O.Add('favorite', E.Favorite);
      O.Add('created', E.Created);
      O.Add('modified', E.Modified);
      if E.Deleted <> '' then
        O.Add('deleted', E.Deleted);
      if E.PasswordSet <> '' then
        O.Add('passwordset', E.PasswordSet);
      Put(O, 'stamps', Marks(E.Stamps));
      Sub := TJSONArray.Create;
      for X in E.Extra do
        Sub.Add(TJSONObject.Create(['name', X.Name, 'value', X.Value]));
      Put(O, 'extra', Sub);
      Sub := TJSONArray.Create;
      for Old in E.History do
        Sub.Add(TJSONObject.Create(['when', Old.When, 'field', Old.Field, 'value', Old.Value]));
      Put(O, 'history', Sub);
      Put(O, 'programs', Texts(E.Programs));
      Sub := TJSONArray.Create;
      for A in E.Attachments do
        Sub.Add(TJSONObject.Create(['id', A.ID, 'name', A.Name, 'key', A.Key, 'sha256', A.Sha256, 'added', A.Added, 'size', A.Size]));
      Put(O, 'attachments', Sub);
    end;
    if FKeyed <> '' then
      Root.Add('keyed', FKeyed);
    if FVaultID <> '' then
      Root.Add('vaultid', FVaultID);
    Root.Add('tombstones', Marks(FTombstones));
    Root.Add('deadblobs', Marks(FDeadBlobs));
    Sub := TJSONArray.Create;
    for New in Made do
      Sub.Add(TJSONObject.Create(['password', New.Password, 'site', New.Site, 'when', New.When]));
    Put(Root, 'made', Sub);
    Sub := TJSONArray.Create;
    for Q in FQuiet do
      if Q.Off then
        Sub.Add(TJSONObject.Create(['site', Q.Host, 'when', Q.When, 'off', True]))
      else
        Sub.Add(TJSONObject.Create(['site', Q.Host, 'when', Q.When]));
    Put(Root, 'nosave', Sub);
    Put(Root, 'icons', Texts(FIcons.ToStringArray));
    Put(Root, 'lookups', Texts(FLookups.ToStringArray));
    Sub := TJSONArray.Create;
    for G in FShared do
      Sub.Add(TJSONObject.Create(['id', G.ID, 'name', G.Name, 'key', BytesToHex(G.Key), 'mine', G.Mine, 'when', G.When]));
    Put(Root, 'shared', Sub);
    Sub := TJSONArray.Create;
    for M in FSharedGone do
      Sub.Add(TJSONObject.Create(['id', M.ID, 'when', M.When]));
    Put(Root, 'sharedgone', Sub);
    if FIsShared then
      Root.Add('sharedvault', True);
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

procedure TVault.FromJson(const Json: string);
var
  Parser: TJSONParser;
  Data: TJSONData;
  Root, O, X: TJSONObject;
  List, Sub, None: TJSONArray;
  E: TVaultEntry;
  F: TEntryField;
  I, J: integer;

// An empty one when there is none.
  function ArrayOf(Obj: TJSONObject; const Key: string): TJSONArray;
  begin
    Result := None;
    if Obj.IndexOfName(Key) >= 0 then
      Result := Obj.Arrays[Key];
  end;

  function Marks(Obj: TJSONObject; const Key: string): TMarks;
  var
    A: TJSONArray;
    K: integer;
  begin
    Result := nil;
    A := ArrayOf(Obj, Key);
    SetLength(Result, A.Count);
    for K := 0 to A.Count - 1 do
    begin
      Result[K].ID := A.Objects[K].Strings['id'];
      Result[K].When := A.Objects[K].Strings['when'];
    end;
  end;

  function Texts(Obj: TJSONObject; const Key: string): TStringArray;
  var
    Item: TJSONEnum;
  begin
    Result := nil;
    for Item in ArrayOf(Obj, Key) do
      Insert(Item.Value.AsString, Result, Length(Result));
  end;

begin
  Data := nil;
  None := TJSONArray.Create;
  Parser := TJSONParser.Create(Json, [joUTF8, joStrict]);
  try
    Data := Parser.Parse;
    if not (Data is TJSONObject) then
      raise EVaultError.Create('The vault opened, but its contents are not readable.');
    Root := TJSONObject(Data);
    if Root.Get('format', 0) > VaultFormat then
      raise ENewerVault.Create('This vault was saved by a newer Agneta. Update Agneta here first.');
    Revision := Root.Get('revision', 0);
    FKeyed := Root.Get('keyed', '');
    FVaultID := Root.Get('vaultid', '');
    FTombstones := Marks(Root, 'tombstones');
    FDeadBlobs := Marks(Root, 'deadblobs');
    FSharedGone := Marks(Root, 'sharedgone');
    FIsShared := Root.Get('sharedvault', False);
    Sub := ArrayOf(Root, 'shared');
    SetLength(FShared, Sub.Count);
    for I := 0 to Sub.Count - 1 do
    begin
      FShared[I].ID := Sub.Objects[I].Strings['id'];
      FShared[I].Name := Sub.Objects[I].Get('name', '');
      FShared[I].Key := HexToBytes(Sub.Objects[I].Strings['key']);
      FShared[I].Mine := Sub.Objects[I].Get('mine', False);
      FShared[I].When := Sub.Objects[I].Get('when', '');
    end;
    FLookups.AddStrings(Texts(Root, 'lookups'));
    Sub := ArrayOf(Root, 'made');
    SetLength(Made, Sub.Count);
    for I := 0 to Sub.Count - 1 do
    begin
      Made[I].Password := Sub.Objects[I].Strings['password'];
      Made[I].Site := Sub.Objects[I].Get('site', '');
      Made[I].When := Sub.Objects[I].Get('when', '');
    end;
    FIcons.AddStrings(Texts(Root, 'icons'));
    Sub := ArrayOf(Root, 'nosave');
    SetLength(FQuiet, Sub.Count);
    for I := 0 to Sub.Count - 1 do
    begin
      FQuiet[I].Host := Sub.Objects[I].Strings['site'];
      FQuiet[I].When := Sub.Objects[I].Get('when', '');
      FQuiet[I].Off := Sub.Objects[I].Get('off', False);
    end;
    List := Root.Arrays['entries'];
    for I := 0 to List.Count - 1 do
    begin
      O := List.Objects[I];
      E := TVaultEntry.Create;
      FEntries.Add(E);
      E.ID := O.Strings['id'];
      E.Kind := KindNamed(O.Get('kind', ''));
      for F in TEntryField do
        E.Fill(F, O.Get(FieldKeys[F], ''));
      E.Favorite := O.Get('favorite', False);
      E.Created := O.Get('created', '');
      E.Modified := O.Get('modified', '');
      E.Deleted := O.Get('deleted', '');
      E.PasswordSet := O.Get('passwordset', '');
      E.Stamps := Marks(O, 'stamps');
      Sub := ArrayOf(O, 'extra');
      SetLength(E.Extra, Sub.Count);
      for J := 0 to Sub.Count - 1 do
      begin
        E.Extra[J].Name := Sub.Objects[J].Strings['name'];
        E.Extra[J].Value := Sub.Objects[J].Strings['value'];
      end;
      Sub := ArrayOf(O, 'history');
      SetLength(E.History, Sub.Count);
      for J := 0 to Sub.Count - 1 do
      begin
        E.History[J].When := Sub.Objects[J].Strings['when'];
        E.History[J].Field := Sub.Objects[J].Strings['field'];
        E.History[J].Value := Sub.Objects[J].Strings['value'];
      end;
      E.Programs := Texts(O, 'programs');
      Sub := ArrayOf(O, 'attachments');
      SetLength(E.Attachments, Sub.Count);
      for J := 0 to Sub.Count - 1 do
      begin
        X := Sub.Objects[J];
        E.Attachments[J].ID := X.Strings['id'];
        E.Attachments[J].Name := X.Strings['name'];
        E.Attachments[J].Key := X.Strings['key'];
        E.Attachments[J].Sha256 := X.Strings['sha256'];
        E.Attachments[J].Added := X.Strings['added'];
        E.Attachments[J].Size := X.Int64s['size'];
      end;
    end;
  finally
    Data.Free;
    Parser.Free;
    None.Free;
  end;
end;

{$IFNDEF ANDROID}
// The first format was the rows as CSV, encrypted without a check on damage.
procedure TVault.FromOldFormat(const Data: TBytes; const Password: string);
var
  Text: string;
  Import: TLastPassImport;
  I: integer;
begin
  Text := BytesToText(OpenFirstVault(Data, Password));
  Import := TLastPassImport.Create;
  try
    try
      if Trim(Text) <> '' then
        Import.ReadText(Text);
    except
      // now and then a wrong password gets past the old format's decryption
      on Exception do
        raise EVaultLocked.Create('That is not the master password.');
    end;
    for I := 0 to Import.Count - 1 do
      Add(Import.MakeEntry(I));
  finally
    Import.Free;
  end;
end;
{$ENDIF}

procedure TVault.TakeFrom(Fresh: TVault);
var
  KeepEntries: TVaultEntries;
begin
  KeepEntries := FEntries;
  FEntries := Fresh.FEntries;
  Fresh.FEntries := KeepEntries;
  FTombstones := Fresh.FTombstones;
  FDeadBlobs := Fresh.FDeadBlobs;
  FShared := Fresh.FShared;
  FSharedGone := Fresh.FSharedGone;
  FIsShared := Fresh.FIsShared;
  FLookups.Assign(Fresh.FLookups);
  Made := Fresh.Made;
  FQuiet := Fresh.FQuiet;
  Revision := Fresh.Revision;
  FIcons.Assign(Fresh.FIcons);
  FIsOldFormat := Fresh.FIsOldFormat;
  FLock := Fresh.FLock;
  FKeyed := Fresh.FKeyed;
  FVaultID := Fresh.FVaultID;
  FSeen := Fresh.FSeen;
  FindChanges;
  // here and not while saving, as entries are in use then
  DropExpired;
end;

procedure TVault.Load(const APassword: string);
var
  Data: TBytes;
  Fresh: TVault;
  ALock: TVaultLock;
  Weak: boolean;
begin
  Data := ReadFileBytes(FFileName);
  if IsSealedVault(Data) and not IsPasswordVault(Data) then
  begin
    ALock := ReadLock(Data);
    UnlockWithPassword(ALock, APassword);
    Weak := Strengthen(ALock, APassword) or IsSingleVault(Data);
    LoadSealed(Data, ALock);
    FIsOldFormat := Weak;
    Exit;
  end;
  if IsNewerVault(Data) then
    raise EVaultError.Create('This vault was saved by a newer Agneta. Update Agneta here first.');
  // read into a second vault, so a failure leaves this one as it is
  Fresh := TVault.Create(FFileName);
  try
    if IsPasswordVault(Data) then
      Fresh.FromJson(BytesToText(OpenPasswordVault(Data, APassword)))
    else
    {$IFDEF ANDROID}
      raise EVaultError.Create('The computer has to save this vault once more.');
      {$ELSE}
      Fresh.FromOldFormat(Data, APassword);
    {$ENDIF}
    Fresh.FIsOldFormat := True;
    Fresh.FSeen := Sha256Hex(Data);
    Fresh.FLock := NewLock(APassword);
    TakeFrom(Fresh);
  finally
    Fresh.Free;
  end;
end;

procedure TVault.LoadSealed(const Data: TBytes; const ALock: TVaultLock);
var
  Fresh: TVault;
begin
  Fresh := TVault.Create(FFileName);
  try
    Fresh.FromJson(BytesToText(OpenVault(Data, ALock)));
    Fresh.FLock := ALock;
    Fresh.FSeen := Sha256Hex(Data);
    TakeFrom(Fresh);
  finally
    Fresh.Free;
  end;
end;

procedure TVault.LoadWithKey(Index: integer; const Secret: TBytes);
var
  Data: TBytes;
  ALock: TVaultLock;
  Weak: boolean;
begin
  Data := ReadFileBytes(FFileName);
  ALock := ReadLock(Data);
  if (Index < 0) or (Index > High(ALock.Keys)) then
    raise EVaultLocked.Create('The security key does not open this vault.');
  Weak := UnlockWithKey(ALock, Index, Secret) or IsSingleVault(Data);
  LoadSealed(Data, ALock);
  FIsOldFormat := Weak;
end;

procedure TVault.Reload;
var
  Data: TBytes;
begin
  Data := ReadFileBytes(FFileName);
  TakeSealed(Data, Sha256Hex(Data));
end;

function TVault.LockInFile: TVaultLock;
var
  Data: TBytes;
begin
  Result := Default(TVaultLock);
  Data := ReadFileBytes(FFileName);
  if IsSealedVault(Data) and not IsPasswordVault(Data) then
    Result := ReadLock(Data);
end;

function TVault.IsPassword(const Value: string): boolean;
var
  Test: TVaultLock;
begin
  Test := FLock;
  try
    UnlockWithPassword(Test, Value);
    Result := SameBytes(Test.DataKey, FLock.DataKey);
  except
    on EVaultLocked do
      Result := False;
  end;
end;

procedure TVault.SetPassword(const Value: string);
begin
  FLock := NewLock(Value);
  FKeyed := UtcStamp;
end;

procedure TVault.DropExpired;
var
  I: integer;
begin
  for I := FEntries.Count - 1 downto 0 do
    if (FEntries[I].Deleted <> '') and OlderThan(FEntries[I].Deleted, TrashDays) then
      Purge(FEntries[I]);
end;

procedure TVault.Purge(Entry: TVaultEntry);
var
  I: integer;
  M: TMark;
begin
  if Entry = nil then
  begin
    for I := FEntries.Count - 1 downto 0 do
      if FEntries[I].Deleted <> '' then
        Purge(FEntries[I]);
    Exit;
  end;
  if Entry.Deleted = '' then
    raise EVaultError.Create('Only a deleted entry can be removed for good.');
  for I := High(Entry.Attachments) downto 0 do
    RemoveAttachment(Entry, I);
  M.ID := Entry.ID;
  M.When := Entry.Deleted;
  Insert(M, FTombstones, Length(FTombstones));
  FEntries.Remove(Entry);
end;

function TVault.HasTombstone(const ID: string): boolean;
begin
  Result := MarkOf(ID, FTombstones) >= 0;
end;

function TVault.SharedIndex(const ID: string): integer;
begin
  Result := High(FShared);
  while (Result >= 0) and (FShared[Result].ID <> ID) do
    Dec(Result);
end;

procedure TVault.AddShared(const Group: TSharedGroup);
var
  G: TSharedGroup;
begin
  if (Length(Group.ID) <> 32) or (Length(Group.Key) <> 32) then
    raise EVaultError.Create('That is not a shared group.');
  if FIsShared then
    raise EVaultError.Create('A shared group keeps no keys of other groups.');
  if SharedIndex(Group.ID) >= 0 then
    raise EVaultError.Create('This vault has that shared group already.');
  // one that was let go of does not come back
  if MarkOf(Group.ID, FSharedGone) >= 0 then
    raise EVaultError.Create('That shared group was removed from this vault. Its owner has to share it anew.');
  G := Group;
  G.Key := Copy(Group.Key, 0, Length(Group.Key));
  G.When := UtcStamp;
  Insert(G, FShared, Length(FShared));
end;

procedure TVault.DropShared(const ID: string);
var
  I: integer;
  M: TMark;
begin
  I := SharedIndex(ID);
  if I < 0 then
    Exit;
  FillChar(FShared[I].Key[0], Length(FShared[I].Key), 0);
  Delete(FShared, I, 1);
  M.ID := ID;
  M.When := UtcStamp;
  Insert(M, FSharedGone, Length(FSharedGone));
end;

procedure TVault.LoadShared(const Key: TBytes);
var
  Data: TBytes;
  ALock: TVaultLock;
begin
  Data := ReadFileBytes(FFileName);
  ALock := ReadLock(Data);
  ALock.DataKey := Copy(Key, 0, Length(Key));
  LoadSealed(Data, ALock);
end;

procedure TVault.MoveTo(Entry: TVaultEntry; Target: TVault);
var
  Moved: TVaultEntry;
  M: TMark;
  I: integer;
begin
  if FEntries.IndexOf(Entry) < 0 then
    raise EVaultError.Create('The entry is not in this vault.');
  if (Target = Self) or (Target.FVaultID = FVaultID) then
    raise EVaultError.Create('The entry is there already.');
  if Entry.Deleted <> '' then
    raise EVaultError.Create('Take the entry out of the trash first.');
  if Target.Find(Entry.ID) <> nil then
    raise EVaultError.Create('The entry is there already.');
  Moved := TVaultEntry.Create;
  Moved.CopyFrom(Entry);
  // newer than any mark it left there before
  Moved.Touch('');
  I := MarkOf(Moved.ID, Target.FTombstones);
  if I >= 0 then
    Delete(Target.FTombstones, I, 1);
  Target.Add(Moved);
  // gone here as if it had been deleted for good, but its files stay: the
  // entry still names them where it is now
  M.ID := Entry.ID;
  M.When := Moved.Modified;
  Insert(M, FTombstones, Length(FTombstones));
  FEntries.Remove(Entry);
end;

function TVault.DaysLeft(Entry: TVaultEntry): integer;
begin
  Result := Max(0, Trunc(StampToUtc(Entry.Deleted) + TrashDays - LocalTimeToUniversal(Now)));
end;

// An icon would tell of a site that is in no entry anymore.
procedure TVault.DropIcons;
var
  Hosts: TStringList;
  Entry: TVaultEntry;
  I: integer;
begin
  Hosts := TStringList.Create;
  try
    Hosts.Sorted := True;
    Hosts.Duplicates := dupIgnore;
    for Entry in FEntries do
      Hosts.Add(HostOf(Entry[efURL]));
    for I := FIcons.Count - 1 downto 0 do
      if Hosts.IndexOf(FIcons.Names[I]) < 0 then
        FIcons.Delete(I);
  finally
    Hosts.Free;
  end;
end;

// Files of removed attachments go once no backup can name them anymore. The
// backup from the day of the removal may still do that.
procedure TVault.DropDeadBlobs(const OldestBackup: string);
var
  I: integer;
begin
  for I := High(FDeadBlobs) downto 0 do
    if OlderThan(FDeadBlobs[I].When, DeadBlobDays) and ((OldestBackup = '') or (FormatDateTime('yyyymmdd', StampToUtc(FDeadBlobs[I].When) + 2) < OldestBackup)) then
    begin
      DeleteFile(BlobFile(FDeadBlobs[I].ID));
      Delete(FDeadBlobs, I, 1);
    end;
end;

procedure TVault.BackUp(const Data: TBytes);
var
  Target: string;
begin
  if not ForceDirectories(BackupDir) then
    raise EVaultError.CreateFmt('The folder %s could not be made.', [BackupDir]);
  Target := FormatDateTime('yyyymmdd"-"hhnnsszzz', Now);
  if IsSealedVault(Data) then
    Target := BackupDir + BackupPrefix + Target
  else
    Target := BackupDir + 'first-format-' + Target;  // never pruned
  WriteFileSafely(Target, Data);
end;

// Returns the day of the oldest one that stays, yyyymmdd.
function TVault.PruneBackups: string;
var
  Names: TStringList;
  Found: TSearchRec;
  I: integer;
  Day, LastDay, OldestDay: string;
begin
  Result := '';
  Names := TStringList.Create;
  try
    if FindFirst(BackupDir + BackupPrefix + '*', 0, Found) = 0 then
    begin
      repeat
        // vault-yyyymmdd-hhnnsszzz
        if Length(Found.Name) = 24 then
          Names.Add(Found.Name);
      until FindNext(Found) <> 0;
      FindClose(Found);
    end;
    Names.Sort;
    OldestDay := FormatDateTime('yyyymmdd', Now - BackupDays);
    LastDay := '';
    // newest first; the last one of each day is the one that stays
    for I := Names.Count - 1 downto 0 do
    begin
      Day := Copy(Names[I], Length(BackupPrefix) + 1, 8);
      if (Names.Count - I > BackupsKept) and ((Day = LastDay) or (Day < OldestDay)) then
        DeleteFile(BackupDir + Names[I])
      else
        Result := Day;
      LastDay := Day;
    end;
  finally
    Names.Free;
  end;
end;

procedure TVault.AllowOverwrite;
begin
  FSeen := '';
end;

function TVault.Sealed: TBytes;
begin
  Result := SealVault(BytesOf(ToJson), FLock);
end;

function NewSharedVault(const Name: string; out Group: TSharedGroup): TBytes;
var
  V: TVault;
begin
  Group := Default(TSharedGroup);
  V := TVault.Create('');
  try
    // the format wants a password part: this one is random, and nobody keeps it
    V.Password := BytesToHex(RandomBytes(32));
    V.FIsShared := True;
    V.Revision := 1;
    Group.ID := V.VaultID;
    Group.Name := Name;
    Group.Key := Copy(V.Lock.DataKey, 0, Length(V.Lock.DataKey));
    Group.Mine := True;
    Result := V.Sealed;
  finally
    V.WipeKey;
    V.Free;
  end;
end;

procedure TVault.TakeSealed(const Data: TBytes; ASeen: string);
var
  ALock: TVaultLock;
  InFile: string;
begin
  ALock := ReadLock(Data);
  ALock.DataKey := FLock.DataKey;
  InFile := FKnown.Text;
  LoadSealed(Data, ALock);
  if ASeen <> FSeen then
    FKnown.Text := InFile;
  FSeen := ASeen;
end;

procedure TVault.ApplyChange(const Json: string);
var
  Data: TJSONData;
  O: TJSONObject;
  Entry: TVaultEntry;
  Field: TEntryField;
  IsNew: boolean;
  I: integer;
  Key: string;
begin
  Data := GetJSON(Json);
  try
    O := Data as TJSONObject;
    if (O.Get('made', '') <> '') or (O.Get('dropmade', '') <> '') then
    begin
      if O.Get('made', '') <> '' then
        AddMade(O.Strings['made'], O.Get('madefor', ''));
      for I := High(Made) downto 0 do
        if Made[I].Password = O.Get('dropmade', '') then
          Delete(Made, I, 1);
      Inc(Revision);
      Exit;
    end;
    if O.Get('purge', False) then
    begin
      Entry := nil;
      if O.Strings['id'] <> '' then
      begin
        Entry := Find(O.Strings['id']);
        if Entry = nil then
          raise EVaultError.Create('This entry is no longer there.');
      end;
      Purge(Entry);
      Inc(Revision);
      Exit;
    end;
    Entry := Find(O.Strings['id']);
    IsNew := O.Get('new', False);
    if IsNew then
    begin
      if (Entry <> nil) or (Length(HexToBytes(O.Strings['id'])) <> 16) then
        raise EVaultError.Create('The new entry has a bad ID.');
      Entry := Add(TVaultEntry.Create);
      Entry.ID := O.Strings['id'];
      Entry.Kind := KindNamed(O.Get('kind', ''));
    end
    else if Entry = nil then
      raise EVaultError.Create('This entry is no longer there.');
    for Field in TEntryField do
    begin
      Key := FieldKeys[Field];
      if O.IndexOfName(Key) < 0 then
        Continue;
      if IsNew then
        Entry.Fill(Field, O.Strings[Key])
      else
        Entry.Change(Field, O.Strings[Key]);
    end;
    if IsNew and (Entry[efPassword] <> '') then
      Entry.PasswordSet := Entry.Created;
    if O.Get(FavoritePart, Entry.Favorite) <> Entry.Favorite then
    begin
      Entry.Favorite := not Entry.Favorite;
      Entry.Touch(FavoritePart);
    end;
    Entry.AddProgram(O.Get('program', ''));
    Entry.RemoveProgram(O.Get('dropprogram', ''));
    if O.Get('trash', Entry.Deleted <> '') <> (Entry.Deleted <> '') then
      if Entry.Deleted = '' then
        MoveToTrash(Entry)
      else
        Restore(Entry);
    // a file attached on the phone, which sealed it with its own key
    if O.Find('attach') is TJSONObject then
      TakeAttachment(Entry, O.Objects['attach']);
    if O.Get('dropattach', '') <> '' then
      for I := High(Entry.Attachments) downto 0 do
        if Entry.Attachments[I].ID = O.Strings['dropattach'] then
          RemoveAttachment(Entry, I);
    Inc(Revision);
  finally
    Data.Free;
  end;
end;

// Merges the entries of Theirs. False when there was nothing new in them.
function TVault.TakeEntries(Theirs: TVault): boolean;
var
  Before: string;
  M: TMark;
  G: TSharedGroup;
  Entry, Mine: TVaultEntry;
  A: TAttachment;
  I: integer;
begin
  Before := ToJson;
  for M in Theirs.FDeadBlobs do
    if MarkOf(M.ID, FDeadBlobs) < 0 then
      Insert(M, FDeadBlobs, Length(FDeadBlobs));
  for M in Theirs.FTombstones do
  begin
    Mine := Find(M.ID);
    if Mine = nil then
    begin
      if not HasTombstone(M.ID) then
        Insert(M, FTombstones, Length(FTombstones));
    end
    else if Mine.Modified <= M.When then
    begin
      Mine.Deleted := M.When;
      Purge(Mine);
    end;
  end;
  // a group that was let go of anywhere is gone here too
  for M in Theirs.FSharedGone do
    if MarkOf(M.ID, FSharedGone) < 0 then
      Insert(M, FSharedGone, Length(FSharedGone));
  for G in Theirs.FShared do
    if not FIsShared and (SharedIndex(G.ID) < 0) then
      Insert(G, FShared, Length(FShared));
  for I := High(FShared) downto 0 do
    if MarkOf(FShared[I].ID, FSharedGone) >= 0 then
      Delete(FShared, I, 1);
  for Entry in Theirs.FEntries do
  begin
    Mine := Find(Entry.ID);
    if Mine = nil then
    begin
      I := MarkOf(Entry.ID, FTombstones);
      if I >= 0 then
      begin
        if Entry.Modified <= FTombstones[I].When then
          Continue;
        // changed there after it was deleted here, so it comes back
        Delete(FTombstones, I, 1);
        for A in Entry.Attachments do
          Revive(A);
      end;
      Mine := TVaultEntry.Create;
      Mine.CopyFrom(Entry);
      Add(Mine);
    end
    else
      Mine.TakeChanges(Entry);
    // their files stay on the computer they were added on
    for A in Entry.Attachments do
      if not Mine.HasAttachment(A.ID) then
        Insert(A, Mine.Attachments, Length(Mine.Attachments));
  end;
  for Entry in FEntries do
    for I := High(Entry.Attachments) downto 0 do
      if MarkOf(Entry.Attachments[I].ID, FDeadBlobs) >= 0 then
        // with the whole entry gone there, the one from here has won
        if Theirs.Find(Entry.ID) = nil then
          Revive(Entry.Attachments[I])
        else
          Delete(Entry.Attachments, I, 1);
  TakeMade(Theirs.Made);
  TakeQuiet(Theirs.FQuiet);
  for I := 0 to Theirs.FIcons.Count - 1 do
    if not IconAsked(Theirs.FIcons.Names[I]) then
      FIcons.Add(Theirs.FIcons[I]);
  // of two answers for one address the last one counts
  for I := 0 to Theirs.FLookups.Count - 1 do
    if FLookups.IndexOf(Theirs.FLookups[I]) < 0 then
      FLookups.Insert(0, Theirs.FLookups[I]);
  DropIcons;
  Result := ToJson <> Before;
end;

procedure TVault.TakeMade(const Theirs: TMadePasswords);
var
  New: TMadePassword;
  I: integer;
  IsKnown: boolean;
begin
  for New in Theirs do
  begin
    IsKnown := False;
    for I := 0 to High(Made) do
      IsKnown := IsKnown or ((Made[I].Password = New.Password) and (Made[I].Site = New.Site));
    if IsKnown then
      Continue;
    I := 0;
    while (I < Length(Made)) and (Made[I].When >= New.When) do
      Inc(I);
    Insert(New, Made, I);
  end;
  if Length(Made) > MadeKept then
    SetLength(Made, MadeKept);
end;

// The ways in that other computers made. Of two for the same one, Own is right
// here and any other there. Same is False when Theirs lacks one of mine.
function TakeKeys(var Mine: TVaultLock; const Theirs: TVaultLock; const Own: TOwnIDs; out Same: boolean): boolean;

  function IndexIn(const Lock: TVaultLock; const ID: TBytes): integer;
  begin
    Result := High(Lock.Keys);
    while (Result >= 0) and not SameBytes(Lock.Keys[Result].Credential, ID) do
      Dec(Result);
  end;

  function IsOwn(const ID: TBytes): boolean;
  var
    Mine: TBytes;
  begin
    Result := False;
    for Mine in Own do
      Result := Result or SameBytes(Mine, ID);
  end;

var
  Key: TSecurityKey;
  I: integer;
  Before: array of TSecurityKey;
begin
  Result := False;
  Before := Mine.Keys;
  Mine.Keys := Copy(Mine.Keys, 0, Length(Mine.Keys));
  for Key in Theirs.Keys do
  begin
    I := IndexIn(Mine, Key.Credential);
    if (I >= 0) and (SameBytes(Mine.Keys[I].Sealed, Key.Sealed) or IsOwn(Key.Credential)) then
      Continue;
    // a file holds only so many; the computer left out unlocks with the password
    if (I < 0) and (Length(Mine.Keys) >= MaxKeys) then
      Continue;
    if I < 0 then
      Insert(Key, Mine.Keys, Length(Mine.Keys))
    else
      Mine.Keys[I] := Key;
    Result := True;
  end;
  // recovery words replaced or taken away do not come back
  if KeepNewestWords(Mine) then
  begin
    Result := Length(Mine.Keys) <> Length(Before);
    for Key in Before do
    begin
      I := IndexIn(Mine, Key.Credential);
      Result := Result or (I < 0) or not SameBytes(Mine.Keys[I].Sealed, Key.Sealed);
    end;
  end;
  // the same password, perhaps sealed stronger
  Mine.Password := Theirs.Password;
  Same := True;
  for Key in Mine.Keys do
  begin
    I := IndexIn(Theirs, Key.Credential);
    Same := Same and (I >= 0) and SameBytes(Theirs.Keys[I].Sealed, Key.Sealed);
  end;
  // a file with old words in it is no file to keep
  for Key in Theirs.Keys do
    Same := Same and ((Key.Kind <> kkWords) or (IndexIn(Mine, Key.Credential) >= 0));
end;

function TVault.TakeChanges(const Data: TBytes; const Own: TOwnIDs; out Same: boolean; const APassword: string): boolean;
var
  Theirs: TVault;
  ALock: TVaultLock;
begin
  ALock := ReadLock(Data);
  // a shared group has one key and no password that anybody knows
  if (APassword = '') or FIsShared then
    ALock.DataKey := FLock.DataKey
  else
    UnlockWithPassword(ALock, APassword);
  Theirs := TVault.Create(FFileName);
  try
    Theirs.FromJson(BytesToText(OpenVault(Data, ALock)));
    // The own vault and a shared group never run into each other, whatever
    // file a sync brings: a shared one takes only a copy of itself.
    if (FIsShared or Theirs.FIsShared) and ((FIsShared <> Theirs.FIsShared) or (FVaultID = '') or (FVaultID <> Theirs.FVaultID)) then
      raise EOtherVault.Create('That is a different vault, not a copy of this one, so nothing was merged.');
    if (FVaultID <> '') and (Theirs.FVaultID <> '') and (FVaultID <> Theirs.FVaultID) then
      raise EOtherVault.Create('That is a different vault, not a copy of this one, so nothing was merged.');
    Result := TakeEntries(Theirs);
    // an old copy takes the ID of the other; two old ones get one now
    if FVaultID = '' then
    begin
      FVaultID := Theirs.FVaultID;
      // two copies from before there were IDs: from the key, so that every
      // computer that does this comes to the same one
      if FVaultID = '' then
        FVaultID := Copy(Sha256Hex(Concat(BytesOf('Agneta vault ID '), FLock.DataKey)), 1, 32);
      Result := True;
    end;
    if SameBytes(ALock.DataKey, FLock.DataKey) then
      Result := TakeKeys(FLock, ALock, Own, Same) or Result
    else
    begin
      // two master passwords: the one that was set last
      Same := Theirs.FKeyed > FKeyed;
      if Same then
      begin
        FLock := ALock;
        FKeyed := Theirs.FKeyed;
        Result := True;
      end;
    end;
    // with nothing of its own, this one can take their file as it is
    Same := Same and not Theirs.TakeEntries(Self) and (Theirs.FVaultID = FVaultID);
    // The number stays that of the file: theirs when that one is taken as it
    // is, and mine when there was nothing new and so nothing is saved.
    if Same then
      Revision := Theirs.Revision
    else if Result then
      Revision := Max(Revision, Theirs.Revision);
  finally
    Theirs.Free;
  end;
end;

procedure TVault.WipeKey;
begin
  if FLock.DataKey <> nil then
    FillChar(FLock.DataKey[0], Length(FLock.DataKey), 0);
  FLock.DataKey := nil;
end;

procedure TVault.Save(const Ready: TBytes);
var
  Data, OnDisk: TBytes;

  procedure CheckUnchanged;
  begin
    OnDisk := nil;
    if FileExists(FFileName) then
      OnDisk := ReadFileBytes(FFileName);
    if (FSeen <> '') and (OnDisk <> nil) and (Sha256Hex(OnDisk) <> FSeen) then
      raise EVaultChanged.Create('The vault file was changed by another program, such as a file sync service or a second Agneta.');
  end;

begin
  if FLock.DataKey = nil then
    raise EVaultError.Create('The vault has no master password.');
  CheckUnchanged;
  // what AllowOverwrite gave up is this file, not one that comes in now
  if OnDisk <> nil then
    FSeen := Sha256Hex(OnDisk);
  DropIcons;
  if Ready = nil then
    Inc(Revision);
  try
    Data := Ready;
    if Data = nil then
      Data := Sealed;
    if OnDisk <> nil then
      BackUp(OnDisk);
    // once more, as the backup took a moment
    CheckUnchanged;
    WriteFileSafely(FFileName, Data);
  except
    if Ready = nil then
      Dec(Revision);
    raise;
  end;
  FSeen := Sha256Hex(Data);
  FChanges := FindChanges;
  if FIsOldFormat then
    SealBlobsAgain;
  FIsOldFormat := False;
  DropDeadBlobs(PruneBackups);
end;

// Attachments from when they were sealed with one cipher.
procedure TVault.SealBlobsAgain;
var
  Entry: TVaultEntry;
  A: TAttachment;
  Data: TBytes;
begin
  for Entry in FEntries do
    for A in Entry.Attachments do
    try
      Data := ReadFileBytes(BlobFile(A.ID));
      if IsSingleBlob(Data) then
        WriteFileSafely(BlobFile(A.ID), SealBlob(OpenBlob(Data, HexToBytes(A.Key), A.ID), HexToBytes(A.Key), A.ID));
    except
      on Exception do ;   // it is still there as it was, and opens as before
    end;
end;

function TVault.RevisionText: string;
begin
  Result := Format('Revision %d · %s', [Revision, UpperCase(Copy(FSeen, 1, 4))]);
end;

// What is different from FKnown, and that is brought up to date.
function TVault.FindChanges: string;
const
  MostNames = 3;
type
  TChange = (chNew, chChanged, chDeleted, chGone);
const
  Words: array[TChange] of string = ('new', 'changed', 'in the trash', 'gone for good');
var
  Counts: array[TChange] of integer = (0, 0, 0, 0);
  Names: array[TChange] of string = ('', '', '', '');
  Change: TChange;
  Entry: TVaultEntry;
  Before: string;
  I: integer;
begin
  for Entry in FEntries do
  begin
    I := FKnown.IndexOfName(Entry.ID);
    Before := '';
    if I >= 0 then
    begin
      Before := FKnown.ValueFromIndex[I];
      FKnown.Delete(I);
    end;
    if Before = Entry.Modified then
      Continue;
    Change := chChanged;
    if Entry.Deleted <> '' then
      Change := chDeleted
    else if I < 0 then
      Change := chNew;
    Inc(Counts[Change]);
    if Counts[Change] <= MostNames then
      Names[Change] := Names[Change] + IfThen(Counts[Change] > 1, ', ') + Entry.Title;
  end;
  Counts[chGone] := FKnown.Count;
  Result := '';
  for Change in TChange do
    if Counts[Change] > 0 then
    begin
      Result := Result + IfThen(Result <> '', '; ') + Words[Change] + ': ' + Names[Change];
      if Names[Change] = '' then
        Result := Result + IntToStr(Counts[Change])
      else if Counts[Change] > MostNames then
        Result := Result + Format(' and %d more', [Counts[Change] - MostNames]);
    end;
  FKnown.Clear;
  for Entry in FEntries do
    FKnown.Add(Entry.ID + '=' + Entry.Modified);
end;

function TVault.Add(Entry: TVaultEntry): TVaultEntry;
begin
  FEntries.Add(Entry);
  Result := Entry;
end;

function TVault.IconOf(Entry: TVaultEntry): TBytes;
var
  Host: string;
begin
  Result := nil;
  Host := HostOf(Entry[efURL]);
  if Host <> '' then
    Result := BytesOf(DecodeStringBase64(FIcons.Values[Host]));
end;

function TVault.IconAsked(const Host: string): boolean;
begin
  Result := FIcons.IndexOfName(Host) >= 0;
end;

procedure TVault.SetIcon(const Host: string; const Icon: TBytes);
var
  Line: string;
  I: integer;
begin
  Line := Host + '=' + EncodeStringBase64(BytesToText(Icon));
  I := FIcons.IndexOfName(Host);
  if I >= 0 then
    FIcons[I] := Line
  else
    FIcons.Add(Line);
end;

function TVault.QuietSites: TStringArray;
var
  Q: TQuietSite;
begin
  Result := nil;
  for Q in FQuiet do
    if not Q.Off then
      Insert(Q.Host, Result, Length(Result));
end;

function TVault.SetQuietSite(const Host: string; Quiet: boolean): boolean;
var
  I: integer;
  New: TQuietSite;
begin
  Result := False;
  if Host = '' then
    Exit;
  New.Host := Host;
  New.When := UtcStamp;
  New.Off := not Quiet;
  for I := 0 to High(FQuiet) do
    if FQuiet[I].Host = Host then
    begin
      Result := FQuiet[I].Off = Quiet;
      if Result then
        FQuiet[I] := New;
      Exit;
    end;
  // one that was never on it need not be taken off
  Result := Quiet;
  if Result then
    Insert(New, FQuiet, Length(FQuiet));
end;

// Of two answers for one site the later one counts.
procedure TVault.TakeQuiet(const Theirs: TQuietSites);
var
  Q: TQuietSite;
  I: integer;
  Found: boolean;
begin
  for Q in Theirs do
  begin
    Found := False;
    for I := 0 to High(FQuiet) do
      if FQuiet[I].Host = Q.Host then
      begin
        Found := True;
        if Q.When > FQuiet[I].When then
          FQuiet[I] := Q;
      end;
    if not Found then
      Insert(Q, FQuiet, Length(FQuiet));
  end;
end;

procedure TVault.AddMade(const APassword, Site: string);
var
  New: TMadePassword;
begin
  // typed twice, for the box that asks to repeat it
  if (Made <> nil) and (Made[0].Password = APassword) and (Made[0].Site = Site) then
    Exit;
  New.Password := APassword;
  New.Site := Site;
  New.When := UtcStamp;
  Insert(New, Made, 0);
  if Length(Made) > MadeKept then
    SetLength(Made, MadeKept);
end;

function TVault.LoginWith(const APassword: string): TVaultEntry;
begin
  for Result in FEntries do
    if (Result.Deleted = '') and (Result[efPassword] = APassword) then
      Exit;
  Result := nil;
end;

function TVault.Find(const ID: string): TVaultEntry;
var
  E: TVaultEntry;
begin
  for E in FEntries do
    if E.ID = ID then
      Exit(E);
  Result := nil;
end;

procedure TVault.MoveToTrash(Entry: TVaultEntry);
begin
  Entry.Touch(DeletedPart);
  Entry.Deleted := Entry.Modified;
end;

procedure TVault.Restore(Entry: TVaultEntry);
begin
  Entry.Touch(DeletedPart);
  Entry.Deleted := '';
end;

function TVault.LiveCount: integer;
var
  E: TVaultEntry;
begin
  Result := 0;
  for E in FEntries do
    if E.Deleted = '' then
      Inc(Result);
end;

procedure TVault.Attach(Entry: TVaultEntry; const SourceFile: string);
var
  A: TAttachment;
  Data, Key: TBytes;
begin
  Data := ReadFileBytes(SourceFile, MaxAttachmentSize);
  Key := RandomBytes(32);
  A.ID := RandomID;
  A.Name := ExtractFileName(SourceFile);
  A.Key := BytesToHex(Key);
  A.Sha256 := Sha256Hex(Data);
  A.Added := UtcStamp;
  A.Size := Length(Data);
  if not ForceDirectories(AttachmentDir) then
    raise EVaultError.CreateFmt('The folder %s could not be made.', [AttachmentDir]);
  WriteFileSafely(BlobFile(A.ID), SealBlob(Data, Key, A.ID));
  Insert(A, Entry.Attachments, Length(Entry.Attachments));
  // read back through the same way it will be read later
  try
    AttachmentData(Entry, High(Entry.Attachments));
  except
    Delete(Entry.Attachments, High(Entry.Attachments), 1);
    DeleteFile(BlobFile(A.ID));
    raise;
  end;
  Entry.Touch('');
end;

function TVault.AttachmentData(Entry: TVaultEntry; Index: integer): TBytes;
var
  A: TAttachment;
begin
  A := Entry.Attachments[Index];
  if not FileExists(BlobFile(A.ID)) then
    raise EVaultError.CreateFmt('The file for "%s" is not in %s. If it was added on another computer, it is there.', [A.Name, AttachmentDir]);
  Result := OpenBlob(ReadFileBytes(BlobFile(A.ID)), HexToBytes(A.Key), A.ID);
  if Sha256Hex(Result) <> A.Sha256 then
    raise EVaultError.CreateFmt('The file for "%s" is damaged.', [A.Name]);
end;

// A card made of a note has the files of that note, which is in the trash then.
// So a file is given up only when no entry has it any more.
procedure TVault.RemoveAttachment(Entry: TVaultEntry; Index: integer);
var
  M: TMark;
  Other: TVaultEntry;
  I: integer;
  Needed: boolean;
begin
  M.ID := Entry.Attachments[Index].ID;
  M.When := UtcStamp;
  Delete(Entry.Attachments, Index, 1);
  Entry.Touch('');
  Needed := False;
  for Other in FEntries do
    for I := High(Other.Attachments) downto 0 do
      if Other.Attachments[I].ID = M.ID then
        // taken out of a card, it does not stay behind in the trash
        if (Entry.Deleted = '') and (Other.Deleted <> '') then
          Delete(Other.Attachments, I, 1)
        else
          Needed := True;
  // a backup may still name the file, so it is deleted later
  if not Needed then
    Insert(M, FDeadBlobs, Length(FDeadBlobs));
end;

// Its file is needed again.
procedure TVault.Revive(const Attachment: TAttachment);
var
  I: integer;
begin
  I := MarkOf(Attachment.ID, FDeadBlobs);
  if I >= 0 then
    Delete(FDeadBlobs, I, 1);
end;

procedure TVault.TakeAttachment(Entry: TVaultEntry; From: TJSONObject);
var
  A: TAttachment;
begin
  A.ID := From.Get('id', '');
  A.Name := ExtractFileName(From.Get('name', ''));
  A.Key := LowerCase(From.Get('key', ''));
  A.Sha256 := LowerCase(From.Get('sha256', ''));
  A.Size := From.Get('size', int64(-1));
  A.Added := UtcStamp;
  BlobFile(A.ID);   // raises for a bad one
  if (A.Name = '') or (Length(HexToBytes(A.Key)) <> 32) or (Length(HexToBytes(A.Sha256)) <> 32) or (A.Size < 0) or (A.Size > MaxAttachmentSize) then
    raise EVaultError.Create('The new file is described wrong.');
  if Entry.HasAttachment(A.ID) then
    Exit;
  Insert(A, Entry.Attachments, Length(Entry.Attachments));
  Revive(A);
  Entry.Touch('');
end;

procedure TVault.PutBackAttachment(Entry: TVaultEntry; Index: integer; const Attachment: TAttachment);
begin
  Insert(Attachment, Entry.Attachments, Index);
  Revive(Attachment);
end;

end.
