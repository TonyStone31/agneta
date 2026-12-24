unit PhoneList;

{$mode ObjFPC}{$H+}

// The phones this computer knows, and how it stands with each of them. Every
// phone has a file of its own beside the vault: phone.key, phone-<ID>.key.

interface

uses
  Classes, SysUtils, PhoneLink, PhoneJob, VaultStore;

type

  { TPeer }

  TPeer = class
  private
    FFileName: string;
  public
    Phone: TPhone;
    SendAt: QWord;       // when it is called, or 0
    Merged: TBytes;      // SHA-256 of its file whose changes are in the vault now
    Unread: TBytes;      // SHA-256 of its file that cannot be merged here; not fetched again
    UnreadNote: string;  // and why not
    Has: string;         // the revision that arrived, or '' before the first call
    Note: string;        // what came of the last call, when it is not in sync
    App: string;         // the version of its app, 0 for an old one, '' not known
    AppNote: string;
    LastSync: double;
    LastUnlock: double;
    Near: TNearJob;      // the line that stays open while the phone is near
    NearAt: QWord;
    destructor Destroy; override;
    function IsNear: boolean;
    procedure HangUp;
    // After a new pairing, or once the vault has another key.
    procedure StartOver;
  end;

  { TPeers }

  TPeers = class
  private
    FFolder: string;
    FItems: array of TPeer;
    function GetItem(Index: integer): TPeer;
    function GetState: string;
    procedure SetState(const Value: string);
  public
    constructor Create(const AFolder: string);
    destructor Destroy; override;
    function Count: integer;
    // Nil when there is none.
    function Find(const ID: TBytes): TPeer;
    // Remembers a phone after a pairing, in the place of what was known of it.
    function Keep(const APhone: TPhone): TPeer;
    procedure Drop(Peer: TPeer);
    // The name is this computer's own for the phone; the phone is not told.
    procedure Rename(Peer: TPeer; const AName: string);
    // When all of them are called.
    procedure SendAll(At: QWord);
    procedure ForgetMerged;
    // The one whose call is due, those that are near first, or nil.
    function NextDue(Now: QWord): TPeer;
    function AnyNear(Other: TPeer = nil): boolean;
    function IDs: TOwnIDs;
    function Phones: TPhones;
    // The near ones first, then the one that opened the vault last.
    function ByUse: TPhones;
    property Items[Index: integer]: TPeer read GetItem; default;
    // Last sync, last unlock and app version of each, for the settings.
    property State: string read GetState write SetState;
  end;

implementation

uses
  VaultCrypt;

  { TPeer }

destructor TPeer.Destroy;
begin
  HangUp;
  inherited Destroy;
end;

function TPeer.IsNear: boolean;
begin
  Result := (Near <> nil) and Near.Held;
end;

procedure TPeer.HangUp;
begin
  Near.Drop;
  Near := nil;
end;

procedure TPeer.StartOver;
begin
  SendAt := 0;
  Merged := nil;
  Unread := nil;
  UnreadNote := '';
  Has := '';
  Note := '';
  App := '';
  AppNote := '';
  LastSync := 0;
end;

{ TPeers }

constructor TPeers.Create(const AFolder: string);
var
  Found: TSearchRec;
  Names: TStringList;
  Name: string;
  APhone: TPhone;
  Peer: TPeer;
begin
  FFolder := AFolder;
  Names := TStringList.Create;
  try
    if FindFirst(FFolder + 'phone*.key', faAnyFile, Found) = 0 then
    try
      repeat
        if Found.Attr and faDirectory = 0 then
          Names.Add(Found.Name);
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
    Names.Sort;
    for Name in Names do
      if LoadPhone(FFolder + Name, APhone) and (Find(APhone.ID) = nil) then
      begin
        Peer := TPeer.Create;
        Peer.FFileName := FFolder + Name;
        Peer.Phone := APhone;
        Insert(Peer, FItems, Length(FItems));
      end;
  finally
    Names.Free;
  end;
end;

destructor TPeers.Destroy;
var
  Peer: TPeer;
begin
  for Peer in FItems do
    Peer.Free;
  inherited Destroy;
end;

function TPeers.GetItem(Index: integer): TPeer;
begin
  Result := FItems[Index];
end;

function TPeers.Count: integer;
begin
  Result := Length(FItems);
end;

function TPeers.Find(const ID: TBytes): TPeer;
begin
  for Result in FItems do
    if SameBytes(Result.Phone.ID, ID) then
      Exit;
  Result := nil;
end;

function TPeers.Keep(const APhone: TPhone): TPeer;
var
  I: integer;
  FileName: string;
begin
  Result := Find(APhone.ID);
  if Result <> nil then
    FileName := Result.FFileName
  else
    FileName := FFolder + 'phone-' + BytesToHex(APhone.ID) + '.key';
  // nothing changes here when this fails
  SavePhone(FileName, APhone);
  if Result = nil then
  begin
    Result := TPeer.Create;
    Result.FFileName := FileName;
    Insert(Result, FItems, Length(FItems));
  end;
  Result.HangUp;
  Result.StartOver;
  Result.Phone := APhone;
  // the same phone under an ID from before
  for I := High(FItems) downto 0 do
    if (FItems[I] <> Result) and (APhone.Address <> '') and SameText(FItems[I].Phone.Address, APhone.Address) then
      Drop(FItems[I]);
end;

procedure TPeers.Drop(Peer: TPeer);
var
  I: integer;
begin
  for I := High(FItems) downto 0 do
    if FItems[I] = Peer then
    begin
      DeleteFile(Peer.FFileName);
      Delete(FItems, I, 1);
      Peer.Free;
      Exit;
    end;
end;

procedure TPeers.Rename(Peer: TPeer; const AName: string);
var
  Renamed: TPhone;
begin
  Renamed := Peer.Phone;
  Renamed.Name := CleanName(AName);
  // nothing changes here when this fails
  SavePhone(Peer.FFileName, Renamed);
  Peer.Phone := Renamed;
end;

procedure TPeers.SendAll(At: QWord);
var
  Peer: TPeer;
begin
  for Peer in FItems do
    Peer.SendAt := At;
end;

procedure TPeers.ForgetMerged;
var
  Peer: TPeer;
begin
  for Peer in FItems do
    Peer.Merged := nil;
end;

function TPeers.NextDue(Now: QWord): TPeer;
var
  Peer: TPeer;
begin
  Result := nil;
  for Peer in FItems do
  begin
    if (Peer.SendAt = 0) or (Now < Peer.SendAt) then
      Continue;
    if (Result = nil) or (Peer.IsNear and not Result.IsNear) or ((Peer.IsNear = Result.IsNear) and (Peer.SendAt < Result.SendAt)) then
      Result := Peer;
  end;
end;

function TPeers.AnyNear(Other: TPeer): boolean;
var
  Peer: TPeer;
begin
  Result := False;
  for Peer in FItems do
    Result := Result or ((Peer <> Other) and Peer.IsNear);
end;

function TPeers.IDs: TOwnIDs;
var
  Peer: TPeer;
begin
  Result := nil;
  for Peer in FItems do
    Insert(Peer.Phone.ID, Result, Length(Result));
end;

function TPeers.Phones: TPhones;
var
  Peer: TPeer;
begin
  Result := nil;
  for Peer in FItems do
    Insert(Peer.Phone, Result, Length(Result));
end;

function TPeers.ByUse: TPhones;
var
  Order: array of TPeer;
  Peer: TPeer;
  I: integer;
begin
  Order := nil;
  for Peer in FItems do
  begin
    I := 0;
    while (I < Length(Order)) and ((Order[I].IsNear and not Peer.IsNear) or ((Order[I].IsNear = Peer.IsNear) and (Order[I].LastUnlock >= Peer.LastUnlock))) do
      Inc(I);
    Insert(Peer, Order, I);
  end;
  Result := nil;
  for Peer in Order do
    Insert(Peer.Phone, Result, Length(Result));
end;

// ID,sync,unlock,app for each, with a space between two phones.
function TPeers.GetState: string;
var
  Peer: TPeer;
  Dots: TFormatSettings;
begin
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  Result := '';
  for Peer in FItems do
    Result := Result + Format('%s,%s,%s,%s ', [BytesToHex(Peer.Phone.ID), FloatToStr(Peer.LastSync, Dots), FloatToStr(Peer.LastUnlock, Dots), Peer.App]);
  Result := Trim(Result);
end;

procedure TPeers.SetState(const Value: string);
var
  Line: string;
  Parts: TStringArray;
  Peer: TPeer;
  Dots: TFormatSettings;
begin
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  for Line in Value.Split([' ']) do
  begin
    Parts := Line.Split([',']);
    if Length(Parts) <> 4 then
      Continue;
    for Peer in FItems do
      if SameText(BytesToHex(Peer.Phone.ID), Parts[0]) then
      begin
        Peer.LastSync := StrToFloatDef(Parts[1], 0, Dots);
        Peer.LastUnlock := StrToFloatDef(Parts[2], 0, Dots);
        Peer.App := Parts[3];
      end;
  end;
end;

end.
