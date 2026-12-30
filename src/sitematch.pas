unit sitematch;

{$mode ObjFPC}{$H+}

// Decides whether a saved login belongs to a web page or program. Only the host counts,
// never the title or the text of the page, as a fake page can copy those.

interface

// The host of a web address in lower case, without "www." and the port.
// Empty when there is none.
function HostOf(const URL: string): string;

// The address without page, query and user name, as those can hold secrets.
// Empty when there is none.
function SiteOf(const URL: string): string;

// True when the address after the host looks like a page for signing in, as
// one that asks for the name first and the password on the next step.
function SignInPage(const URL: string): boolean;
// accounts.example.com and the like, whatever the rest of the address says.
function SignInHost(const Host: string): boolean;

// The part somebody registered: shop.example.co.uk gives example.co.uk. Empty
// for an IP address and where the name above belongs to a host of many sites.
function OwnerDomain(const Host: string): string;

// 3 the same host, 2 one host is below the other, 1 the same owner's domain,
// 0 not the same site.
function SiteScore(const PageHost, SavedHost: string): integer;

// Sites of the same name under another ending, as amazon.de and amazon.com.
// Often the same owner and sometimes a fake, so only good for asking.
function AlikeHosts(const PageHost, SavedHost: string): boolean;

// True for a page without encryption when the login was saved for one with it.
// Anybody on the way could have made that page.
function LostEncryption(const PageURL, SavedURL: string): boolean;

// True when the login was saved for another port than the page has. At home that
// is often another device or program under the same name.
function OtherPort(const PageURL, SavedURL: string): boolean;

// SiteScore for a page on the phone, where the browser does not tell the port. A
// login saved for another one is never more than 1 there. 0 with LostEncryption.
function PhoneScore(const PageURL, SavedURL: string): integer;

// The address a box in a frame counts as on: the frame's own when it is of the
// same site as the page in the tab, nothing when it is a stranger's.
function FrameURL(const Own, Top: string): string;

// The address a page counts as on. The windows of the Steam program are pages of
// its own, and what one signs in to there is Steam's site. Only that program is
// believed, by the name of its file, as anybody could have a page of that name.
function ProgramPage(const URL, ProgramFile: string): string;

// What a program is remembered by. Empty for a browser, where the page counts,
// and when nothing is known.
function ProgramKey(const ProcessName, ClassName: string): string;

implementation

uses
  SysUtils, StrUtils;

const
  // under these every name belongs to somebody else
  SharedDomains: array[0..66] of string = ('github.io', 'gitlab.io', 'netlify.app',
    'vercel.app', 'pages.dev', 'workers.dev', 'web.app', 'firebaseapp.com', 'herokuapp.com',
    'blogspot.com', 'azurewebsites.net', 'cloudfront.net', 'amazonaws.com', 'appspot.com',
    'wordpress.com', 'myshopify.com', 'onrender.com', 'fly.dev', 'duckdns.org', 'ddns.net',
    'no-ip.org', 'wixsite.com', 'weebly.com', 'tumblr.com', 'ngrok.io', 'ngrok-free.app',
    'glitch.me', 'sharepoint.com', 'uk.com', 'us.com', 'eu.com', 'de.com', 'co.com', 'br.com', 'cn.com', 'ru.com',
    'sa.com', 'za.com', 'jpn.com', 'gb.net', 'uk.net', 'se.net', 'hu.net', 'in.net', 'r2.dev', 'webflow.io',
    'surge.sh', 'framer.app', 'deno.dev', 'synology.me', 'myds.me', 'myqnapcloud.com', 'replit.app', 'repl.co', 'blogspot.co.uk',
    'dyndns.org', 'hopto.org', 'zapto.org', 'sytes.net', 'noip.me', 'ddnss.de', 'freeddns.org', 'id.au', 'asn.au',
    'azurestaticapps.net', 'web.core.windows.net', 'b-cdn.net');
  SteamDomains: array[0..1] of string = ('steampowered.com', 'steamcommunity.com');
  // second labels that are part of the ending in many countries: co.uk, com.au
  SecondLabels: array[0..16] of string = ('me', 'ltd', 'plc', 'sch', 'nhs', 'co', 'com', 'org', 'net', 'gov', 'ac',
    'edu', 'gob', 'or', 'ne', 'go', 'nom');

// Host and port: what stands between :// and the path.
function Authority(const URL: string): string;
var
  I: integer;
begin
  Result := Trim(URL);
  I := Pos('://', Result);
  if I > 0 then
    Delete(Result, 1, I + 2);
  Result := ExtractDelimited(1, Result, ['/', '\', '?', '#']);
  // what stands before an @ is a user name, however much it looks like a host
  Delete(Result, 1, RPos('@', Result));
end;

function HostOf(const URL: string): string;
var
  I: integer;
begin
  Result := Trim(URL);
  I := Pos('://', Result);
  if I > 0 then
    if not AnsiMatchText(Copy(Result, 1, I - 1), ['http', 'https']) then
      Exit('');
  Result := Authority(URL);
  if (Result <> '') and (Result[1] <> '[') then
  begin
    I := Pos(':', Result);
    if I > 0 then
      SetLength(Result, I - 1);
  end;
  Result := LowerCase(Result);
  while EndsStr('.', Result) do
    SetLength(Result, Length(Result) - 1);
  if StartsStr('www.', Result) then
    Delete(Result, 1, 4);
end;

function SignInPage(const URL: string): boolean;
const
  Signs: array[0..13] of string = ('login', 'log-in', 'log_in', 'logon', 'signin', 'sign-in', 'sign_in',
    'authorize', 'oauth', 'openid', '/idp/', '/sso', '/auth/', '/auth?');
  Joining: array[0..3] of string = ('signup', 'sign-up', 'sign_up', 'regist');
var
  Rest: string;
begin
  Rest := LowerCase(Copy(URL, Length(SiteOf(URL)) + 1));
  Result := (SiteOf(URL) <> '') and (Rest.IndexOfAny(Signs) >= 0) and (Rest.IndexOfAny(Joining) < 0);
end;

function SignInHost(const Host: string): boolean;
begin
  Result := (Pos('.', Host) > 0) and AnsiMatchText(ExtractDelimited(1, Host, ['.']), ['account', 'accounts', 'auth', 'id', 'identity',
    'idp', 'login', 'logon', 'secure', 'signin', 'sso']);
end;

function SiteOf(const URL: string): string;
var
  I: integer;
begin
  Result := '';
  I := Pos('://', URL);
  if (I = 0) or (HostOf(URL) = '') then
    Exit;
  Result := LowerCase(Copy(URL, 1, I + 2) + Authority(URL));
end;

function OwnerDomain(const Host: string): string;
var
  Labels: TStringArray;
  N, Keep: integer;
  C: char;
  OnlyDigits: boolean;
begin
  Result := '';
  Labels := Host.Split(['.']);
  N := Length(Labels);
  if N < 2 then
    Exit;
  OnlyDigits := True;
  for C in Labels[N - 1] do
    OnlyDigits := OnlyDigits and (C in ['0'..'9']);
  if OnlyDigits then
    Exit;   // an IP address
  Keep := 2;
  if (Length(Labels[N - 1]) = 2) and AnsiMatchStr(Labels[N - 2], SecondLabels) then
    Keep := 3;
  if N < Keep then
    Exit;
  Result := Labels[N - 2] + '.' + Labels[N - 1];
  if Keep = 3 then
    Result := Labels[N - 3] + '.' + Result;
  if AnsiMatchStr(Result, SharedDomains) then
    Result := '';
end;

function SiteScore(const PageHost, SavedHost: string): integer;
var
  Owner: string;
begin
  Result := 0;
  if (PageHost = '') or (SavedHost = '') then
    Exit;
  if PageHost = SavedHost then
    Exit(3);
  Owner := OwnerDomain(PageHost);
  // one account for both
  if AnsiMatchStr(Owner, SteamDomains) and AnsiMatchStr(OwnerDomain(SavedHost), SteamDomains) and (Owner <> OwnerDomain(SavedHost)) then
    Exit(1);
  if (Owner = '') or (Owner <> OwnerDomain(SavedHost)) then
    Exit;
  if EndsStr('.' + SavedHost, PageHost) or EndsStr('.' + PageHost, SavedHost) then
    Result := 2
  else
    Result := 1;
end;

function AlikeHosts(const PageHost, SavedHost: string): boolean;
const
  // shorter names are shared by strangers all the time
  LeastLength = 4;
var
  Page, Saved, Name: string;
begin
  Page := OwnerDomain(PageHost);
  Saved := OwnerDomain(SavedHost);
  Name := Copy(Page, 1, Pos('.', Page));
  Result := (Page <> Saved) and (Length(Name) > LeastLength) and (Name = Copy(Saved, 1, Pos('.', Saved)));
end;

function LostEncryption(const PageURL, SavedURL: string): boolean;
begin
  Result := StartsText('http://', Trim(PageURL)) and not StartsText('http://', Trim(SavedURL)) and
    // an address without http or https is opened with https, except at home
    (StartsText('https://', Trim(SavedURL)) or (OwnerDomain(HostOf(SavedURL)) <> ''));
end;

// The port in an address, or '' when there is none.
function PortIn(const URL: string): string;
var
  I: integer;
begin
  Result := Authority(URL);
  Delete(Result, 1, RPos(']', Result));
  I := Pos(':', Result);
  if I = 0 then
    Exit('');
  Delete(Result, 1, I);
end;

function OtherPort(const PageURL, SavedURL: string): boolean;

  function PortOf(const URL: string): string;
  begin
    Result := PortIn(URL);
    if Result <> '' then
      Exit;
    if StartsText('http://', Trim(URL)) then
      Result := '80'
    else
      Result := '443';
  end;

begin
  Result := (PortIn(SavedURL) <> '') and (PortOf(PageURL) <> PortOf(SavedURL));
end;

function PhoneScore(const PageURL, SavedURL: string): integer;
begin
  if LostEncryption(PageURL, SavedURL) then
    Exit(0);
  Result := SiteScore(HostOf(PageURL), HostOf(SavedURL));
  if (Result > 1) and OtherPort(PageURL, SavedURL) then
    Result := 1;
end;

function FrameURL(const Own, Top: string): string;
begin
  Result := '';
  if (Own <> '') and ((Own = Top) or (SiteScore(HostOf(Own), HostOf(Top)) > 0)) then
    Result := Own;
end;

function ProgramPage(const URL, ProgramFile: string): string;
begin
  Result := URL;
  if AnsiMatchText(ExtractFileName(ProgramFile), ['steamwebhelper', 'steamwebhelper.exe']) and (HostOf(URL) = 'steamloopback.host') then
    Result := 'https://store.steampowered.com/login/';
end;

function ProgramKey(const ProcessName, ClassName: string): string;
const
  Browsers: array[0..13] of string = ('firefox', 'librewolf', 'chrome', 'chromium', 'brave', 'opera',
    'vivaldi', 'edge', 'msedge', 'safari', 'epiphany', 'konqueror', 'midori', 'qutebrowser');
var
  word: string;
begin
  Result := Trim(LowerCase(ProcessName + ' ' + ClassName));
  // whole words only: "ledger" is no browser
  for word in Result.Split([' ', '-', '_', '.']) do
    if AnsiMatchStr(word, Browsers) then
      Exit('');
  // often both are the same word
  if SameText(ProcessName, ClassName) then
    Result := LowerCase(ProcessName);
end;

end.
