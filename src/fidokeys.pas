unit FidoKeys;

{$mode ObjFPC}{$H+}

// Gets the secret that opens a vault from a FIDO2 security key, such as a
// YubiKey. The key keeps a credential for Agneta. Asked with the salt of the
// vault it answers with HMAC-SHA-256 of that salt, under a secret that never
// leaves the key (hmac-secret in CTAP2). It wants a touch for that, and it has
// one answer for whoever gave its PIN and another for whoever did not.

// The commands are CBOR. Over USB they travel in reports of 64 bytes (CTAPHID).
// Each system reaches the reports in its own include: fidokeyslinux.inc. A
// system without one finds no key.

interface

uses
  Classes, SysUtils;

type
  EFidoKey = class(Exception)
  public
    // what the key answered, 0 when the trouble was something else
    Status: byte;
    constructor CreateStatus(AStatus: byte);
  end;

  { TFidoLine }

  // The way to one key: a CTAP2 command and its parameters go out, the answer
  // comes back.
  TFidoLine = class
  protected
    FCanceled: boolean;
    FWantsTouch: boolean;
  public
    // Raises EFidoKey when the key refuses.
    function Ask(Command: byte; const Parameters: TBytes): TBytes; virtual; abstract;
    // From another thread: ends the wait for a touch, and Ask raises with
    // FidoCanceled.
    procedure Cancel;
    // The key blinks and waits for a finger.
    property WantsTouch: boolean read FWantsTouch;
  end;

  { THidLine }

  // A key behind USB.
  THidLine = class(TFidoLine)
  private
    FChannel: longword;
    procedure Send(Channel: longword; Command: byte; const Payload: TBytes);
    function Receive(Channel: longword; Command: byte): TBytes;
    procedure OpenChannel;
  protected
    // A report is 64 bytes. ReadReport is False when none came in time.
    procedure WriteReport(const Report: TBytes); virtual; abstract;
    function ReadReport(out Report: TBytes; Milliseconds: integer): boolean; virtual; abstract;
  public
    function Ask(Command: byte; const Parameters: TBytes): TBytes; override;
  end;

  TFidoKeyInfo = record
    KeepsSecrets: boolean;   // can make the secret for a vault
    HasPin: boolean;
    PinProtocol: integer;    // 1 or 2: how the PIN and the salt are hidden on the way
    Permissions: boolean;    // takes the PIN for one purpose alone
  end;

const
  // the statuses a window has its own words or its own way for
  FidoWrongPin = $31;
  FidoCanceled = $2D;
  FidoSecretSize = 32;

// The security keys that are plugged in, by a name for OpenFidoKey.
function FidoKeysHere: TStringArray;
function OpenFidoKey(const Name: string): TFidoLine;

function ReadKeyInfo(Line: TFidoLine): TFidoKeyInfo;
// How often a wrong PIN may still be tried before the key shuts for good.
function PinTriesLeft(Line: TFidoLine): integer;
// A new credential on the key, which wants a touch. A key with a PIN makes it
// only with that PIN. The credential is what the key needs to find its secret
// again, and it is no secret itself.
function NewVaultCredential(Line: TFidoLine; const Pin: string): TBytes;
// The 32 bytes the key makes of the 32 bytes of Salt, after a touch. With
// Pin = '' it is the answer without the PIN.
function VaultSecret(Line: TFidoLine; const Credential, Salt: TBytes; const Pin: string): TBytes;
// A new PIN for the key; with OldPin '' the first one. The secrets of the
// credentials stay as they were. NewPin needs 4 to 63 bytes.
procedure ChangeKeyPin(Line: TFidoLine; const OldPin, NewPin: string);

implementation

uses
  {$IFDEF LINUX}
  BaseUnix,
  {$ENDIF}
  Math, CborData, CurveKeys, VaultCrypt, ClpPack, ClpDigestUtilities, ClpMacUtilities, ClpKeyParameter, ClpIKeyParameter, ClpParametersWithIV,
  ClpIBufferedCipher, ClpCipherUtilities;

const
  // who the credential is for; a web site has its address here
  RelyingParty = 'us.tonystone.agneta';

  // CTAP2 commands
  MakeCredential = 1;
  GetAssertion = 2;
  GetInfo = 4;
  ClientPin = 6;
  // what ClientPin is asked for
  PinTries = 1;
  KeyAgreement = 2;
  Token = 5;
  SetPin = 3;
  ChangePin = 4;
  TokenFor = 9;
  // what a token is for
  ForMaking = 1;
  ForAsking = 2;

  // in the data a key signs: flags after the hash of RelyingParty, then a
  // counter, and with a new credential the model of the key and the length of
  // the credential
  FlagsAt = 32;
  DataSize = 37;
  CredentialAt = DataSize + 18;
  HasCredential = $40;
  HasExtensions = $80;

  // CTAPHID
  ReportSize = 64;
  FirstRoom = ReportSize - 7;
  NextRoom = ReportSize - 5;
  MostPayload = FirstRoom + 128 * NextRoom;
  Broadcast = $FFFFFFFF;
  HidInit = $86;
  HidCbor = $90;
  HidCancel = $91;
  HidKeepAlive = $BB;
  HidError = $BF;
  CanCbor = 4;
  TouchNeeded = 2;
  // a key that works says so ten times a second
  Patience = 3000;

  HashSize = 32;
  BlockSize = 16;
  Unexpected = 'The security key gave an answer Agneta did not expect. Take it out, put it in again and try once more.';

function StatusText(Status: byte): string;
begin
  case Status of
    FidoWrongPin: Result := 'That PIN is wrong.';
    $32: Result := 'The key has locked its PIN after too many wrong ones. Only resetting the key opens it again, and that erases what it holds.';
    $34: Result := 'Three wrong PINs in a row. Unplug the key, plug it in again and try once more.';
    $35: Result := 'This security key has no PIN.';
    $36: Result := 'This security key wants its PIN.';
    $37: Result := 'The security key does not take a PIN like that.';
    $2E: Result := 'This security key does not open this vault.';
    $27, $2F: Result := 'The key was not touched in time.';
    FidoCanceled: Result := 'Canceled.';
    $28: Result := 'The security key is full.';
    else
      Result := Format('The security key refused (error %d). Take it out, put it in again and try once more.', [Status]);
  end;
end;

constructor EFidoKey.CreateStatus(AStatus: byte);
begin
  inherited Create(StatusText(AStatus));
  Status := AStatus;
end;

{ TFidoLine }

procedure TFidoLine.Cancel;
begin
  FCanceled := True;
end;

{ THidLine }

procedure THidLine.Send(Channel: longword; Command: byte; const Payload: TBytes);
var
  Report: TBytes;
  At, Sequence: integer;
begin
  if Length(Payload) > MostPayload then
    raise EFidoKey.Create('That is more than a security key takes.');
  Report := Concat(TPack.UInt32_To_BE(Channel), TBytes.Create(Command, Length(Payload) shr 8, Length(Payload) and 255), Copy(Payload, 0, FirstRoom));
  // the rest of a report is zeros
  SetLength(Report, ReportSize);
  WriteReport(Report);
  At := FirstRoom;
  Sequence := 0;
  while At < Length(Payload) do
  begin
    Report := Concat(TPack.UInt32_To_BE(Channel), TBytes.Create(Sequence), Copy(Payload, At, NextRoom));
    SetLength(Report, ReportSize);
    WriteReport(Report);
    Inc(At, NextRoom);
    Inc(Sequence);
  end;
end;

function THidLine.Receive(Channel: longword; Command: byte): TBytes;
var
  Report: TBytes;
  Size, Sequence: integer;
  Told: boolean;
begin
  Result := nil;
  Size := -1;
  Sequence := 0;
  Told := False;
  try
    while Length(Result) <> Size do
    begin
      if not ReadReport(Report, Patience) then
        raise EFidoKey.Create('The security key does not answer. Take it out, put it in again and try once more.');
      // other programs talk to the key on channels of their own
      if (Length(Report) <> ReportSize) or (TPack.BE_To_UInt32(Report) <> Channel) then
        Continue;
      if Size >= 0 then
      begin
        if Report[4] <> Sequence then
          raise EFidoKey.Create(Unexpected);
        Inc(Sequence);
        Result := Concat(Result, Copy(Report, 5, Min(NextRoom, Size - Length(Result))));
      end
      else if Report[4] = HidKeepAlive then
      begin
        FWantsTouch := Report[7] = TouchNeeded;
        if FCanceled and not Told then
          Send(Channel, HidCancel, nil);
        Told := FCanceled;
      end
      else if Report[4] = HidError then
        raise EFidoKey.CreateFmt('The security key cannot take the request (error %d).', [Report[7]])
      else if Report[4] <> Command then
        raise EFidoKey.Create(Unexpected)
      else
      begin
        Size := Report[5] shl 8 or Report[6];
        Result := Copy(Report, 7, Min(FirstRoom, Size));
      end;
    end;
  finally
    FWantsTouch := False;
  end;
end;

procedure THidLine.OpenChannel;
var
  Nonce, Answer: TBytes;
begin
  Nonce := RandomBytes(8);
  Send(Broadcast, HidInit, Nonce);
  // the answer to somebody else's greeting has another nonce
  repeat
    Answer := Receive(Broadcast, HidInit);
  until (Length(Answer) >= 17) and SameBytes(Copy(Answer, 0, Length(Nonce)), Nonce);
  if Answer[16] and CanCbor = 0 then
    raise EFidoKey.Create('This security key is of the older kind (U2F), which cannot make the secret for a vault.');
  FChannel := TPack.BE_To_UInt32(Answer, Length(Nonce));
end;

function THidLine.Ask(Command: byte; const Parameters: TBytes): TBytes;
begin
  if FChannel = 0 then
    OpenChannel;
  Send(FChannel, HidCbor, Concat(TBytes.Create(Command), Parameters));
  Result := Receive(FChannel, HidCbor);
  if Length(Result) = 0 then
    raise EFidoKey.Create(Unexpected);
  if Result[0] <> 0 then
    raise EFidoKey.CreateStatus(Result[0]);
  Delete(Result, 0, 1);
end;

{$IF DEFINED(LINUX) AND NOT DEFINED(ANDROID)}
{$I fidokeyslinux.inc}
{$ELSE}

function FidoKeysHere: TStringArray;
begin
  Result := nil;
end;

function OpenFidoKey(const Name: string): TFidoLine;
begin
  raise EFidoKey.Create('Agneta does not reach security keys on this system yet.');
end;

{$ENDIF}

{ Hiding the PIN and the salt on the way }

type
  // What the computer and the key agreed on for one conversation.
  TAgreed = record
    Protocol: integer;
    Point: TBytes;      // ours, for the key
    MarkKey: TBytes;
    CipherKey: TBytes;
  end;

function Sha256(const Data: TBytes): TBytes;
begin
  Result := TDigestUtilities.CalculateDigest('SHA-256', Data);
end;

function Hmac(const Key, Data: TBytes): TBytes;
begin
  Result := TMacUtilities.CalculateMac('HMAC-SHA256', TKeyParameter.Create(Key) as IKeyParameter, Data);
end;

// AES-256-CBC without padding: all that goes through is whole blocks.
function Blocks(Encrypt: boolean; const Key, IV, Data: TBytes): TBytes;
var
  Cipher: IBufferedCipher;
begin
  if (Length(Data) = 0) or (Length(Data) mod BlockSize <> 0) then
    raise EFidoKey.Create(Unexpected);
  Cipher := TCipherUtilities.GetCipher('AES/CBC/NOPADDING');
  Cipher.Init(Encrypt, TParametersWithIV.Create(TKeyParameter.Create(Key) as IKeyParameter, IV));
  Result := Cipher.DoFinal(Data);
end;

// The first protocol has no IV, the second one sends a random one ahead.
function Seal(const Agreed: TAgreed; const Plain: TBytes): TBytes;
var
  IV: TBytes;
begin
  if Agreed.Protocol = 1 then
    Exit(Blocks(True, Agreed.CipherKey, BytesOf(StringOfChar(#0, BlockSize)), Plain));
  IV := RandomBytes(BlockSize);
  Result := Concat(IV, Blocks(True, Agreed.CipherKey, IV, Plain));
end;

function Open(const Agreed: TAgreed; const Sealed: TBytes): TBytes;
begin
  if Agreed.Protocol = 1 then
    Result := Blocks(False, Agreed.CipherKey, BytesOf(StringOfChar(#0, BlockSize)), Sealed)
  else
    Result := Blocks(False, Agreed.CipherKey, Copy(Sealed, 0, BlockSize), Copy(Sealed, BlockSize, MaxInt));
end;

// Proof that a message comes from whoever has Key. The first protocol sends
// half of it.
function Mark(Protocol: integer; const Key, Message: TBytes): TBytes;
begin
  Result := Hmac(Key, Message);
  if Protocol = 1 then
    SetLength(Result, BlockSize);
end;

// A point as a COSE key, the way a key sends and takes it.
function PointToCbor(const Point: TBytes): TBytes;
begin
  // an elliptic curve key, for an agreement, on P-256, x, y
  Result := CborMap([CborNumber(1), CborNumber(2), CborNumber(3), CborNumber(-25), CborNumber(-1), CborNumber(1), CborNumber(-2),
    CborBytes(Copy(Point, 1, CurveNumberSize)), CborNumber(-3), CborBytes(Copy(Point, 1 + CurveNumberSize, CurveNumberSize))]);
end;

function CborToPoint(const Key: TBytes): TBytes;
begin
  Result := Concat(TBytes.Create(4), CborAsBytes(CborValue(Key, CborNumber(-2))), CborAsBytes(CborValue(Key, CborNumber(-3))));
end;

// HKDF with SHA-256, a salt of zeros and one block of output.
function Derive(const Secret: TBytes; const Purpose: string): TBytes;
begin
  Result := Hmac(Hmac(BytesOf(StringOfChar(#0, HashSize)), Secret), Concat(BytesOf(Purpose), TBytes.Create(1)));
end;

function Agree(Line: TFidoLine; Protocol: integer): TAgreed;
var
  PrivateKey, Secret: TBytes;
begin
  Result.Protocol := Protocol;
  NewCurveKeys(PrivateKey, Result.Point);
  Secret := CurveSecret(PrivateKey, CborToPoint(CborValue(Line.Ask(ClientPin, CborMap([CborNumber(1), CborNumber(Protocol), CborNumber(2), CborNumber(KeyAgreement)])),
    CborNumber(1))));
  if Protocol = 1 then
  begin
    Result.MarkKey := Sha256(Secret);
    Result.CipherKey := Result.MarkKey;
  end
  else
  begin
    Result.MarkKey := Derive(Secret, 'CTAP2 HMAC key');
    Result.CipherKey := Derive(Secret, 'CTAP2 AES key');
  end;
end;

// What the key gives for its PIN, and what a request is marked with from
// then on. Purpose is ForMaking or ForAsking.
function PinToken(Line: TFidoLine; const Info: TFidoKeyInfo; const Agreed: TAgreed; const Pin: string; Purpose: integer): TBytes;
var
  Request: TCborItems;
begin
  // the key knows its PIN by the first half of the hash
  Request := TCborItems.Create(CborNumber(1), CborNumber(Agreed.Protocol), CborNumber(2), CborNumber(Token), CborNumber(3), PointToCbor(Agreed.Point),
    CborNumber(6), CborBytes(Seal(Agreed, Copy(Sha256(BytesOf(Pin)), 0, BlockSize))));
  if Info.Permissions then
  begin
    Request[3] := CborNumber(TokenFor);
    Request := Concat(Request, TCborItems.Create(CborNumber(9), CborNumber(Purpose), CborNumber(10), CborText(RelyingParty)));
  end;
  Result := Open(Agreed, CborAsBytes(CborValue(Line.Ask(ClientPin, CborMap(Request)), CborNumber(2))));
end;

{ What Agneta asks of a key }

function ReadKeyInfo(Line: TFidoLine): TFidoKeyInfo;
var
  Info, Part, Item: TBytes;

  function Option(const Name: string): boolean;
  begin
    Item := nil;
    if Part <> nil then
      Item := CborValue(Part, CborText(Name));
    Result := (Item <> nil) and CborAsFlag(Item);
  end;

begin
  Result := Default(TFidoKeyInfo);
  Info := Line.Ask(GetInfo, nil);
  Part := CborValue(Info, CborNumber(2));
  if Part <> nil then
    for Item in CborAsList(Part) do
      Result.KeepsSecrets := Result.KeepsSecrets or (CborAsText(Item) = 'hmac-secret');
  Part := CborValue(Info, CborNumber(4));
  Result.HasPin := Option('clientPin');
  Result.Permissions := Option('pinUvAuthToken');
  // the key lists the protocols it knows, the one it likes best first
  Result.PinProtocol := 1;
  Part := CborValue(Info, CborNumber(6));
  if Part <> nil then
    for Item in CborAsList(Part) do
      if (CborAsNumber(Item) = 1) or (CborAsNumber(Item) = 2) then
      begin
        Result.PinProtocol := CborAsNumber(Item);
        Break;
      end;
end;

function PinTriesLeft(Line: TFidoLine): integer;
begin
  Result := CborAsNumber(CborValue(Line.Ask(ClientPin, CborMap([CborNumber(1), CborNumber(ReadKeyInfo(Line).PinProtocol), CborNumber(2), CborNumber(PinTries)])),
    CborNumber(3)));
end;

function NewVaultCredential(Line: TFidoLine; const Pin: string): TBytes;
var
  Info: TFidoKeyInfo;
  Agreed: TAgreed;
  Request: TCborItems;
  Hash, Data, Kept: TBytes;
  Size: integer;
begin
  Info := ReadKeyInfo(Line);
  if not Info.KeepsSecrets then
    raise EFidoKey.Create('This security key cannot make the secret for a vault.');
  // a web site has the key sign this; here nobody reads the signature
  Hash := RandomBytes(HashSize);
  // the key does not store the credential, so a key holds any number of them
  Request := TCborItems.Create(CborNumber(1), CborBytes(Hash), CborNumber(2), CborMap([CborText('id'), CborText(RelyingParty), CborText('name'), CborText('Agneta')]),
    CborNumber(3), CborMap([CborText('id'), CborBytes(RandomBytes(BlockSize)), CborText('name'), CborText('Agneta vault')]), CborNumber(4),
    CborList([CborMap([CborText('alg'), CborNumber(-7), CborText('type'), CborText('public-key')])]), CborNumber(6), CborMap([CborText('hmac-secret'), CborFlag(True)]));
  if Pin <> '' then
  begin
    Agreed := Agree(Line, Info.PinProtocol);
    Request := Concat(Request, TCborItems.Create(CborNumber(8), CborBytes(Mark(Agreed.Protocol, PinToken(Line, Info, Agreed, Pin, ForMaking), Hash)),
      CborNumber(9), CborNumber(Agreed.Protocol)));
  end;
  Data := CborAsBytes(CborValue(Line.Ask(MakeCredential, CborMap(Request)), CborNumber(2)));
  if (Length(Data) < CredentialAt) or (Data[FlagsAt] and HasCredential = 0) then
    raise EFidoKey.Create(Unexpected);
  Size := Data[CredentialAt - 2] shl 8 or Data[CredentialAt - 1];
  Result := Copy(Data, CredentialAt, Size);
  if (Size = 0) or (Length(Result) <> Size) then
    raise EFidoKey.Create(Unexpected);
  // behind the credential its public key, and then whether there is a secret
  Kept := nil;
  if Data[FlagsAt] and HasExtensions <> 0 then
    Kept := CborValue(CborFirst(Data, CredentialAt + Size + Length(CborFirst(Data, CredentialAt + Size))), CborText('hmac-secret'));
  if (Kept = nil) or not CborAsFlag(Kept) then
    raise EFidoKey.Create('The security key made no secret for the vault.');
end;

function VaultSecret(Line: TFidoLine; const Credential, Salt: TBytes; const Pin: string): TBytes;
var
  Info: TFidoKeyInfo;
  Agreed: TAgreed;
  Request, Ours: TCborItems;
  Hash, Sealed, Data: TBytes;
begin
  if Length(Salt) <> FidoSecretSize then
    raise EFidoKey.Create('The vault has no salt for security keys.');
  Info := ReadKeyInfo(Line);
  Agreed := Agree(Line, Info.PinProtocol);
  Hash := RandomBytes(HashSize);
  Sealed := Seal(Agreed, Salt);
  Ours := TCborItems.Create(CborNumber(1), PointToCbor(Agreed.Point), CborNumber(2), CborBytes(Sealed), CborNumber(3),
    CborBytes(Mark(Agreed.Protocol, Agreed.MarkKey, Sealed)));
  // a key from before the second protocol does not know this field
  if Agreed.Protocol <> 1 then
    Ours := Concat(Ours, TCborItems.Create(CborNumber(4), CborNumber(Agreed.Protocol)));
  Request := TCborItems.Create(CborNumber(1), CborText(RelyingParty), CborNumber(2), CborBytes(Hash), CborNumber(3),
    CborList([CborMap([CborText('id'), CborBytes(Credential), CborText('type'), CborText('public-key')])]), CborNumber(4), CborMap([CborText('hmac-secret'), CborMap(Ours)]));
  if Pin <> '' then
    Request := Concat(Request, TCborItems.Create(CborNumber(6), CborBytes(Mark(Agreed.Protocol, PinToken(Line, Info, Agreed, Pin, ForAsking), Hash)),
      CborNumber(7), CborNumber(Agreed.Protocol)));
  Data := CborAsBytes(CborValue(Line.Ask(GetAssertion, CborMap(Request)), CborNumber(2)));
  if (Length(Data) <= DataSize) or (Data[FlagsAt] and HasExtensions = 0) then
    raise EFidoKey.Create('The security key gave no secret for the vault.');
  Result := Open(Agreed, CborAsBytes(CborValue(CborFirst(Data, DataSize), CborText('hmac-secret'))));
  if Length(Result) <> FidoSecretSize then
    raise EFidoKey.Create(Unexpected);
end;


procedure ChangeKeyPin(Line: TFidoLine; const OldPin, NewPin: string);
var
  Info: TFidoKeyInfo;
  Agreed: TAgreed;
  Padded, NewSealed, OldSealed: TBytes;
  Request: TCborItems;
begin
  if (Length(NewPin) < 4) or (Length(NewPin) > 63) then
    raise EFidoKey.Create('A PIN has 4 to 63 characters.');
  Info := ReadKeyInfo(Line);
  Agreed := Agree(Line, Info.PinProtocol);
  // the new PIN goes in 64 bytes, filled up with zeros
  Padded := BytesOf(NewPin);
  SetLength(Padded, 64);
  NewSealed := Seal(Agreed, Padded);
  if OldPin = '' then
    Request := TCborItems.Create(CborNumber(1), CborNumber(Agreed.Protocol), CborNumber(2), CborNumber(SetPin), CborNumber(3),
      PointToCbor(Agreed.Point), CborNumber(4), CborBytes(Mark(Agreed.Protocol, Agreed.MarkKey, NewSealed)), CborNumber(5), CborBytes(NewSealed))
  else
  begin
    OldSealed := Seal(Agreed, Copy(Sha256(BytesOf(OldPin)), 0, BlockSize));
    Request := TCborItems.Create(CborNumber(1), CborNumber(Agreed.Protocol), CborNumber(2), CborNumber(ChangePin), CborNumber(3),
      PointToCbor(Agreed.Point), CborNumber(4), CborBytes(Mark(Agreed.Protocol, Agreed.MarkKey, Concat(NewSealed, OldSealed))),
      CborNumber(5), CborBytes(NewSealed), CborNumber(6), CborBytes(OldSealed));
  end;
  Line.Ask(ClientPin, CborMap(Request));
end;

end.
