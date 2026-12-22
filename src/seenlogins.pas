unit SeenLogins;

{$mode ObjFPC}{$H+}

// What becomes of a login somebody typed into a web page: whether the vault
// has it, whether it is asked about, and where it waits while the vault is
// locked. No password is in any of this, as browsers do not tell one; only how
// long it was. Nothing here is written anywhere.

interface

uses
  Classes, SysUtils, Types, VaultStore;

type
  // What was typed into a login form on a web page, by whomever
  TSeenLogin = record
    URL, UserName: string;
    Length: integer;         // of the password
    Settled: boolean;        // two counts in a row said so, so no letter is missing
    NewPassword: boolean;    // the form was for choosing one
    Bounds: TRect;           // of the password box
  end;

  // ssChanged is a login the vault has, with a password of another length. A
  // shorter one only counts when it is Settled, as the last letters may have
  // been typed after the count.
  TSeenState = (ssNew, ssChanged, ssSaved);

const
  // anything shorter was no password
  LeastLength = 4;
  // a login seen while the vault was locked waits this long for the unlock
  HeldMs = 15 * 60000;
  // and no more of them than this
  MostHeld = 4;
  // between two counts of the letters in a password box
  CountMs = 100;
  // a box that was emptied this shortly before its form went was sent full
  EmptiedMs = 5000;
  // the same login is not asked about twice within this time
  AskedMs = 2 * 60000;
  // before a site in the list of programs a login is offered in
  SiteKey = 'site:';
  // before a program and the title of one of its windows, where a login was
  // typed with the assistant: offered there again when that window comes up
  WindowKey = 'window:';

// Whether the entry is for the site of that page.
function BelongsTo(Entry: TVaultEntry; const URL: string): boolean;
// The login is offered at this site from now on, whatever address it is kept
// with. False when it was already.
function OfferAtSite(Entry: TVaultEntry; const Host: string): boolean;
// As kept in the list of programs; '' without a program or a title, and for
// a window whose title does not ask for a password, such as a terminal.
function WindowMark(const ProgramName, Title: string): string;
function AsksForPassword(const Title: string): boolean;
// For the menus: what one in the list of programs is.
function ProgramShown(const ProgramName: string): string;
// The login in the vault that this is, or nil.
function LoginOf(Vault: TVault; const URL, UserName: string): TVaultEntry;
// The same for what was typed into a page. Without a user name it may be any of
// those known there.
function KnownLogin(Vault: TVault; const Login: TSeenLogin): TVaultEntry;
// What the vault says to a login that was signed in with.
function StateOf(Vault: TVault; const Login: TSeenLogin): TSeenState;

// Only a page with encryption and a host is asked about by itself.
function MaySave(const URL: string; PlainToo: boolean = False): boolean;
// The site, or another one of the same owner, is on the list of the vault.
function IsQuiet(Vault: TVault; const Host: string): boolean;

// A password box that by its names is for the digits of an authenticator or of
// a message. "Passcode" and "PIN" are what some sites call the password.
function SaysCode(const Words: string): boolean;
// How long the password was that went with a form: what was in the box last,
// or before it was emptied when that was only just then.
function LengthSent(Last, Emptied: integer; SinceEmptied: QWord): integer;

// Overwrites a text in memory before letting go of it.
procedure WipeText(var Text: string);
procedure WipeLogin(var Login: TSeenLogin);

type

  { TSeenShelf }

  // Logins that were signed in with while the vault was locked, one for each
  // site, until it is unlocked or they are too old. Times are GetTickCount64.
  TSeenShelf = class
  private
    FHeld: array of TSeenLogin;
    FSince: array of QWord;
    procedure Remove(Index: integer);
    procedure DropOld(Tick: QWord);
  public
    destructor Destroy; override;
    procedure Put(const Login: TSeenLogin; Tick: QWord);
    // The newest one that is left, which is taken off. False when there is none.
    function Take(Tick: QWord; out Login: TSeenLogin): boolean;
    procedure Drop(const Host: string);
    procedure Clear;
    function Count(Tick: QWord): integer;
  end;

  { TAskedLately }

  // The logins that were asked about a short while ago, so that a page which
  // sends its form twice does not bring the question twice.
  TAskedLately = class
  private
    FMarks: array of string;
    FSince: array of QWord;
    FSalt: TBytes;
    function MarkOf(const Login: TSeenLogin): string;
  public
    constructor Create;
    // False when it was asked about lately; it counts as asked from now on.
    function MayAsk(const Login: TSeenLogin; Tick: QWord): boolean;
    procedure Clear;
  end;

  { TLockedMemory }

  // What is kept of the vault while it is locked, to tell whether a notice is
  // worth showing: the sites with a login and the quiet ones, hashed with a
  // salt that is made anew each time. No name of a site can be read from it.
  TLockedMemory = class
  private
    FSalt: TBytes;
    FKnown, FQuiet, FWindows: TStringList;
    function Mark(const Text: string): string;
  public
    constructor Create;
    destructor Destroy; override;
    // Before the vault is closed.
    procedure Learn(Vault: TVault);
    procedure Clear;
    // False before the first Learn: then nothing is known.
    function Knows(const Login: TSeenLogin): boolean;
    function IsQuiet(const Host: string): boolean;
    // A window a login was typed into before, as WindowMark has it.
    function KnowsWindow(const AMark: string): boolean;
  end;

implementation

uses
  StrUtils, LazUTF8, SiteMatch, VaultCrypt;

function BelongsTo(Entry: TVaultEntry; const URL: string): boolean;
begin
  Result := (Entry.Deleted = '') and (Entry.Kind = ekLogin) and not OtherPort(URL, Entry[efURL]) and ((SiteScore(HostOf(URL), HostOf(Entry[efURL])) > 0) or
    Entry.UsedIn(SiteKey + HostOf(URL)));
end;

function OfferAtSite(Entry: TVaultEntry; const Host: string): boolean;
begin
  Result := Entry.AddProgram(SiteKey + Host);
end;

function AsksForPassword(const Title: string): boolean;
const
  Words: array[0..9] of string = ('password', 'passphrase', 'passcode', 'sign in', 'sign-in', 'log in', 'login',
    'log-in', 'authenticat', 'credential');
var
  Lower, W: string;
begin
  Lower := LowerCase(Title);
  for W in Words do
    if Pos(W, Lower) > 0 then
      Exit(True);
  Result := False;
end;

function WindowMark(const ProgramName, Title: string): string;
begin
  Result := '';
  if (ProgramName <> '') and AsksForPassword(Title) then
    Result := WindowKey + ProgramName + '|' + Trim(Title);
end;

function ProgramShown(const ProgramName: string): string;
var
  Rest: string;
begin
  Result := ProgramName;
  if not StartsStr(WindowKey, ProgramName) then
    Exit;
  Rest := Copy(ProgramName, Length(WindowKey) + 1, MaxInt);
  Result := Copy(Rest, 1, Pos('|', Rest) - 1) + ', window "' + Copy(Rest, Pos('|', Rest) + 1, MaxInt) + '"';
end;

function LoginOf(Vault: TVault; const URL, UserName: string): TVaultEntry;
begin
  for Result in Vault.Entries do
    if SameText(Result[efUsername], UserName) and BelongsTo(Result, URL) then
      Exit;
  Result := nil;
end;

function KnownLogin(Vault: TVault; const Login: TSeenLogin): TVaultEntry;
begin
  Result := LoginOf(Vault, Login.URL, Login.UserName);
  if (Result <> nil) or (Login.UserName <> '') then
    Exit;
  for Result in Vault.Entries do
    if BelongsTo(Result, Login.URL) then
      Exit;
  Result := nil;
end;

function StateOf(Vault: TVault; const Login: TSeenLogin): TSeenState;
var
  Entry: TVaultEntry;
  Saved: integer;
begin
  Entry := KnownLogin(Vault, Login);
  if Entry = nil then
    Exit(ssNew);
  Result := ssSaved;
  // without a user name nobody knows which login of the site it was, unless
  // a new password was just chosen there
  if ((Login.UserName = '') and not Login.NewPassword) or (Login.Length < LeastLength) then
    Exit;
  Saved := UTF8Length(Entry[efPassword]);
  if (Login.Length > Saved) or ((Login.Length < Saved) and (Login.Settled or Login.NewPassword)) then
    Result := ssChanged;
end;

function MaySave(const URL: string; PlainToo: boolean = False): boolean;
begin
  Result := (StartsText('https://', Trim(URL)) or (PlainToo and StartsText('http://', Trim(URL)))) and (HostOf(URL) <> '');
end;

function IsQuiet(Vault: TVault; const Host: string): boolean;
var
  Listed: string;
begin
  Result := True;
  if Host <> '' then
    for Listed in Vault.QuietSites do
      if SiteScore(Host, Listed) > 0 then
        Exit;
  Result := False;
end;

function SaysCode(const Words: string): boolean;
const
  Signs: array[0..9] of string = ('otp', '2fa', 'mfa', 'one-time', 'onetime', 'one time', 'verification', 'authenticat', 'security code', 'securitycode');
begin
  Result := (LowerCase(Words).IndexOfAny(['password', 'passwd', 'pwd']) < 0) and (LowerCase(Words).IndexOfAny(Signs) >= 0);
end;

function LengthSent(Last, Emptied: integer; SinceEmptied: QWord): integer;
begin
  Result := Last;
  if (Last < LeastLength) and (Emptied >= LeastLength) and (SinceEmptied <= EmptiedMs) then
    Result := Emptied;
end;

procedure WipeText(var Text: string);
begin
  if Text <> '' then
  begin
    UniqueString(Text);
    FillChar(Text[1], Length(Text), 0);
  end;
  Text := '';
end;

procedure WipeLogin(var Login: TSeenLogin);
begin
  WipeText(Login.URL);
  WipeText(Login.UserName);
  Login := Default(TSeenLogin);
end;

// What a site is told apart by: the name its owner registered.
function OwnerOf(const Host: string): string;
begin
  Result := OwnerDomain(Host);
  if Result = '' then
    Result := Host;
end;

{ TSeenShelf }

destructor TSeenShelf.Destroy;
begin
  Clear;
  inherited Destroy;
end;

procedure TSeenShelf.Remove(Index: integer);
begin
  WipeLogin(FHeld[Index]);
  Delete(FHeld, Index, 1);
  Delete(FSince, Index, 1);
end;

procedure TSeenShelf.DropOld(Tick: QWord);
var
  I: integer;
begin
  for I := High(FHeld) downto 0 do
    if Tick - FSince[I] >= HeldMs then
      Remove(I);
end;

procedure TSeenShelf.Put(const Login: TSeenLogin; Tick: QWord);
var
  Kept: TSeenLogin;
begin
  if HostOf(Login.URL) = '' then
    Exit;
  DropOld(Tick);
  Drop(HostOf(Login.URL));
  while Length(FHeld) >= MostHeld do
    Remove(0);
  // texts of its own, so that wiping them takes nothing from the giver
  Kept := Login;
  UniqueString(Kept.URL);
  UniqueString(Kept.UserName);
  Insert(Kept, FHeld, Length(FHeld));
  Insert(Tick, FSince, Length(FSince));
end;

function TSeenShelf.Take(Tick: QWord; out Login: TSeenLogin): boolean;
begin
  Login := Default(TSeenLogin);
  DropOld(Tick);
  Result := FHeld <> nil;
  if not Result then
    Exit;
  Login := FHeld[High(FHeld)];
  // the taker has the texts now
  FHeld[High(FHeld)] := Default(TSeenLogin);
  Remove(High(FHeld));
end;

procedure TSeenShelf.Drop(const Host: string);
var
  I: integer;
begin
  for I := High(FHeld) downto 0 do
    if SiteScore(Host, HostOf(FHeld[I].URL)) > 0 then
      Remove(I);
end;

procedure TSeenShelf.Clear;
begin
  while FHeld <> nil do
    Remove(High(FHeld));
end;

function TSeenShelf.Count(Tick: QWord): integer;
begin
  DropOld(Tick);
  Result := Length(FHeld);
end;

{ TAskedLately }

constructor TAskedLately.Create;
begin
  inherited Create;
  FSalt := RandomBytes(16);
end;

function TAskedLately.MarkOf(const Login: TSeenLogin): string;
begin
  Result := Sha256Hex(Concat(FSalt, BytesOf(OwnerOf(HostOf(Login.URL)) + #10 + LowerCase(Login.UserName) + #10 + IntToStr(Login.Length))));
end;

function TAskedLately.MayAsk(const Login: TSeenLogin; Tick: QWord): boolean;
var
  I: integer;
  Mark: string;
begin
  for I := High(FMarks) downto 0 do
    if Tick - FSince[I] >= AskedMs then
    begin
      Delete(FMarks, I, 1);
      Delete(FSince, I, 1);
    end;
  Mark := MarkOf(Login);
  Result := not AnsiMatchStr(Mark, FMarks);
  if Result then
  begin
    Insert(Mark, FMarks, Length(FMarks));
    Insert(Tick, FSince, Length(FSince));
  end;
end;

procedure TAskedLately.Clear;
begin
  FMarks := nil;
  FSince := nil;
end;

{ TLockedMemory }

constructor TLockedMemory.Create;
begin
  inherited Create;
  FKnown := TStringList.Create;
  FKnown.Sorted := True;
  FKnown.Duplicates := dupIgnore;
  FQuiet := TStringList.Create;
  FQuiet.Sorted := True;
  FQuiet.Duplicates := dupIgnore;
  FWindows := TStringList.Create;
  FWindows.Sorted := True;
  FWindows.Duplicates := dupIgnore;
end;

destructor TLockedMemory.Destroy;
begin
  FKnown.Free;
  FQuiet.Free;
  FWindows.Free;
  inherited Destroy;
end;

function TLockedMemory.Mark(const Text: string): string;
begin
  Result := Sha256Hex(Concat(FSalt, BytesOf(Text)));
end;

procedure TLockedMemory.Learn(Vault: TVault);
var
  Entry: TVaultEntry;
  Host, Used: string;
  Sites: TStringArray;
begin
  Clear;
  FSalt := RandomBytes(16);
  for Entry in Vault.Entries do
  begin
    if (Entry.Deleted <> '') or (Entry.Kind <> ekLogin) then
      Continue;
    Sites := [HostOf(Entry[efURL])];
    for Used in Entry.Programs do
      if StartsStr(SiteKey, Used) then
        Insert(Copy(Used, Length(SiteKey) + 1), Sites, Length(Sites))
      else if StartsStr(WindowKey, Used) then
        FWindows.Add(Mark(Used));
    for Host in Sites do
      if Host <> '' then
      begin
        FKnown.Add(Mark(OwnerOf(Host)));
        FKnown.Add(Mark(OwnerOf(Host) + #10 + LowerCase(Entry[efUsername])));
      end;
  end;
  for Host in Vault.QuietSites do
    FQuiet.Add(Mark(OwnerOf(Host)));
end;

procedure TLockedMemory.Clear;
begin
  FKnown.Clear;
  FQuiet.Clear;
  FWindows.Clear;
  FSalt := nil;
end;

function TLockedMemory.KnowsWindow(const AMark: string): boolean;
begin
  Result := (FSalt <> nil) and (AMark <> '') and (FWindows.IndexOf(Mark(AMark)) >= 0);
end;

function TLockedMemory.Knows(const Login: TSeenLogin): boolean;
var
  Site: string;
begin
  Site := OwnerOf(HostOf(Login.URL));
  if (FSalt = nil) or (Site = '') then
    Exit(False);
  if Login.UserName = '' then
    Result := FKnown.IndexOf(Mark(Site)) >= 0
  else
    Result := FKnown.IndexOf(Mark(Site + #10 + LowerCase(Login.UserName))) >= 0;
end;

function TLockedMemory.IsQuiet(const Host: string): boolean;
begin
  Result := (FSalt <> nil) and (Host <> '') and (FQuiet.IndexOf(Mark(OwnerOf(Host))) >= 0);
end;

end.
