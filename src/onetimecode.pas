unit OneTimeCode;

{$mode ObjFPC}{$H+}

// One-time codes (RFC 6238) from the secret a site shows when two-step
// sign-in is set up: either the plain base32 text or an otpauth:// address.

interface

uses
  Classes, SysUtils;

type
  TCodeSetup = record
    Secret: TBytes;
    Algorithm: string;   // SHA-1, SHA-256 or SHA-512
    Digits, Period: integer;
  end;

  // One of the codes another program exported, or a QR code has.
  TCodeLabel = record
    Issuer, Account: string;
    Setup: string;       // for ReadCodeSetup
  end;
  TCodeLabels = array of TCodeLabel;

  // The export was made with a password.
  ECodesLocked = class(Exception);

function ReadCodeSetup(const Text: string; out Setup: TCodeSetup): boolean;
// Reads otpauth:// addresses, one on each line, what Google Authenticator
// shows to move its codes, and the plain exports of Aegis and andOTP. Skipped
// counts the kinds Agneta has no codes for.
function ReadCodeList(const Text: string; out Skipped: integer): TCodeLabels;
function CodeAt(const Setup: TCodeSetup; UnixTime: int64): string;
function CodeNow(const Setup: TCodeSetup): string;
// Seconds until the code after this one.
function SecondsLeft(const Setup: TCodeSetup; UnixTime: int64): integer;

implementation

uses
  Math, DateUtils, StrUtils, URIParser, Base64, fpjson, jsonparser, SbpBase32, ClpPack, ClpMacUtilities, ClpKeyParameter, ClpIKeyParameter;

function FromBase32(const Text: string; out Data: TBytes): boolean;
begin
  try
    Data := TBase32.Rfc4648.Decode(DelChars(DelChars(Text, ' '), '-'));
  except
    on Exception do
      Data := nil;
  end;
  Result := Data <> nil;
end;

function ReadCodeSetup(const Text: string; out Setup: TCodeSetup): boolean;
var
  Params: TStringList;
  S: string;
begin
  Setup := Default(TCodeSetup);
  Setup.Algorithm := 'SHA-1';
  Setup.Digits := 6;
  Setup.Period := 30;
  S := Trim(Text);
  if Pos('otpauth://totp/', LowerCase(S)) = 1 then
  begin
    Params := TStringList.Create;
    try
      Params.Delimiter := '&';
      Params.StrictDelimiter := True;
      Params.DelimitedText := ParseURI(S).Params;
      S := Params.Values['secret'];
      Setup.Digits := StrToIntDef(Params.Values['digits'], 6);
      Setup.Period := StrToIntDef(Params.Values['period'], 30);
      case UpperCase(Params.Values['algorithm']) of
        '', 'SHA1': ;
        'SHA256': Setup.Algorithm := 'SHA-256';
        'SHA512': Setup.Algorithm := 'SHA-512';
        else
          Exit(False);
      end;
    finally
      Params.Free;
    end;
  end;
  Result := (Setup.Digits in [6..8]) and (Setup.Period > 0) and FromBase32(S, Setup.Secret);
end;

// %20 and the like.
function Decoded(const S: string): string;
var
  I, N: integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '%') and (I + 2 <= Length(S)) and TryStrToInt('$' + Copy(S, I + 1, 2), N) then
    begin
      Result := Result + Chr(N);
      Inc(I, 2);
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

function Encoded(const S: string): string;
var
  C: char;
begin
  Result := '';
  for C in S do
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~', '@'] then
      Result := Result + C
    else
      Result := Result + '%' + IntToHex(Ord(C), 2);
end;

// The value of a parameter in an address.
function Param(const Address, Name: string): string;
var
  Part: string;
begin
  Result := '';
  for Part in Copy(Address, Pos('?', Address) + 1).Split(['&']) do
    if SameText(Copy(Part, 1, Length(Name) + 1), Name + '=') then
      Exit(Decoded(Copy(Part, Length(Name) + 2)));
end;

// Adds it when a code can be made of it.
procedure AddCode(var List: TCodeLabels; var Skipped: integer; Issuer, Account: string; const Secret, Algorithm: string; Digits, Period: integer);
var
  Item: TCodeLabel;
  Setup: TCodeSetup;
  At: integer;
begin
  // many write it into the name again
  At := Pos(':', Account);
  if (At > 0) and ((Issuer = '') or SameText(Trim(Copy(Account, 1, At - 1)), Trim(Issuer))) then
  begin
    Issuer := Copy(Account, 1, At - 1);
    Delete(Account, 1, At);
  end;
  Item.Issuer := Trim(Issuer);
  Item.Account := Trim(Account);
  Item.Setup := 'otpauth://totp/' + Encoded(Item.Issuer) + ':' + Encoded(Item.Account) + '?secret=' + DelChars(DelChars(Secret, ' '), '=') + '&issuer=' + Encoded(Item.Issuer);
  if (Algorithm <> '') and not SameText(Algorithm, 'SHA1') then
    Item.Setup := Item.Setup + '&algorithm=' + UpperCase(Algorithm);
  if Digits <> 6 then
    Item.Setup := Item.Setup + '&digits=' + IntToStr(Digits);
  if Period <> 30 then
    Item.Setup := Item.Setup + '&period=' + IntToStr(Period);
  if ReadCodeSetup(Item.Setup, Setup) then
    Insert(Item, List, Length(List))
  else
    Inc(Skipped);
end;

// Google's own format: a list of records in the way of protocol buffers.
procedure ReadMigration(const Address: string; var List: TCodeLabels; var Skipped: integer);
const
  Algorithms: array[0..4] of string = ('', '', 'SHA256', 'SHA512', 'MD5');
var
  Data, Part, Secret, Name, Issuer: string;
  At, Inner, Tag: integer;
  Algorithm, Digits, Kind: int64;

  function Number(const S: string; var P: integer): int64;
  var
    Shift: integer;
  begin
    Result := 0;
    Shift := 0;
    while (P <= Length(S)) and (Shift < 63) do
    begin
      Result := Result or (int64(Ord(S[P]) and $7F) shl Shift);
      Inc(P);
      if Ord(S[P - 1]) < $80 then
        Exit;
      Inc(Shift, 7);
    end;
  end;

  // Steps over a number, or takes a text out.
  function Piece(const S: string; var P: integer; ATag: integer; out Value: int64): string;
  begin
    Result := '';
    Value := Number(S, P);
    if ATag and 7 <> 2 then
      Exit;
    if (Value < 0) or (Value > Length(S) - P + 1) then
      Value := Length(S) - P + 1;
    Result := Copy(S, P, Value);
    Inc(P, Value);
  end;

var
  Value: int64;
  S: string;
begin
  // a plus sign may have come through as it is
  try
    Data := DecodeStringBase64(StringReplace(Param(Address, 'data'), ' ', '+', [rfReplaceAll]));
  except
    on E: EStreamError do
      Exit;
  end;
  At := 1;
  while At <= Length(Data) do
  begin
    Tag := Number(Data, At);
    Part := Piece(Data, At, Tag, Value);
    if Tag <> 1 shl 3 or 2 then
      Continue;
    Secret := '';
    Name := '';
    Issuer := '';
    Algorithm := 1;
    Digits := 1;
    Kind := 2;
    Inner := 1;
    while Inner <= Length(Part) do
    begin
      Tag := Number(Part, Inner);
      S := Piece(Part, Inner, Tag, Value);
      case Tag shr 3 of
        1: Secret := S;
        2: Name := S;
        3: Issuer := S;
        4: Algorithm := Value;
        5: Digits := Value;
        6: Kind := Value;
      end;
    end;
    if (Kind <> 2) or (Algorithm < 0) or (Algorithm > 3) then
      Inc(Skipped)
    else
      AddCode(List, Skipped, Issuer, Name, TBase32.Rfc4648.Encode(BytesOf(Secret)), Algorithms[Algorithm], 6 + 2 * Ord(Digits = 2), 30);
  end;
end;

procedure ReadExport(Data: TJSONData; var List: TCodeLabels; var Skipped: integer);
var
  Items: TJSONArray;
  Item, Info: TJSONObject;
  Value: TJSONEnum;
begin
  Items := nil;
  if Data is TJSONArray then
    Items := TJSONArray(Data)
  else if (Data is TJSONObject) and (TJSONObject(Data).Find('db') <> nil) then
  begin
    if TJSONObject(Data).Find('db') is TJSONString then
      raise ECodesLocked.Create('This export is protected with a password, which Agneta cannot open. Export again without a password, and delete that file afterwards.');
    if TJSONObject(Data).Find('db') is TJSONObject then
      Items := TJSONObject(TJSONObject(Data).Find('db')).Get('entries', TJSONArray(nil));
  end;
  if Items = nil then
    Exit;
  for Value in Items do
    if Value.Value is TJSONObject then
    begin
      Item := TJSONObject(Value.Value);
      // Aegis keeps the numbers one level down and calls it algo
      Info := Item.Get('info', Item);
      if not SameText(Item.Get('type', ''), 'totp') then
        Inc(Skipped)
      else
        AddCode(List, Skipped, Item.Get('issuer', ''), Item.Get('name', Item.Get('label', '')), Info.Get('secret', ''),
          Info.Get('algo', Info.Get('algorithm', '')), Info.Get('digits', 6), Info.Get('period', 30));
    end;
end;

function ReadCodeList(const Text: string; out Skipped: integer): TCodeLabels;
var
  Line, S: string;
  Data: TJSONData;
begin
  Result := nil;
  Skipped := 0;
  if (Trim(Text) <> '') and (Trim(Text)[1] in ['{', '[']) then
  begin
    Data := nil;
    try
      try
        Data := GetJSON(Text);
      except
        on E: Exception do
          Exit;
      end;
      ReadExport(Data, Result, Skipped);
    finally
      Data.Free;
    end;
    Exit;
  end;
  for Line in Text.Split([#10, #13]) do
  begin
    S := Trim(Line);
    if StartsText('otpauth-migration://', S) then
      ReadMigration(S, Result, Skipped)
    else if StartsText('otpauth://totp/', S) then
      AddCode(Result, Skipped, Param(S, 'issuer'), Decoded(Copy(S, 16, Pos('?', S + '?') - 16)), Param(S, 'secret'), Param(S, 'algorithm'),
        StrToIntDef(Param(S, 'digits'), 6), StrToIntDef(Param(S, 'period'), 30))
    else if StartsText('otpauth://', S) then
      Inc(Skipped);
  end;
end;

function CodeAt(const Setup: TCodeSetup; UnixTime: int64): string;
var
  Hash: TBytes;
  N: longword;
begin
  Hash := TMacUtilities.CalculateMac('HMAC-' + Setup.Algorithm, TKeyParameter.Create(Setup.Secret) as IKeyParameter, TPack.UInt64_To_BE(uint64(UnixTime div Setup.Period)));
  N := TPack.BE_To_UInt32(Hash, Hash[High(Hash)] and $0F) and $7FFFFFFF;
  Result := Format('%.*d', [Setup.Digits, N mod Round(IntPower(10, Setup.Digits))]);
end;

function CodeNow(const Setup: TCodeSetup): string;
begin
  Result := CodeAt(Setup, DateTimeToUnix(Now, False));
end;

function SecondsLeft(const Setup: TCodeSetup; UnixTime: int64): integer;
begin
  Result := Setup.Period - UnixTime mod Setup.Period;
end;

end.
