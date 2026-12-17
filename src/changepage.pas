unit changepage;

{$mode ObjFPC}{$H+}

// Finds the page where a site lets you change your password, or failing that
// its account, password reset or login page. Only the host of the saved address
// is used. Nothing is sent but plain requests for public pages.

interface

uses
  Classes, SysUtils, fphttpclient, sslsockets, SAX;

type
  // the best first
  TPageKind = (pkChange, pkAccount, pkReset, pkLogin, pkHome, pkNone);

  TPageLink = record
    Kind: TPageKind;
    Score: integer;      // up to 100
    URL, Text: string;
  end;

  TPageLinks = array of TPageLink;

  TFoundPage = record
    Address: string;     // as it was asked for
    URL: string;         // always https, or '' when there is none
    Kind: TPageKind;
    How: string;
    Problem: string;     // why there is nothing better, when that is known
  end;

  TReply = record
    Status: integer;     // 0 when there was no answer
    URL: string;         // where it came from in the end
    Location: string;
    Body: string;
    Problem: string;
  end;

  { TWebReader }

  // Reads public pages over https. The checks override Ask to do without a network.
  TWebReader = class
  private
    FClient: TFPHTTPClient;
    FWantBody, FStopped: boolean;
    FStarted, FLast: QWord;
    procedure CheckPeer(Sender: TObject; Handler: TSSLSocketHandler; var Allow: boolean);
    procedure GotHeaders(Sender: TObject);
    procedure GotData(Sender: TObject; const ContentLength, CurrentPos: int64);
  protected
    // One request. It does not follow a redirect.
    function Ask(const URL: string; WantBody: boolean): TReply; virtual;
  public
    function Read(const URL: string; WantBody: boolean = True): TReply;
    procedure Stop;
    property Stopped: boolean read FStopped;
  end;

  { TSiteThread }

  // Asks one site after the other and reports each in the main thread. It frees
  // itself after the last one.
  TSiteThread = class(TThread)
  private
    FSites: TStringArray;
    procedure Deliver;
  protected
    FReader: TWebReader;
    FSite: string;
    FLeft: integer;
    FPause: integer;       // between two sites
    procedure AskSite; virtual; abstract;
    procedure Report; virtual; abstract;
    procedure Execute; override;
  public
    constructor Create(const Sites: TStringArray);
    destructor Destroy; override;
    // Call from the main thread when the answers are not wanted any more.
    procedure Forget;
  end;

  // Left is how many addresses are still to come.
  TFoundPageEvent = procedure(const Page: TFoundPage; Left: integer) of object;

  { TChangePageThread }

  TChangePageThread = class(TSiteThread)
  private
    FPage: TFoundPage;
    FOnFound: TFoundPageEvent;
  protected
    procedure AskSite; override;
    procedure Report; override;
  public
    constructor Create(const Addresses: TStringArray; AOnFound: TFoundPageEvent);
  end;

function FindChangePage(const Address: string; Reader: TWebReader): TFoundPage;

// The useful links of a page, the best first. Only those to the same site.
// PasswordField tells whether the page has one.
function ReadLinks(const HTML, BaseURL: string; out PasswordField: boolean): TPageLinks;

// The full https address of a link, without the part after #. Empty when it
// leads to something that is not asked: another port or scheme, a private host.
function AbsoluteURL(const Base, Link: string): string;
function IsPublicName(const Host: string): boolean;
// Runs the parser over a page.
procedure ReadTags(const HTML: string; OnStart: TStartElementEvent; OnEnd: TEndElementEvent = nil; OnText: TCharactersEvent = nil);
// The page without its <!...> parts. The parser takes minutes over one that is
// never closed.
function WithoutRemarks(const HTML: string): string;
// Of a tag, with &amp; and the like resolved.
function Attribute(Atts: TSAXAttributes; const Name: SAXString): string;
// 127.0.0.1 is $7F000001
function IsPublicAddress(IP: cardinal): boolean;

// Whether the answers to the well-known address and to one that cannot exist
// show that the site knows the first.
function KnowsWellKnown(const Known, Missing: TReply): boolean;

const
  WellKnownPath = '/.well-known/change-password';
  MissingPath = '/.well-known/resource-that-should-not-exist-whose-status-code-should-not-be-200';

implementation

uses
  StrUtils, Sockets, resolve, ssockets, opensslsockets, SAX_HTML, HTMLDefs, LazUTF8, LConvEncoding, SiteMatch;

const
  MaxBody = 1024 * 1024;
  MaxTime = 20000;       // for one answer
  MaxRedirects = 5;
  MaxVisits = 3;         // pages read after the home page
  RequestPause = 400;
  SitePause = 1500;

  // Words are compared in lower case with a space for everything but letters
  // and digits. In these lists a part of a word is enough.
  PasswordWords: array[0..12] of string = ('password', 'passwort', 'kennwort', 'contraseña', 'contrasena', 'mot de passe',
    'motdepasse', 'senha', 'palavra passe', 'wachtwoord', 'passwd', ' pwd ', ' clave ');
  ChangeWords: array[0..12] of string = ('change', 'update', ' edit ', 'modif', 'ändern', 'aendern', 'cambi', 'alterar',
    'mudar', 'trocar', 'wijzig', 'verander', 'actualizar');
  ForgotWords: array[0..20] of string = ('forgot', 'reset', 'recover', 'lost', ' new ', 'vergessen', 'vergeten',
    'zurücksetzen', 'olvid', 'restablec', 'recuper', 'oubli', 'perdu', 'réinitialis', 'reinitialis', 'esquec', 'redefin',
    'dimentic', 'reimposta', 'herstel', 'send');
  SecurityWords: array[0..7] of string = ('security', 'sicherheit', 'seguridad', 'sécurité', 'securite', 'segurança',
    'sicurezza', 'beveiliging');

  // and in these a whole word is needed
  LoginWords: array[0..26] of string = ('login', 'log in', 'logon', 'log on', 'signin', 'sign in', 'anmelden', 'einloggen',
    'iniciar sesión', 'iniciar sesion', 'inicia sesión', 'ingresar', 'acceder', 'entrar', 'connexion', 'se connecter',
    'iniciar sessão', 'fazer login', 'accedi', 'inloggen', 'aanmelden', 'session new', 'sessions new', 'userlogin',
    'identifiez vous', 'logga in', 'log ind');
  AccountWords: array[0..19] of string = ('account', 'accounts', 'myaccount', 'settings', 'preferences', 'profile', 'konto',
    'kundenkonto', 'einstellungen', 'profil', 'cuenta', 'perfil', 'compte', 'conta', 'area personale', 'mijn gegevens',
    'ajustes', 'paramètres', 'impostazioni', 'instellingen');
  // no account page of somebody who has one
  NoAccountWords: array[0..26] of string = ('create', 'register', 'registration', 'sign up', 'signup', 'join', 'open', 'new',
    'delete', 'close', 'cookie', 'cookies', 'privacy', 'language', 'erstellen', 'eröffnen', 'registrieren', 'crear', 'créer',
    'ouvrir', 'criar', 'abrir', 'crea', 'registrati', 'aanmaken', 'business', 'bank');
  // pages that only talk about it
  HelpWords: array[0..28] of string = ('help', 'support', 'blog', 'faq', 'docs', 'article', 'articles', 'news', 'wiki',
    'community', 'forum', 'forums', 'learn', 'kb', 'hilfe', 'ayuda', 'aide', 'ajuda', 'aiuto', 'press', 'legal', 'privacy',
    'about', 'product', 'products', 'features', 'solutions', 'terms', 'policies');

type

  { TLinkReader }

  TLinkReader = class
  private
    FBase: string;
    FHref, FText, FLabel: string;
    FInLink, FSkip: boolean;
  public
    Links: TPageLinks;
    PasswordField: boolean;
    constructor Create(const Base: string);
    procedure StartTag(Sender: TObject; const NamespaceURI, LocalName, QName: SAXString; Atts: TSAXAttributes);
    procedure EndTag(Sender: TObject; const NamespaceURI, LocalName, QName: SAXString);
    procedure Characters(Sender: TObject; const ch: PSAXChar; AStart, ALength: integer);
    procedure FinishLink;
  end;

function OneOf(N: integer; const List: array of integer): boolean;
var
  One: integer;
begin
  for One in List do
    if One = N then
      Exit(True);
  Result := False;
end;

function HasWord(const S: string; const List: array of string): boolean;
var
  One: string;
begin
  for One in List do
    if Pos(' ' + One + ' ', S) > 0 then
      Exit(True);
  Result := False;
end;

function IsPublicName(const Host: string): boolean;
const
  // names that only mean something in a local network or in an example
  Local: array[0..15] of string = ('localhost', 'localdomain', 'local', 'lan', 'home', 'internal', 'intranet', 'corp',
    'private', 'arpa', 'test', 'invalid', 'example', 'onion', 'alt', 'workgroup');
var
  Labels: TStringArray;
  One: string;
begin
  Result := False;
  if (Length(Host) > 253) or (Host = '') then
    Exit;
  Labels := LowerCase(Host).Split(['.']);
  if Length(Labels) < 2 then
    Exit;
  for One in Labels do
    if (One = '') or (Length(One) > 63) or (One[1] = '-') or (PosSetEx([#0..#255] - ['a'..'z', '0'..'9', '-', '_'], One, 1) > 0) then
      Exit;
  One := Labels[High(Labels)];
  // a number at the end makes it an IP address, however it is written
  Result := (One[1] in ['a'..'z']) and not AnsiMatchStr(One, Local);
end;

function IsPublicAddress(IP: cardinal): boolean;
const
  Closed: array[0..14] of record
      Net: cardinal;
      Bits: integer;
      end
  = (
    (Net: $00000000; Bits: 8), (Net: $0A000000; Bits: 8), (Net: $64400000; Bits: 10), (Net: $7F000000; Bits: 8),
    (Net: $A9FE0000; Bits: 16), (Net: $AC100000; Bits: 12), (Net: $C0000000; Bits: 24), (Net: $C0000200; Bits: 24),
    (Net: $C0586300; Bits: 24), (Net: $C0A80000; Bits: 16), (Net: $C6120000; Bits: 15), (Net: $C6336400; Bits: 24),
    (Net: $CB007100; Bits: 24), (Net: $E0000000; Bits: 4), (Net: $F0000000; Bits: 4));
var
  I: integer;
begin
  for I := 0 to High(Closed) do
    if (IP xor Closed[I].Net) shr (32 - Closed[I].Bits) = 0 then
      Exit(False);
  Result := True;
end;

// Takes "." and ".." out of a path.
function PlainPath(const Path: string): string;
var
  Parts, Kept: TStringArray;
  I: integer;
begin
  Kept := nil;
  Parts := Path.Split(['/']);
  for I := 1 to High(Parts) do
    if Parts[I] = '..' then
      SetLength(Kept, Length(Kept) - Ord(Kept <> nil))
    else if Parts[I] <> '.' then
      Insert(Parts[I], Kept, Length(Kept));
  Result := '/' + string.Join('/', Kept);
  if (Kept <> nil) and ((Parts[High(Parts)] = '.') or (Parts[High(Parts)] = '..')) then
    Result := Result + '/';
end;

// The RTL's ResolveRelativeURI decodes %2F in a query, which breaks the address
// that a login page is to return to.
function AbsoluteURL(const Base, Link: string): string;
var
  S, Host, Query, Scheme, BaseHost, BasePath: string;
  I, Split: integer;
  C: char;
begin
  Result := '';
  S := '';
  for C in Trim(Link) do
    case C of
      #9, #10, #13: ;   // a browser leaves them out as well
      '#': Break;
      #0..#8, #11, #12, #14..' ', '"', '<', '>', '^', '`', '{', '|', '}', #127..#255: S := S + '%' + IntToHex(Ord(C), 2);
      else
        S := S + C;
    end;
  if S = '' then
    Exit;

  Query := '';
  I := Pos('?', S);
  if I > 0 then
  begin
    Query := Copy(S, I, MaxInt);
    SetLength(S, I - 1);
  end;
  S := StringReplace(S, '\', '/', [rfReplaceAll]);

  I := Pos('://', Base);
  Split := PosEx('/', Base + '/', I + 3);
  BaseHost := Copy(Base, I + 3, Split - I - 3);
  BasePath := Copy(Base, Split, MaxInt);
  I := PosSet(['?', '#'], BasePath);
  if I > 0 then
    SetLength(BasePath, I - 1);

  Scheme := 'https';
  I := PosSet([':', '/'], S);
  if (I > 0) and (S[I] = ':') then
  begin
    Scheme := LowerCase(Copy(S, 1, I - 1));
    Delete(S, 1, I);
    if not AnsiMatchStr(Scheme, ['http', 'https']) or not StartsStr('//', S) then
      Exit;
  end;

  if StartsStr('//', S) then
  begin
    Split := PosEx('/', S + '/', 3);
    Host := LowerCase(Copy(S, 3, Split - 3));
    Delete(S, 1, Split - 1);
    // the usual port may be named, another one is not asked
    I := Pos(':', Host);
    if I > 0 then
    begin
      if Copy(Host, I + 1, MaxInt) <> BoolToStr(Scheme = 'http', '80', '443') then
        Exit;
      SetLength(Host, I - 1);
    end;
  end
  else
  begin
    Host := BaseHost;
    if S = '' then
      S := BasePath
    else if S[1] <> '/' then
      S := Copy(BasePath, 1, RPos('/', BasePath)) + S;
  end;
  if not StartsStr('/', S) then
    S := '/' + S;
  if IsPublicName(Host) then
    Result := 'https://' + Host + PlainPath(S) + Query;
end;

// The path with what stands behind it, and the host.
procedure SplitURL(const URL: string; out Host, Path, Query: string);
var
  I: integer;
begin
  I := PosEx('/', URL, Length('https://') + 1);
  if I = 0 then
    I := Length(URL) + 1;
  Host := Copy(URL, Length('https://') + 1, I - Length('https://') - 1);
  Path := Copy(URL, I, MaxInt);
  Query := '';
  I := Pos('?', Path);
  if I > 0 then
  begin
    Query := Copy(Path, I + 1, MaxInt);
    SetLength(Path, I - 1);
  end;
end;

function PlainWords(const S: string): string;
var
  C: char;
begin
  Result := ' ';
  for C in UTF8LowerCase(StringReplace(S, #$C2#$A0, ' ', [rfReplaceAll])) do
    if C in ['a'..'z', '0'..'9', #128..#255] then
      Result := Result + C
    else if Result[Length(Result)] <> ' ' then
      Result := Result + ' ';
  if Result[Length(Result)] <> ' ' then
    Result := Result + ' ';
end;

function CountWords(const Words: string): integer;
begin
  Result := Length(Words) - Length(StringReplace(Words, ' ', '', [rfReplaceAll])) - 1;
end;

// The words of an address. PageHost is the host of the page it stands on.
function AddressWords(const URL, PageHost: string): string;
var
  Host, Path, Query, Part, One, Split: string;
  Labels: TStringArray;
  I: integer;
begin
  SplitURL(URL, Host, Path, Query);
  Result := ' ';
  // login.example.com says something, but not to its own pages
  if HostOf(Host) <> HostOf(PageHost) then
  begin
    Labels := HostOf(Host).Split(['.']);
    for I := 0 to High(Labels) - 2 do
      Result := Result + Labels[I] + ' ';
  end;
  for Part in (Path + '/' + StringReplace(Query, '&', '/', [rfReplaceAll])).Split(['/']) do
  begin
    // the address of another page in a query says nothing about this one
    if (Part = '') or (Pos('%2F', UpperCase(Part)) > 0) then
      Continue;
    Split := Part[1];
    for I := 2 to Length(Part) do
    begin
      if (Part[I] in ['A'..'Z']) and (Part[I - 1] in ['a'..'z']) then
        Split := Split + ' ';
      Split := Split + Part[I];
    end;
    One := PlainWords(Split);
    // a long one is the title of an article
    if CountWords(One) <= 5 then
      Result := Result + TrimLeft(One);
  end;
end;

function KindOfWords(const Words: string; InAddress: boolean): TPageKind;
var
  N: integer;
begin
  Result := pkNone;
  N := CountWords(Words);
  if (N = 0) or (not InAddress and (N > 9)) or HasWord(Words, ['logout', 'log out', 'sign out', 'signout', 'abmelden']) then
    Exit;
  if (Words.IndexOfAny(PasswordWords) >= 0) then
  begin
    if (Words.IndexOfAny(ForgotWords) >= 0) and not HasWord(Words, ['change password']) then
      Exit(pkReset);
    if (Words.IndexOfAny(ChangeWords) >= 0) then
      Exit(pkChange);
    // /settings/password, or a link that is only called "Password"
    if (InAddress and HasWord(Words, AccountWords)) or (not InAddress and (N = 1)) then
      Exit(pkChange);
  end
  else if InAddress and HasWord(Words, ['forgot', 'lostpassword', 'passwordreset']) then
    Exit(pkReset);
  if (Words.IndexOfAny(SecurityWords) >= 0) and (HasWord(Words, AccountWords) or HasWord(Words, LoginWords)) then
    Exit(pkAccount);
  if HasWord(Words, LoginWords) then
    Exit(pkLogin);
  if HasWord(Words, AccountWords) and (InAddress or (N <= 4)) and not HasWord(Words, NoAccountWords) then
    Exit(pkAccount);
end;

function Judge(const URL, Text, PageHost: string): TPageLink;
var
  Words: string;
  ByText, ByAddress: TPageKind;
begin
  Result.URL := URL;
  Result.Text := Text;
  Words := AddressWords(URL, PageHost);
  ByText := KindOfWords(PlainWords(Text), False);
  ByAddress := KindOfWords(Words, True);
  Result.Kind := ByText;
  Result.Score := 60;
  if ByText = pkNone then
  begin
    Result.Kind := ByAddress;
    Result.Score := 40;
  end
  else if ByText = ByAddress then
    Inc(Result.Score, 40)
  else if ByAddress <> pkNone then
    Inc(Result.Score, 20);
  if HasWord(Words, HelpWords) and not ((Result.Kind = pkLogin) and (ByAddress = pkLogin)) then
    Result.Kind := pkNone;
  if Result.Kind = pkNone then
    Result.Score := 0;
end;

function Better(const A, B: TPageLink): boolean;
begin
  Result := (A.Kind < B.Kind) or ((A.Kind = B.Kind) and (A.Score > B.Score));
end;

// Keeps the best first, and each address once.
procedure Put(var Links: TPageLinks; const Link: TPageLink);
var
  I: integer;
begin
  if Link.Kind = pkNone then
    Exit;
  for I := 0 to High(Links) do
    if Links[I].URL = Link.URL then
    begin
      if not Better(Link, Links[I]) then
        Exit;
      Delete(Links, I, 1);
      Break;
    end;
  I := Length(Links);
  while (I > 0) and Better(Link, Links[I - 1]) do
    Dec(I);
  Insert(Link, Links, I);
end;

// The parser leaves &amp; and the like in an attribute as they are.
function Attribute(Atts: TSAXAttributes; const Name: SAXString): string;
var
  S, Value: SAXString;
  I, Stop: integer;
  C: widechar;
begin
  Result := '';
  if Atts = nil then
    Exit;
  Value := Atts.GetValue('', Name);
  S := '';
  I := 1;
  while I <= Length(Value) do
  begin
    if Value[I] = '&' then
    begin
      Stop := I + 1;
      while (Stop <= Length(Value)) and (Stop < I + 10) and (Value[Stop] <> ';') do
        Inc(Stop);
      if (Stop <= Length(Value)) and (Value[Stop] = ';') and ResolveHTMLEntityReference(Copy(Value, I + 1, Stop - I - 1), C) then
      begin
        S := S + C;
        I := Stop + 1;
        Continue;
      end;
    end;
    S := S + Value[I];
    Inc(I);
  end;
  Result := UTF8Encode(S);
end;

{ TLinkReader }

constructor TLinkReader.Create(const Base: string);
begin
  FBase := Base;
end;

procedure TLinkReader.StartTag(Sender: TObject; const NamespaceURI, LocalName, QName: SAXString; Atts: TSAXAttributes);
var
  S: string;
begin
  // the words of two tags in a link are apart
  FText := FText + ' ';
  case UTF8Encode(LocalName) of
    'a':
    begin
      FinishLink;
      FHref := Attribute(Atts, 'href');
      FLabel := Attribute(Atts, 'aria-label');
      if FLabel = '' then
        FLabel := Attribute(Atts, 'title');
      FInLink := FHref <> '';
    end;
    'img':
      if FInLink and (FLabel = '') then
        FLabel := Attribute(Atts, 'alt');
    'base':
    begin
      S := AbsoluteURL(FBase, Attribute(Atts, 'href'));
      if S <> '' then
        FBase := S;
    end;
    'input':
      if SameText(Attribute(Atts, 'type'), 'password') then
        PasswordField := True;
    'script', 'style':
      FSkip := True;
  end;
end;

procedure TLinkReader.EndTag(Sender: TObject; const NamespaceURI, LocalName, QName: SAXString);
begin
  case UTF8Encode(LocalName) of
    'a': FinishLink;
    'script', 'style': FSkip := False;
  end;
end;

procedure TLinkReader.Characters(Sender: TObject; const ch: PSAXChar; AStart, ALength: integer);
var
  S: SAXString;
begin
  if not FInLink or FSkip or (Length(FText) > 400) then
    Exit;
  SetString(S, ch + AStart, ALength);
  FText := FText + UTF8Encode(S);
end;

procedure TLinkReader.FinishLink;
var
  Text, Host, Path, Query, URL: string;
begin
  if FInLink then
  begin
    Text := DelSpace1(Trim(StringReplace(FText, #$C2#$A0, ' ', [rfReplaceAll])));
    Text := DelSpace1(StringsReplace(Text, [#9, #10, #13], [' ', ' ', ' '], [rfReplaceAll]));
    if Text = '' then
      Text := Trim(FLabel);
    URL := AbsoluteURL(FBase, FHref);
    SplitURL(FBase, Host, Path, Query);
    if SiteScore(HostOf(URL), HostOf(Host)) > 0 then
      Put(Links, Judge(URL, UTF8Copy(Text, 1, 80), Host));
  end;
  FInLink := False;
  FText := '';
end;

function WithoutRemarks(const HTML: string): string;
var
  Start, Stop, From: integer;
  Closing: string;
begin
  Result := '';
  From := 1;
  repeat
    Start := PosEx('<!', HTML, From);
    if Start = 0 then
      Exit(Result + Copy(HTML, From, MaxInt));
    Result := Result + Copy(HTML, From, Start - From);
    Closing := '>';
    if Copy(HTML, Start, 4) = '<!--' then
      Closing := '-->';
    Stop := PosEx(Closing, HTML, Start + 2);
    // one without an end goes on to the end of the page
    if Stop = 0 then
      Exit;
    From := Stop + Length(Closing);
  until False;
end;

procedure ReadTags(const HTML: string; OnStart: TStartElementEvent; OnEnd: TEndElementEvent; OnText: TCharactersEvent);
var
  Parser: THTMLReader;
  Input: TStringStream;
begin
  Parser := THTMLReader.Create;
  // the parser keeps text back until another tag follows
  Input := TStringStream.Create(WithoutRemarks(HTML) + '<br>');
  try
    Parser.OnStartElement := OnStart;
    Parser.OnEndElement := OnEnd;
    Parser.OnCharacters := OnText;
    Parser.OnIgnorableWhitespace := OnText;
    Parser.ParseStream(Input);
  finally
    Input.Free;
    Parser.Free;
  end;
end;

function ReadLinks(const HTML, BaseURL: string; out PasswordField: boolean): TPageLinks;
var
  Found: TLinkReader;
  Text: string;
  Bad: integer;
begin
  Text := HTML;
  // some old sites still use the Western code page. A page that was cut off can
  // end in half a letter.
  Bad := FindInvalidUTF8Codepoint(PChar(Text), Length(Text));
  if (Bad >= 0) and (Bad < Length(Text) - 4) then
    Text := CP1252ToUTF8(Text);
  Found := TLinkReader.Create(BaseURL);
  try
    ReadTags(Text, @Found.StartTag, @Found.EndTag, @Found.Characters);
    Found.FinishLink;
    Result := Found.Links;
    PasswordField := Found.PasswordField;
  finally
    Found.Free;
  end;
end;

function KnowsWellKnown(const Known, Missing: TReply): boolean;
var
  KnownHost, KnownPath, MissingHost, MissingPage, Query: string;
  Works, Reliable: boolean;
begin
  Result := False;
  SplitURL(Known.URL, KnownHost, KnownPath, Query);
  SplitURL(Missing.URL, MissingHost, MissingPage, Query);
  Works := (Known.Status >= 200) and (Known.Status < 300);
  Reliable := (Missing.Status >= 400) and (Missing.Status < 500);
  if (KnownPath = '') or (KnownPath = '/') then
    Exit;
  if EndsStr(WellKnownPath, KnownPath) then
    Exit(Works and Reliable);
  // It leads somewhere. The page there may turn away a program.
  if not Works and not OneOf(Known.Status, [401, 403, 405, 429]) then
    Exit;
  if (KnownHost = MissingHost) and (KnownPath = MissingPage) then
    Exit;
  Result := Reliable or (KindOfWords(AddressWords(Known.URL, KnownHost), True) in [pkChange, pkAccount]);
end;

{ TWebReader }

procedure TWebReader.Stop;
begin
  FStopped := True;
end;

// The name was looked up before, but the client looks it up again. This is what
// it is really connected to, before anything is asked.
procedure TWebReader.CheckPeer(Sender: TObject; Handler: TSSLSocketHandler; var Allow: boolean);
var
  Peer: TInetSockAddr;
  Len: TSockLen;
begin
  Len := SizeOf(Peer);
  Allow := Allow and (fpGetPeerName(Handler.Socket.Handle, @Peer, @Len) = 0) and (Peer.sin_family = AF_INET) and IsPublicAddress(NToHl(Peer.sin_addr.s_addr));
end;

procedure TWebReader.GotHeaders(Sender: TObject);
begin
  if not FWantBody or (FClient.ResponseStatusCode <> 200) then
    FClient.Terminate;
end;

procedure TWebReader.GotData(Sender: TObject; const ContentLength, CurrentPos: int64);
begin
  if FStopped or (CurrentPos > MaxBody) or (GetTickCount64 - FStarted > MaxTime) then
    FClient.Terminate;
end;

function TWebReader.Ask(const URL: string; WantBody: boolean): TReply;
var
  Names: THostResolver;
  Body: TStringStream;
  Host, Path, Query: string;
  I: integer;
begin
  Result := Default(TReply);
  while not FStopped and (GetTickCount64 - FLast < RequestPause) do
    Sleep(50);
  SplitURL(URL, Host, Path, Query);
  Names := THostResolver.Create(nil);
  try
    if not Names.NameLookup(Host) then
    begin
      Result.Problem := 'there is no such site';
      Exit;
    end;
    for I := 0 to Names.AddressCount - 1 do
      if not IsPublicAddress(Names.Addresses[I].s_addr) then
      begin
        Result.Problem := 'it is in a local network';
        Exit;
      end;
  finally
    Names.Free;
  end;
  if FStopped then
    Exit;

  FWantBody := WantBody;
  FStarted := GetTickCount64;
  FClient := TFPHTTPClient.Create(nil);
  Body := TStringStream.Create('');
  try
    FClient.VerifySSLCertificate := True;
    FClient.OnVerifySSLCertificate := @CheckPeer;
    FClient.ConnectTimeout := 8000;
    FClient.IOTimeout := 10000;
    FClient.AllowRedirect := False;
    FClient.OnHeaders := @GotHeaders;
    FClient.OnDataReceived := @GotData;
    FClient.AddHeader('User-Agent', 'Mozilla/5.0 (compatible)');
    FClient.AddHeader('Accept', 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.5');
    try
      FClient.HTTPMethod('GET', URL, Body, []);
      Result.Status := FClient.ResponseStatusCode;
    except
      on E: Exception do
      begin
        Result.Problem := E.Message;
        // a page that breaks off can still have the links
        if Body.Size > 0 then
          Result.Status := FClient.ResponseStatusCode;
      end;
    end;
    Result.Location := Trim(FClient.GetHeader(FClient.ResponseHeaders, 'Location'));
    Result.Body := Body.DataString;
  finally
    Body.Free;
    FreeAndNil(FClient);
    FLast := GetTickCount64;
  end;
end;

function TWebReader.Read(const URL: string; WantBody: boolean): TReply;
var
  Here: string;
  Count: integer;
begin
  Result := Default(TReply);
  Here := AbsoluteURL('', URL);
  for Count := 0 to MaxRedirects do
  begin
    if FStopped or (Here = '') then
      Exit;
    Result := Ask(Here, WantBody);
    Result.URL := Here;
    if not OneOf(Result.Status, [301, 302, 303, 307, 308]) then
      Exit;
    Here := AbsoluteURL(Here, Result.Location);
    if Here = '' then
      Result.Problem := 'it leads to an address that is not safe to ask';
  end;
  Result.Problem := 'it leads from one page to the next without end';
end;

function WhyNot(const Reply: TReply): string;
begin
  Result := Reply.Problem;
  if (Result = '') and (Reply.Status >= 400) then
    Result := Format('the site refused the request (%d)', [Reply.Status]);
end;

function FindChangePage(const Address: string; Reader: TWebReader): TFoundPage;
var
  Hosts, Seen: TStringArray;
  Host, Top: string;
  Links: TPageLinks;
  Known, Page: TReply;
  I, Visits: integer;
  Visited: set of TPageKind;

// Takes the links of a page, and the page itself when one can log in there.
  procedure Gather(const Where: string);
  var
    OnPage: TPageLinks;
    Link: TPageLink;
    HasField: boolean;
    I: integer;
  begin
    OnPage := ReadLinks(Page.Body, Page.URL, HasField);
    for I := 0 to High(OnPage) do
    begin
      Link := OnPage[I];
      // where it was found is said with the result
      Link.Text := Format('"%s" on the %s', [Link.Text, Where]);
      if not AnsiMatchStr(Link.URL, Seen) then
        Put(Links, Link);
    end;
    if HasField and (Where = 'home page') then
    begin
      Link.Kind := pkLogin;
      Link.Score := 50;
      Link.URL := 'https://' + Host + '/';
      Link.Text := 'a password field on the home page';
      Put(Links, Link);
    end;
  end;

begin
  Result := Default(TFoundPage);
  Result.Address := Address;
  Result.Kind := pkNone;
  Host := HostOf(Address);
  if not IsPublicName(Host) then
  begin
    Result.Problem := 'it is not a public web address';
    Exit;
  end;
  Hosts := [Host];
  Top := OwnerDomain(Host);
  if Top = '' then
    Top := Host;
  if Top <> Host then
    Insert(Top, Hosts, 1);

  for Host in Hosts do
  begin
    Known := Reader.Read('https://' + Host + WellKnownPath, False);
    // the second question is only needed when the first is not a plain no
    if OneOf(Known.Status, [0, 404, 410]) then
      Continue;
    if KnowsWellKnown(Known, Reader.Read('https://' + Host + MissingPath, False)) then
    begin
      Result.URL := 'https://' + Host + WellKnownPath;
      Result.Kind := pkChange;
      Result.How := 'well-known address';
      Exit;
    end;
  end;

  Links := nil;
  Seen := nil;
  for I := 0 to High(Hosts) do
  begin
    Host := Hosts[I];
    Page := Reader.Read('https://' + Host + '/');
    // some sites only answer with the www
    if (Page.Status = 0) and not StartsStr('www.', Host) and (Host = Top) then
    begin
      Known := Reader.Read('https://www.' + Host + '/');
      if Known.Status <> 0 then
      begin
        Host := 'www.' + Host;
        Page := Known;
      end;
    end;
    if Result.Problem = '' then
      Result.Problem := WhyNot(Page);
    if Page.Status = 0 then
      Continue;
    if Result.URL = '' then
    begin
      Result.URL := 'https://' + Host + '/';
      Result.Kind := pkHome;
      Result.How := 'home page';
    end;
    Gather('home page');
    if Links <> nil then
      Break;
  end;

  // One page of each kind is read. It can be gone, and an account or login
  // page often has a link to something better.
  Visited := [];
  for Visits := 1 to MaxVisits do
  begin
    I := 0;
    while (I <= High(Links)) and (Links[I].Kind in Visited) do
      Inc(I);
    if Reader.Stopped or (I > High(Links)) then
      Break;
    Insert(Links[I].URL, Seen, 0);
    Page := Reader.Read(Links[I].URL);
    if OneOf(Page.Status, [0, 404, 410]) or (Page.Status >= 500) then
    begin
      Delete(Links, I, 1);
      Continue;
    end;
    if Links[I].Kind = pkChange then
      Break;
    Include(Visited, Links[I].Kind);
    Gather('page ' + Links[I].URL);
  end;

  if Links <> nil then
  begin
    Result.URL := Links[0].URL;
    Result.Kind := Links[0].Kind;
    Result.How := Links[0].Text;
    Result.Problem := '';
  end
  else if Result.Problem = '' then
    Result.Problem := 'its home page has no link that helps';
end;

{ TSiteThread }

constructor TSiteThread.Create(const Sites: TStringArray);
begin
  FSites := Copy(Sites);
  FReader := TWebReader.Create;
  FreeOnTerminate := True;
  inherited Create(False);
end;

destructor TSiteThread.Destroy;
begin
  inherited Destroy;
  FReader.Free;
end;

procedure TSiteThread.Forget;
begin
  Terminate;
  FReader.Stop;
end;

procedure TSiteThread.Execute;
var
  Started: QWord;
begin
  FLeft := Length(FSites);
  for FSite in FSites do
  begin
    if Terminated then
      Exit;
    AskSite;
    Dec(FLeft);
    if not Terminated then
      Synchronize(@Deliver);
    Started := GetTickCount64;
    while not Terminated and (FLeft > 0) and (GetTickCount64 - Started < FPause) do
      Sleep(50);
  end;
end;

// Forget may have come while this waited for the main thread.
procedure TSiteThread.Deliver;
begin
  if not Terminated then
    Report;
end;

{ TChangePageThread }

constructor TChangePageThread.Create(const Addresses: TStringArray; AOnFound: TFoundPageEvent);
begin
  FOnFound := AOnFound;
  FPause := SitePause;
  inherited Create(Addresses);
end;

procedure TChangePageThread.AskSite;
begin
  try
    FPage := FindChangePage(FSite, FReader);
  except
    on E: Exception do
    begin
      FPage := Default(TFoundPage);
      FPage.Address := FSite;
      FPage.Kind := pkNone;
      FPage.Problem := E.Message;
    end;
  end;
end;

procedure TChangePageThread.Report;
begin
  FOnFound(FPage, FLeft);
end;

end.
