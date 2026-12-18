unit Passkeys;

{$mode ObjFPC}{$H+}

// Passkeys (WebAuthn) kept in the vault: what is made when a site asks for a
// new one, and the signature when it asks to sign in with one. The caller
// speaks to the browser and builds the JSON of WebAuthn; this unit has the
// bytes.

// A passkey is one line in an entry: the site it is for (the relying party),
// the credential ID, the user handle the site gave, the algorithm and the
// private key, base64url, with a space between them. Ed25519 when the site
// takes it, P-256 otherwise.

interface

uses
  Classes, SysUtils;

type
  EPasskey = class(Exception);

  TPasskey = record
    Site: string;          // the relying party ID, a host such as example.com
    ID: TBytes;            // the credential ID
    User: TBytes;          // the user handle
    Algorithm: integer;    // COSE: -8 Ed25519, -7 ES256
    PrivateKey: TBytes;
  end;

  TNewPasskey = record
    Passkey: TPasskey;
    Line: string;          // for the entry
    // what the site gets
    AuthenticatorData: TBytes;
    AttestationObject: TBytes;
    PublicKey: TBytes;     // SubjectPublicKeyInfo in DER
  end;

  TPasskeySignature = record
    AuthenticatorData: TBytes;
    Signature: TBytes;
  end;

const
  CoseEd25519 = -8;
  CoseES256 = -7;

// The algorithms are those the site offers, the one it likes best first.
// Raises EPasskey when none of them is known here.
function NewPasskey(const Site: string; const User: TBytes; const Algorithms: array of integer; UserVerified: boolean): TNewPasskey;
function SignWithPasskey(const Passkey: TPasskey; const ClientDataHash: TBytes; UserVerified: boolean): TPasskeySignature;

function PasskeyLine(const Passkey: TPasskey): string;
// Raises EPasskey when it is none.
function ReadPasskeyLine(const Line: string): TPasskey;

// True when Site may be used by a page of Host: the same, or Host is below it.
// A site that is only a public suffix, such as com or co.uk, is never valid.
function SiteFitsHost(const Site, Host: string): boolean;

function Base64Url(const Data: TBytes): string;
function FromBase64Url(const Text: string): TBytes;

implementation

uses
  StrUtils, Base64, CborData, CurveKeys, VaultCrypt, SiteMatch, ClpDigestUtilities, ClpEd25519Parameters, ClpIEd25519Parameters,
  ClpEd25519Signer, ClpIEd25519Signer;

const
  // up, verified, may be on more than one device, is on more than one: the
  // vault goes to the computers
  FlagUserPresent = $01;
  FlagUserVerified = $04;
  FlagBackupEligible = $08;
  FlagBackedUp = $10;
  FlagCredential = $40;
  IDSize = 16;
  // Agneta's own, so a site can tell its passkeys apart: random, once
  Aaguid = 'b5f2c3a8d1e6479a8c40e7a39d6f2b14';
  SpkiES256 = '3059301306072a8648ce3d020106082a8648ce3d030107034200';
  SpkiEd25519 = '302a300506032b6570032100';

function Base64Url(const Data: TBytes): string;
var
  Raw: rawbytestring;
begin
  Raw := '';
  SetLength(Raw, Length(Data));
  if Length(Data) > 0 then
    Move(Data[0], Raw[1], Length(Data));
  Result := EncodeStringBase64(Raw);
  Result := StringReplace(StringReplace(TrimRightSet(Result, ['=']), '+', '-', [rfReplaceAll]), '/', '_', [rfReplaceAll]);
end;

function FromBase64Url(const Text: string): TBytes;
var
  S: string;
  C: char;
begin
  for C in Text do
    if not (C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '=']) then
      raise EPasskey.Create('This is not base64url.');
  S := StringReplace(StringReplace(Text, '-', '+', [rfReplaceAll]), '_', '/', [rfReplaceAll]);
  while Length(S) mod 4 <> 0 do
    S := S + '=';
  S := DecodeStringBase64(S, True);
  Result := nil;
  SetLength(Result, Length(S));
  if Length(S) > 0 then
    Move(S[1], Result[0], Length(S));
end;

function Sha256(const Data: TBytes): TBytes;
begin
  Result := TDigestUtilities.CalculateDigest('SHA-256', Data);
end;

function Flags(UserVerified: boolean): byte;
begin
  Result := FlagUserPresent or FlagBackupEligible or FlagBackedUp;
  if UserVerified then
    Result := Result or FlagUserVerified;
end;

// The counter stays 0: a passkey on more than one device cannot count.
function DataStart(const Site: string; Flag: byte): TBytes;
begin
  Result := Concat(Sha256(BytesOf(Site)), TBytes.Create(Flag, 0, 0, 0, 0));
end;

function EdPublic(const PrivateKey: TBytes): TBytes;
begin
  SetLength(Result, 32);
  (TEd25519PrivateKeyParameters.Create(PrivateKey) as IEd25519PrivateKeyParameters).GeneratePublicKey.Encode(Result, 0);
end;

function EdSign(const PrivateKey, Message: TBytes): TBytes;
var
  Signer: IEd25519Signer;
begin
  Signer := TEd25519Signer.Create;
  Signer.Init(True, TEd25519PrivateKeyParameters.Create(PrivateKey) as IEd25519PrivateKeyParameters);
  Signer.BlockUpdate(Message, 0, Length(Message));
  Result := Signer.GenerateSignature;
end;

function NewPasskey(const Site: string; const User: TBytes; const Algorithms: array of integer; UserVerified: boolean): TNewPasskey;
var
  Algorithm: integer;
  Point, Cose: TBytes;
begin
  if (Site = '') or (Length(User) = 0) or (Length(User) > 64) then
    raise EPasskey.Create('The site asked for a passkey without a name or a user.');
  Result := Default(TNewPasskey);
  for Algorithm in Algorithms do
    if (Algorithm = CoseEd25519) or (Algorithm = CoseES256) then
    begin
      Result.Passkey.Algorithm := Algorithm;
      Break;
    end;
  if Result.Passkey.Algorithm = 0 then
    raise EPasskey.Create('The site wants a kind of passkey Agneta cannot make.');
  Result.Passkey.Site := Site;
  Result.Passkey.User := Copy(User);
  Result.Passkey.ID := RandomBytes(IDSize);
  if Result.Passkey.Algorithm = CoseEd25519 then
  begin
    Result.Passkey.PrivateKey := RandomBytes(32);
    Point := EdPublic(Result.Passkey.PrivateKey);
    // key type OKP, the algorithm, curve Ed25519, x
    Cose := CborMap([CborNumber(1), CborNumber(1), CborNumber(3), CborNumber(CoseEd25519), CborNumber(-1), CborNumber(6), CborNumber(-2), CborBytes(Point)]);
    Result.PublicKey := Concat(HexToBytes(SpkiEd25519), Point);
  end
  else
  begin
    NewCurveKeys(Result.Passkey.PrivateKey, Point);
    // key type EC2, the algorithm, curve P-256, x, y
    Cose := CborMap([CborNumber(1), CborNumber(2), CborNumber(3), CborNumber(CoseES256), CborNumber(-1), CborNumber(1), CborNumber(-2),
      CborBytes(Copy(Point, 1, 32)), CborNumber(-3), CborBytes(Copy(Point, 33, 32))]);
    Result.PublicKey := Concat(HexToBytes(SpkiES256), Point);
  end;
  Result.AuthenticatorData := Concat(DataStart(Site, Flags(UserVerified) or FlagCredential), HexToBytes(Aaguid), TBytes.Create(0, IDSize), Result.Passkey.ID, Cose);
  // no attestation: nothing says which program made it
  Result.AttestationObject := CborMap([CborText('fmt'), CborText('none'), CborText('attStmt'), CborMap([]), CborText('authData'), CborBytes(Result.AuthenticatorData)]);
  Result.Line := PasskeyLine(Result.Passkey);
end;

function SignWithPasskey(const Passkey: TPasskey; const ClientDataHash: TBytes; UserVerified: boolean): TPasskeySignature;
var
  Message: TBytes;
begin
  if Length(ClientDataHash) <> 32 then
    raise EPasskey.Create('The request to sign in is not whole.');
  Result.AuthenticatorData := DataStart(Passkey.Site, Flags(UserVerified));
  Message := Concat(Result.AuthenticatorData, ClientDataHash);
  if Passkey.Algorithm = CoseEd25519 then
    Result.Signature := EdSign(Passkey.PrivateKey, Message)
  else
    Result.Signature := CurveSign(Passkey.PrivateKey, Message);
end;

function PasskeyLine(const Passkey: TPasskey): string;
begin
  Result := Format('%s %s %s %d %s', [Passkey.Site, Base64Url(Passkey.ID), Base64Url(Passkey.User), Passkey.Algorithm, Base64Url(Passkey.PrivateKey)]);
end;

function ReadPasskeyLine(const Line: string): TPasskey;
var
  Parts: TStringArray;
begin
  Parts := Line.Split([' ']);
  try
    if Length(Parts) <> 5 then
      Abort;
    Result.Site := Parts[0];
    Result.ID := FromBase64Url(Parts[1]);
    Result.User := FromBase64Url(Parts[2]);
    Result.Algorithm := StrToInt(Parts[3]);
    Result.PrivateKey := FromBase64Url(Parts[4]);
    if (Result.Site = '') or (Length(Result.ID) = 0) or (Length(Result.PrivateKey) <> 32) or ((Result.Algorithm <> CoseEd25519) and (Result.Algorithm <> CoseES256)) then
      Abort;
  except
    on E: Exception do
      raise EPasskey.Create('This passkey is damaged.');
  end;
end;

function SiteFitsHost(const Site, Host: string): boolean;
var
  S, H, Owner: string;
begin
  S := LowerCase(Site);
  H := LowerCase(Host);
  Owner := OwnerDomain(H);
  // the part a registrar sells under, such as co.uk, is never a site by itself
  Result := (S <> '') and (Owner <> '') and ((S = H) or EndsStr('.' + S, H)) and ((S = Owner) or EndsStr('.' + Owner, S));
end;

end.
