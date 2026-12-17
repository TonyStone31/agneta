unit SitePictures;

{$mode ObjFPC}{$H+}

// The icons of the sites in the vault: asks for those that are missing, one
// site after the other, and keeps them ready for drawing.

interface

uses
  Classes, SysUtils, Graphics, VaultStore, SiteIcon;

type

  { TSitePictures }

  TSitePictures = class
  private
    FVault: TVault;            // the one the thread asks for
    FThread: TIconThread;
    FTried: TStringList;       // sites asked since the start
    FReady: TStringList;       // the pictures by site, as they are drawn
    FUnsaved: boolean;
    FOnFound, FOnDone: TNotifyEvent;
    procedure IconFound(const Host: string; const Png: TBytes; Answered: boolean; StillToCome: integer);
  public
    constructor Create;
    destructor Destroy; override;
    // Asks the sites no icon is known of. Each is asked itself.
    procedure Ask(Vault: TVault);
    // Before the vault goes away.
    procedure Stop;
    // Nil when there is none.
    function PictureOf(Vault: TVault; Entry: TVaultEntry): TGraphic;
    // They are made again from the vault when they are drawn.
    procedure Clear;
    // Some came into the vault since it was saved.
    property Unsaved: boolean read FUnsaved write FUnsaved;
    property OnFound: TNotifyEvent read FOnFound write FOnFound;
    // After the last one.
    property OnDone: TNotifyEvent read FOnDone write FOnDone;
  end;

implementation

uses
  ChangePage, SiteMatch;

constructor TSitePictures.Create;
begin
  FTried := TStringList.Create;
  FReady := TStringList.Create;
  FReady.Sorted := True;
  FReady.OwnsObjects := True;
end;

destructor TSitePictures.Destroy;
begin
  Stop;
  FTried.Free;
  FReady.Free;
  inherited Destroy;
end;

procedure TSitePictures.Ask(Vault: TVault);
var
  Entry: TVaultEntry;
  Hosts: TStringArray;
  Host: string;
begin
  if FThread <> nil then
    Exit;
  Hosts := nil;
  for Entry in Vault.Entries do
  begin
    Host := HostOf(Entry[efURL]);
    if (Entry.Deleted <> '') or not IsPublicName(Host) or Vault.IconAsked(Host) or (FTried.IndexOf(Host) >= 0) then
      Continue;
    FTried.Add(Host);
    Insert(Host, Hosts, Length(Hosts));
  end;
  if Hosts = nil then
    Exit;
  FVault := Vault;
  FThread := TIconThread.Create(Hosts, @IconFound);
end;

procedure TSitePictures.Stop;
begin
  if FThread = nil then
    Exit;
  FThread.Forget;
  FThread := nil;
  // those that were not reached are asked the next time
  FTried.Clear;
end;

procedure TSitePictures.IconFound(const Host: string; const Png: TBytes; Answered: boolean; StillToCome: integer);
begin
  if StillToCome = 0 then
    FThread := nil;
  if Answered then
  begin
    FVault.SetIcon(Host, Png);
    FUnsaved := True;
    Clear;
    FOnFound(Self);
  end;
  if StillToCome = 0 then
    FOnDone(Self);
end;

procedure TSitePictures.Clear;
begin
  FReady.Clear;
end;

function TSitePictures.PictureOf(Vault: TVault; Entry: TVaultEntry): TGraphic;
var
  Host: string;
  Data: TBytes;
  Input: TBytesStream;
  I: integer;
begin
  Result := nil;
  Host := HostOf(Entry[efURL]);
  if Host = '' then
    Exit;
  I := FReady.IndexOf(Host);
  if I >= 0 then
    Exit(TGraphic(FReady.Objects[I]));
  Data := Vault.IconOf(Entry);
  if Data <> nil then
  begin
    Result := TPortableNetworkGraphic.Create;
    Input := TBytesStream.Create(Data);
    try
      try
        Result.LoadFromStream(Input);
      except
        FreeAndNil(Result);
      end;
    finally
      Input.Free;
    end;
  end;
  FReady.AddObject(Host, Result);
end;

end.
