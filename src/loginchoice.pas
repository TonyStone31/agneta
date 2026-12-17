unit LoginChoice;

{$mode ObjFPC}{$H+}

// Which logins of the vault go with a web page or a program. It only reads the
// vault, but for OfferAtSite.

interface

uses
  VaultStore, LoginWatch, frmloginpopupu;

// The entries for a login box, the best first. On a web page only the address
// decides, and without one nothing is offered: a fake page can have any title.
// In other programs it is the logins used there before.
function LoginsFor(Vault: TVault; const Field: TLoginField; const ProgramName: string): TPopupRows;
// Those that make the digits of an authenticator for this page.
function CodesFor(Vault: TVault; const URL: string): TPopupRows;
// Those that could keep the key of one, as they have none yet.
function WithoutCode(Vault: TVault; const URL: string): TPopupRows;

// Whether the entry is for the site of that page.
function BelongsTo(Entry: TVaultEntry; const URL: string): boolean;
// The login is offered at this site from now on, whatever address it is kept
// with. False when it was already.
function OfferAtSite(Entry: TVaultEntry; const Host: string): boolean;

// The login in the vault that this is, or nil.
function LoginOf(Vault: TVault; const URL, UserName: string): TVaultEntry;
// The same for what was typed into a page. Without a user name it may be any of
// those known there.
function KnownLogin(Vault: TVault; const Login: TTypedLogin): TVaultEntry;

// A password made for this site lately that is in no login yet, or -1.
function MadeHere(Vault: TVault; const Host: string): integer;

implementation

uses
  SysUtils, DateUtils, OneTimeCode, SiteMatch;

const
  // before a site in the list of programs a login is offered in
  SiteKey = 'site:';

function BelongsTo(Entry: TVaultEntry; const URL: string): boolean;
begin
  Result := (Entry.Deleted = '') and (Entry.Kind = ekLogin) and not OtherPort(URL, Entry[efURL]) and ((SiteScore(HostOf(URL), HostOf(Entry[efURL])) > 0) or
    Entry.UsedIn(SiteKey + HostOf(URL)));
end;

function OfferAtSite(Entry: TVaultEntry; const Host: string): boolean;
begin
  Result := Entry.AddProgram(SiteKey + Host);
end;

function LoginsFor(Vault: TVault; const Field: TLoginField; const ProgramName: string): TPopupRows;
const
  MostRows = 5;
var
  Entry: TVaultEntry;
  Scores: array of integer;
  Host, Saved: string;
  Score, I: integer;

  function RowOf(E: TVaultEntry; const Note: string): TPopupRow;
  begin
    Result.ID := E.ID;
    Result.Command := pcNone;
    Result.Title := E.Title;
    Result.Detail := E[efUsername];
    if Result.Detail = '' then
      Result.Detail := '(no user name)';
    Result.Detail := Result.Detail + Note;
  end;

begin
  Result := nil;
  Scores := nil;
  if Field.URL <> '' then
  begin
    Host := HostOf(Field.URL);
    for Entry in Vault.Entries do
    begin
      if (Entry.Deleted <> '') or (Entry.Kind <> ekLogin) then
        Continue;
      Saved := HostOf(Entry[efURL]);
      Score := SiteScore(Host, Saved) * 2;
      // said yes to for this site before
      if (Score = 0) and Entry.UsedIn(SiteKey + Host) then
        Score := 2;
      if (Score = 0) or LostEncryption(Field.URL, Entry[efURL]) or OtherPort(Field.URL, Entry[efURL]) then
        Continue;
      if Entry.Favorite then
        Inc(Score);
      I := Length(Result);
      while (I > 0) and (Scores[I - 1] < Score) do
        Dec(I);
      Insert(Score, Scores, I);
      // a login saved for a neighbor of this site says so
      if Saved = Host then
        Insert(RowOf(Entry, ''), Result, I)
      else
        Insert(RowOf(Entry, '  -  saved for ' + Saved), Result, I);
    end;
    if Result = nil then
      for Entry in Vault.Entries do
        if (Entry.Deleted = '') and (Entry.Kind = ekLogin) and AlikeHosts(Host, HostOf(Entry[efURL])) and not LostEncryption(Field.URL, Entry[efURL]) then
        begin
          Insert(RowOf(Entry, '  -  from ' + HostOf(Entry[efURL]) + '?'), Result, Length(Result));
          Result[High(Result)].Command := pcAlike;
        end;
  end
  else if not Field.OnWebPage then
    for Entry in Vault.Entries do
      if (Entry.Deleted = '') and (Entry.Kind = ekLogin) and Entry.UsedIn(ProgramName) then
        Insert(RowOf(Entry, ''), Result, Length(Result));
  if Length(Result) > MostRows then
    SetLength(Result, MostRows);
end;

function CodeRow(Entry: TVaultEntry; Command: TPopupCommand): TPopupRow;
begin
  Result.ID := Entry.ID;
  Result.Command := Command;
  Result.Title := Entry.Title;
  Result.Detail := Entry[efUsername];
end;

function CodesFor(Vault: TVault; const URL: string): TPopupRows;
var
  Entry: TVaultEntry;
  Setup: TCodeSetup;
begin
  Result := nil;
  for Entry in Vault.Entries do
    if BelongsTo(Entry, URL) and not LostEncryption(URL, Entry[efURL]) and ReadCodeSetup(Entry[efTOTP], Setup) then
      Insert(CodeRow(Entry, pcCode), Result, Length(Result));
end;

function WithoutCode(Vault: TVault; const URL: string): TPopupRows;
var
  Entry: TVaultEntry;
begin
  Result := nil;
  for Entry in Vault.Entries do
    if BelongsTo(Entry, URL) and not LostEncryption(URL, Entry[efURL]) and (Entry[efTOTP] = '') then
      Insert(CodeRow(Entry, pcKeepCode), Result, Length(Result));
end;

function LoginOf(Vault: TVault; const URL, UserName: string): TVaultEntry;
begin
  for Result in Vault.Entries do
    if SameText(Result[efUsername], UserName) and BelongsTo(Result, URL) then
      Exit;
  Result := nil;
end;

function KnownLogin(Vault: TVault; const Login: TTypedLogin): TVaultEntry;
begin
  Result := LoginOf(Vault, Login.URL, Login.UserName);
  if (Result <> nil) or (Login.UserName <> '') then
    Exit;
  for Result in Vault.Entries do
    if BelongsTo(Result, Login.URL) then
      Exit;
  Result := nil;
end;

function MadeHere(Vault: TVault; const Host: string): integer;
const
  Days = 7;
begin
  if Host <> '' then
    for Result := 0 to Length(Vault.Made) - 1 do
      if (HostOf(Vault.Made[Result].Site) = Host) and (Now - UniversalTimeToLocal(StampToUtc(Vault.Made[Result].When)) < Days) and
        (Vault.LoginWith(Vault.Made[Result].Password) = nil) then
        Exit;
  Result := -1;
end;

end.
