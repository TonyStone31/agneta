unit PhoneLink;

{$mode ObjFPC}{$H+}

// The talk between Agneta and its app on the phone. The other half is
// android/app/src/main/java/us/tonystone/agneta/Protocol.kt.

// The stream below is not trusted at all: not to be secret, and not to lead to
// the right phone. A message is two bytes of length, a letter and its data.

// Pairing                        computer            phone
//   P 2 promise(32) name            ->
//   p point(65) nonce(16) ML-KEM key(1568) name        <-
//   R point(65) nonce(16)           ->
//   both show six digits made from all of this, and the person compares them
//   S ML-KEM(1568) sealed(ID(16) secret(32))  ->
//   k sealed("stored")                                 <-
// The promise is a hash of what R shows later. Neither side can pick its key
// after it saw the other's, so somebody in between has one try in a million.
// The keys come from P-256 and ML-KEM-1024 together, so a recording stays shut
// as long as one of the two holds. All later talks need a key from here.

// Unlocking
//   U 1 ID(16) point(65) nonce(16) HMAC(32)  ->
//   w  (the phone asks, with the same four digits)     <-
//   u point(65) sealed(secret(32)), or n for no        <-
// The points are P-256 and new each time. The key for the answer needs them
// and the channel key from the pairing, so only the paired phone can answer,
// and nothing recorded can be opened with the channel key later.

// The passwords on the phone. No finger is needed: the vault goes over the
// way it lies on the disk, and only the phone's secret opens it there.
//   V 2 ID(16) point(65) nonce(16) HMAC(32)  ->
//   v point(65) sealed(state(1) SHA-256 of the vault it has(32) version)   <-
//   D sealed(size(4) SHA-256(32)), then sealed pieces of the file  ->
//   k sealed("stored")                                 <-
// The state is 0 when the phone keeps no passwords, 1, or 2 when its file is
// another one than this computer last had: something was changed on the phone,
// or came from another computer. The version is that of the app, which names none before 0.5.
// After v the computer hangs up when there is nothing to send.
// It gets the changed file this way, and merges it before it sends its own in
// another call. The phone takes that only when its file is still the one of v.
//   G sealed("give")                         ->
//   D sealed(size(4) SHA-256(32)), then sealed pieces of the file  <-
// A new computer asks for it the same way. Once it has the same file as the
// phone, it says so, and the state is 1 from then on.
//   B sealed("have")                         ->
//   k sealed("stored")                                 <-

// A line that stays open while the vault is, to notice when the phone leaves.
// No finger is needed, and nothing of the vault goes over it.
//   H 1 ID(16) point(65) nonce(16) HMAC(32)  ->
//   h point(65) sealed("here")                         <-
//   n sealed("walking") or n sealed("changed"), each bound to its place  <-

// A newer version of the app. The phone takes it only when it is for the same
// app and from the same maker, and the person installs it there.
//   A 1 ID(16) point(65) nonce(16) HMAC(32)  ->
//   a point(65) sealed(version)                        <-
//   D sealed(size(4) SHA-256(32)), then sealed pieces of the file  ->
//   k sealed("stored"), or k sealed("refused")         <-

// The files of attachments, once both have the same vault. Each one is sealed
// with its own key from the vault already; this call only carries them.
//   F 1 ID(16) point(65) nonce(16) HMAC(32)  ->
//   f point(65) sealed(IDs(16 each) of the files it has)   <-
//   L sealed(how many come(4), how many are wanted(4), the wanted IDs,
//            then the IDs of all files the vault names)  ->
//   for each that comes: D sealed(size(4) SHA-256(32) ID(16)), then sealed pieces  ->
//   for each wanted:     D sealed(size(4) SHA-256(32) ID(16)), then sealed pieces  <-
//                        (size 0 when the phone no longer has it)
//   k sealed("stored")                                 <-
// Each D and piece is bound to the number of its file and its place. The
// phone keeps a file the vault no longer names until no backup can.

interface

uses
  Classes, SysUtils;

type
  EPhone = class(Exception);

  // What this computer keeps about the phone, in a file beside the vault. It
  // opens nothing by itself; with it one can ask the phone, and no more.
  TPhone = record
    ID: TBytes;
    ChannelKey: TBytes;
    Name: string;
    Address: string;
  end;
  TPhones = array of TPhone;

  { TPairing }

  TPairing = class
  private
    FStream: TStream;
    FChannelKey, FCurveSecret, FPhoneKey, FTranscript: TBytes;
    FNumber, FPhoneName: string;
  public
    // Talks until both sides can show the number.
    constructor Create(AStream: TStream; const ComputerName: string);
    // Once the person said the numbers are the same. Returns when the phone
    // has stored the secret. ChannelKey is there after that.
    procedure SendSecret(const ID, Secret: TBytes);
    property Number: string read FNumber;
    property PhoneName: string read FPhoneName;
    property ChannelKey: TBytes read FChannelKey;
  end;

  { TPhoneRequest }

  TPhoneRequest = class
  private
    FPhone: TPhone;
    FMessage, FPrivate: TBytes;
    FNumber: string;
  public
    constructor Create(const APhone: TPhone);
    // Waits for the finger. Raises EPhone when the phone says no.
    function Ask(Stream: TStream): TBytes;
    property Number: string read FNumber;
  end;

  TDelivery = (deSent, deSame, deNotWanted, deChanges, deUnread);

// Gives the phone the vault file, unless it has the same one already. When the
// phone has changes of its own, Theirs is its file and nothing was sent.
// Merged is the SHA-256 of such a file whose changes are in Vault by now.
// AppVersion is 0 for an app that does not tell. Without a Vault, as on a new
// computer, the one from the phone comes in Theirs. AsksApp: the person asked
// on the phone for a newer version of the app.
// While the phone has the file with the SHA-256 Unread, nothing goes either way (deUnread).
function SendVault(Stream: TStream; const Phone: TPhone; const Vault, Merged: TBytes; out Theirs: TBytes; out AppVersion: string;
  out AsksApp: boolean; const Unread: TBytes = nil): TDelivery;

type
  // From 0 to 100, from the thread that sends.
  TSendProgress = procedure(Percent: integer) of object;

// Gives the phone a newer version of its app. False when the one it has is
// as new as Version.
function SendApp(Stream: TStream; const Phone: TPhone; const App: TBytes; const Version: string; Progress: TSendProgress; out AppVersion: string): boolean;

type
  TAttachmentFile = record
    ID: string;      // 32 hex digits, as in the vault
    Key, Sha256: TBytes;
  end;
  TAttachmentFiles = array of TAttachmentFile;

  // From the thread that moves them: Done of Count files, those to the phone
  // when Sending, else those from it; Moved of ToMove bytes, ToMove 0 when not
  // known.
  TFilesProgress = procedure(Sending: boolean; Done, Count: integer; Moved, ToMove: int64) of object;

// Gives the phone the files of attachments it lacks, and takes those this
// computer lacks into Dir. Files are the ones the vault names. Raises EPhone
// for an app from before 0.7.26, which hangs up.
procedure SyncFiles(Stream: TStream; const Phone: TPhone; const Files: TAttachmentFiles; const Dir: string; out Sent, Got: integer; Progress: TFilesProgress = nil);

type

  { TPhoneLine }

  TPhoneLine = class
  private
    FLink: TObject;
    FCount: longword;
  public
    constructor Create(Stream: TStream; const Phone: TPhone);
    destructor Destroy; override;
    // Waits for it: 'walking' or 'changed'.
    function News: string;
  end;

function LoadPhone(const FileName: string; out Phone: TPhone): boolean;
procedure SavePhone(const FileName: string; const Phone: TPhone);
// A name somebody else chose, for the screen.
function CleanName(const Name: string): string;
function Sha256(const Data: TBytes): TBytes;

implementation

uses
  Math, fpjson, jsonparser, ApkVersion, DiagLog, VaultCrypt, QuantumKeys, CurveKeys, ClpDigestUtilities, ClpPack, ClpMacUtilities, ClpKeyParameter,
  ClpIKeyParameter;

const
  PointSize = CurvePointSize;
  NonceSize = 16;
  HashSize = 32;
  SecretSize = 32;
  IDSize = 16;
  PhonePartSize = PointSize + NonceSize + KemPublicSize;
  PairingText = 'Agneta pair 2';
  UnlockingText = 'Agneta unlock 1';
  VaultText = 'Agneta vault 1';
  AppText = 'Agneta app 1';
  HoldText = 'Agneta hold 1';
  FilesText = 'Agneta files 1';
  Changed = 'The phone''s answer was changed on the way.';
  PieceSize = 16384;
  // the first version of the app that reads the vaults of now
  FirstApp = '0.7.9';
  // most often one of the two is older than the other
  UpdateBoth = ' Update Agneta on the phone and on this computer, then try again.';
  Unexpected = 'The phone sent something unexpected.' + UpdateBoth;
  MostBytes = 64 * 1024 * 1024;
  // the largest attachment, sealed
  MostFileBytes = 101 * 1024 * 1024;

function Sha256(const Data: TBytes): TBytes;
begin
  Result := TDigestUtilities.CalculateDigest('SHA-256', Data);
end;

function Hmac(const Key, Data: TBytes): TBytes;
begin
  Result := TMacUtilities.CalculateMac('HMAC-SHA256', TKeyParameter.Create(Key) as IKeyParameter, Data);
end;

// HKDF with one block of output.
function Derive(const Salt, Secret, Info: TBytes): TBytes;
begin
  Result := Hmac(Hmac(Salt, Secret), Concat(Info, TBytes.Create(1)));
end;

function NumberOf(const Data: TBytes; Digits: integer): string;
var
  N: longword;
begin
  N := TPack.BE_To_UInt32(Sha256(Concat(BytesOf('number'), Data)));
  Result := Format('%.*d', [Digits, int64(N) mod Round(IntPower(10, Digits))]);
end;

// The secret from our private key and the phone's point.
function Agree(const PrivateKey, Point: TBytes): TBytes;
begin
  try
    Result := CurveSecret(PrivateKey, Point);
  except
    on E: ECurveKey do
      raise EPhone.Create('The phone sent a bad key.' + UpdateBoth);
  end;
end;

{ Messages }

procedure Send(Stream: TStream; const Message: TBytes);
var
  Packet: TBytes;
begin
  // two bytes say how long it is
  if Length(Message) > High(word) then
    raise EPhone.Create('There is too much to send to the phone at once.');
  Packet := Concat(TBytes.Create(Length(Message) shr 8, Length(Message) and 255), Message);
  Stream.WriteBuffer(Packet[0], Length(Packet));
end;

function Receive(Stream: TStream; Limit: integer = 1024): TBytes;
var
  Size: array[0..1] of byte;
begin
  Stream.ReadBuffer(Size{%H-}, 2);
  Result := nil;
  SetLength(Result, Size[0] shl 8 + Size[1]);
  if (Length(Result) = 0) or (Length(Result) > Limit) then
    raise EPhone.Create(Unexpected);
  Stream.ReadBuffer(Result[0], Length(Result));
end;

function ReceiveLetter(Stream: TStream; C: char; Limit: integer = 1024): TBytes;
begin
  Result := Receive(Stream, Limit);
  if Result[0] <> Ord(C) then
    raise EPhone.Create(Unexpected);
  Delete(Result, 0, 1);
end;

// A name somebody else chose, for the screen.
function CleanName(const Name: string): string;
var
  C: char;
begin
  Result := '';
  for C in Name do
    if (C >= ' ') and not (C in ['<', '>', '&', #127]) then
      Result := Result + C;
  Result := Trim(Copy(Result, 1, 60));
  if Result = '' then
    Result := 'phone';
end;

{ TPairing }

constructor TPairing.Create(AStream: TStream; const ComputerName: string);
var
  PrivateKey, Point, Own, Name, Answer, Theirs, TheirName: TBytes;
begin
  inherited Create;
  FStream := AStream;
  Name := BytesOf(Copy(ComputerName, 1, 60));
  NewCurveKeys(PrivateKey, Point);
  Own := Concat(Point, RandomBytes(NonceSize));
  Send(AStream, Concat(BytesOf('P'), TBytes.Create(2), Sha256(Concat(BytesOf(PairingText), Own, Name)), Name));
  Answer := ReceiveLetter(AStream, 'p', 2048);
  if Length(Answer) < PhonePartSize then
    raise EPhone.Create(Unexpected);
  Theirs := Copy(Answer, 0, PhonePartSize);
  TheirName := Copy(Answer, PhonePartSize, MaxInt);
  FPhoneKey := Copy(Theirs, PointSize + NonceSize, KemPublicSize);
  FCurveSecret := Agree(PrivateKey, Copy(Theirs, 0, PointSize));
  Send(AStream, Concat(BytesOf('R'), Own));
  FTranscript := Sha256(Concat(BytesOf(PairingText), Own, Theirs, TBytes.Create(Length(Name)), Name, TheirName));
  FNumber := NumberOf(FTranscript, 6);
  FPhoneName := CleanName(BytesToText(TheirName));
end;

procedure TPairing.SendSecret(const ID, Secret: TBytes);
var
  Both, Shared, Sealed, Bound, Stored: TBytes;
begin
  try
    KemSend(FPhoneKey, Shared, Sealed);
  except
    on E: Exception do
      raise EPhone.Create('The phone sent a bad key.' + UpdateBoth);
  end;
  Both := Concat(FCurveSecret, Shared);
  Bound := Sha256(Concat(FTranscript, Sealed));
  FChannelKey := Derive(Bound, Both, BytesOf('channel'));
  Send(FStream, Concat(BytesOf('S'), Sealed, SealWith(Derive(Bound, Both, BytesOf('from computer')), Concat(ID, Secret), Bound)));
  Stored := OpenWith(Derive(Bound, Both, BytesOf('from phone')), ReceiveLetter(FStream, 'k'), Bound, Changed);
  if BytesToText(Stored) <> 'stored' then
    raise EPhone.Create('The phone did not store the key.');
end;

{ TPhoneRequest }

constructor TPhoneRequest.Create(const APhone: TPhone);
var
  Point, Signed: TBytes;
begin
  inherited Create;
  FPhone := APhone;
  NewCurveKeys(FPrivate, Point);
  Signed := Concat(BytesOf('U'), TBytes.Create(1), APhone.ID, Point, RandomBytes(NonceSize));
  FMessage := Concat(Signed, Hmac(APhone.ChannelKey, Concat(BytesOf('ask'), Signed)));
  FNumber := NumberOf(FMessage, 4);
end;

function TPhoneRequest.Ask(Stream: TStream): TBytes;
var
  Answer, Point, Transcript: TBytes;
begin
  Send(Stream, FMessage);
  repeat
    Answer := Receive(Stream);
    case chr(Answer[0]) of
      'w': ;
      'n': raise EPhone.Create('The request was turned down on the phone.');
      'x': raise EPhone.Create('The phone no longer knows this computer. Connect it again with Phone in the menu.');
      'u': Break;
      else
        raise EPhone.Create(Unexpected);
    end;
  until False;
  Point := Copy(Answer, 1, PointSize);
  Transcript := Sha256(Concat(BytesOf(UnlockingText), FMessage, Point));
  Result := OpenWith(Derive(FPhone.ChannelKey, Agree(FPrivate, Point), Transcript), Copy(Answer, 1 + PointSize, MaxInt), Transcript,
    'The answer did not come from your phone.');
  if Length(Result) <> SecretSize then
    raise EPhone.Create(Unexpected);
end;

{ Files for the phone }

type

  TFilesTally = class;

  { TDeliveryLink }

  // A call in which a file goes over. Answer is what the phone says first.
  TDeliveryLink = class
  private
    FStream: TStream;
    FTranscript, FFromPhone, FFromComputer, FAnswer: TBytes;
    FTally: TFilesTally;
  public
    constructor Create(AStream: TStream; const Phone: TPhone; Kind: char; Version: byte; const Text: string);
    procedure SendFile(const Data: TBytes; Progress: TSendProgress = nil);
    function ReceiveFile: TBytes;
    function Confirmed: boolean;
    procedure SendPart(Number: longword; const ID, Data: TBytes);
    function ReceivePart(Number: longword; const ID: TBytes): TBytes;
  end;

  { TFilesTally }

  // Counts what SyncFiles moved, for its Progress.
  TFilesTally = class
  public
    Progress: TFilesProgress;
    Sending: boolean;
    Done, Count: integer;
    Moved, ToMove: int64;
    procedure Tell;
    procedure Piece(Bytes: integer);
  end;

constructor TDeliveryLink.Create(AStream: TStream; const Phone: TPhone; Kind: char; Version: byte; const Text: string);
var
  PrivateKey, Point, Request, Reply, TheirPoint, Shared: TBytes;
begin
  inherited Create;
  FStream := AStream;
  NewCurveKeys(PrivateKey, Point);
  Request := Concat(BytesOf(Kind), TBytes.Create(Version), Phone.ID, Point, RandomBytes(NonceSize));
  Request := Concat(Request, Hmac(Phone.ChannelKey, Concat(BytesOf('ask'), Request)));
  Send(AStream, Request);
  try
    // the answer to F names every file the phone has, 16 bytes each
    Reply := Receive(AStream, High(word));
  except
    on EStreamError do
      raise EPhone.Create('The phone ended the connection. If it does that each time, update its app under Phone in the menu.');
  end;
  if Reply[0] = Ord('x') then
    raise EPhone.Create('The phone no longer knows this computer. Connect it again with Phone in the menu.');
  if chr(Reply[0]) <> LowerCase(Kind) then
    raise EPhone.Create(Unexpected);
  TheirPoint := Copy(Reply, 1, PointSize);
  FTranscript := Sha256(Concat(BytesOf(Text), Request, TheirPoint));
  Shared := Derive(Phone.ChannelKey, Agree(PrivateKey, TheirPoint), FTranscript);
  FFromPhone := Derive(FTranscript, Shared, BytesOf('from phone'));
  FFromComputer := Derive(FTranscript, Shared, BytesOf('from computer'));
  FAnswer := OpenWith(FFromPhone, Copy(Reply, 1 + PointSize, MaxInt), FTranscript, Changed);
end;

procedure TDeliveryLink.SendFile(const Data: TBytes; Progress: TSendProgress);
var
  Offset: integer;
begin
  Send(FStream, Concat(BytesOf('D'), SealWith(FFromComputer, Concat(TPack.UInt32_To_BE(Length(Data)), Sha256(Data)), FTranscript)));
  Offset := 0;
  while Offset < Length(Data) do
  begin
    // each is bound to its place
    Send(FStream, SealWith(FFromComputer, Copy(Data, Offset, PieceSize), Concat(FTranscript, TPack.UInt32_To_BE(Offset))));
    Inc(Offset, PieceSize);
    if Progress <> nil then
      Progress(Min(100, int64(Offset) * 100 div Length(Data)));
  end;
end;

function TDeliveryLink.ReceiveFile: TBytes;
var
  Head, Piece: TBytes;
  Size: int64;
  Offset: integer;
begin
  Head := OpenWith(FFromPhone, ReceiveLetter(FStream, 'D'), FTranscript, Changed);
  if Length(Head) <> 4 + HashSize then
    raise EPhone.Create(Unexpected);
  Size := TPack.BE_To_UInt32(Head);
  if Size > MostBytes then
    raise EPhone.Create('The vault on the phone is too big.');
  Result := nil;
  SetLength(Result, Size);
  Offset := 0;
  DiagFmt('Phone: the vault comes, %d bytes.', [Size]);
  try
    while Offset < Size do
    begin
      Piece := OpenWith(FFromPhone, Receive(FStream, High(word)), Concat(FTranscript, TPack.UInt32_To_BE(Offset)), Changed);
      if (Length(Piece) = 0) or (Length(Piece) > Size - Offset) then
        raise EPhone.Create(Unexpected);
      Move(Piece[0], Result[Offset], Length(Piece));
      Inc(Offset, Length(Piece));
    end;
  except
    on EStreamError do
    begin
      DiagFmt('Phone: the line ended after %d of %d bytes of the vault.', [Offset, Size]);
      raise;
    end;
  end;
  if not SameBytes(Sha256(Result), Copy(Head, 4, HashSize)) then
    raise EPhone.Create(Changed);
end;

function TDeliveryLink.Confirmed: boolean;
begin
  Result := BytesToText(OpenWith(FFromPhone, ReceiveLetter(FStream, 'k'), FTranscript, Changed)) = 'stored';
end;

function PartText(const Transcript: TBytes; const What: string; Number: longword): TBytes;
begin
  Result := Concat(Transcript, BytesOf(What), TPack.UInt32_To_BE(Number));
end;

procedure TDeliveryLink.SendPart(Number: longword; const ID, Data: TBytes);
var
  Offset: integer;
  Text: TBytes;
begin
  Send(FStream, Concat(BytesOf('D'), SealWith(FFromComputer, Concat(TPack.UInt32_To_BE(Length(Data)), Sha256(Data), ID), PartText(FTranscript, 'file', Number))));
  Text := PartText(FTranscript, 'part', Number);
  Offset := 0;
  while Offset < Length(Data) do
  begin
    Send(FStream, SealWith(FFromComputer, Copy(Data, Offset, PieceSize), Concat(Text, TPack.UInt32_To_BE(Offset))));
    if FTally <> nil then
      FTally.Piece(Min(PieceSize, Length(Data) - Offset));
    Inc(Offset, PieceSize);
  end;
end;

{ TFilesTally }

procedure TFilesTally.Tell;
begin
  if Progress <> nil then
    Progress(Sending, Done, Count, Moved, ToMove);
end;

procedure TFilesTally.Piece(Bytes: integer);
begin
  Inc(Moved, Bytes);
  Tell;
end;

// Empty when the phone no longer has it.
function TDeliveryLink.ReceivePart(Number: longword; const ID: TBytes): TBytes;
var
  Head, Piece, Text: TBytes;
  Size: int64;
  Offset: integer;
begin
  Head := OpenWith(FFromPhone, ReceiveLetter(FStream, 'D'), PartText(FTranscript, 'file', Number), Changed);
  if (Length(Head) <> 4 + HashSize + IDSize) or not SameBytes(Copy(Head, 4 + HashSize, IDSize), ID) then
    raise EPhone.Create(Unexpected);
  Size := TPack.BE_To_UInt32(Head);
  if Size > MostFileBytes then
    raise EPhone.Create('A file on the phone is too big.');
  Result := nil;
  SetLength(Result, Size);
  Text := PartText(FTranscript, 'part', Number);
  Offset := 0;
  while Offset < Size do
  begin
    Piece := OpenWith(FFromPhone, Receive(FStream, High(word)), Concat(Text, TPack.UInt32_To_BE(Offset)), Changed);
    if (Length(Piece) = 0) or (Length(Piece) > Size - Offset) then
      raise EPhone.Create(Unexpected);
    Move(Piece[0], Result[Offset], Length(Piece));
    Inc(Offset, Length(Piece));
    if FTally <> nil then
      FTally.Piece(Length(Piece));
  end;
  if (Size > 0) and not SameBytes(Sha256(Result), Copy(Head, 4, HashSize)) then
    raise EPhone.Create(Changed);
end;

procedure SyncFiles(Stream: TStream; const Phone: TPhone; const Files: TAttachmentFiles; const Dir: string; out Sent, Got: integer; Progress: TFilesProgress);
var
  Link: TDeliveryLink;
  Tally: TFilesTally;
  Found: TSearchRec;
  Theirs: TStringList;
  ToSend, Wanted: TAttachmentFiles;
  F: TAttachmentFile;
  List, Data, Plain: TBytes;
  I: integer;
  Number: longword;

  function FileOf(const ID: string): string;
  begin
    Result := Dir + ID + '.attachment';
  end;

begin
  Sent := 0;
  Got := 0;
  ToSend := nil;
  Wanted := nil;
  Plain := nil;
  Theirs := TStringList.Create;
  Theirs.Sorted := True;
  Tally := TFilesTally.Create;
  Tally.Progress := Progress;
  Link := TDeliveryLink.Create(Stream, Phone, 'F', 1, FilesText);
  try
    Link.FTally := Tally;
    if Length(Link.FAnswer) mod IDSize <> 0 then
      raise EPhone.Create(Unexpected);
    for I := 0 to Length(Link.FAnswer) div IDSize - 1 do
      Theirs.Add(BytesToHex(Copy(Link.FAnswer, I * IDSize, IDSize)));
    for F in Files do
      if FileExists(FileOf(F.ID)) then
      begin
        if Theirs.IndexOf(F.ID) < 0 then
          Insert(F, ToSend, Length(ToSend));
      end
      else if Theirs.IndexOf(F.ID) >= 0 then
        Insert(F, Wanted, Length(Wanted));
    List := Concat(TPack.UInt32_To_BE(Length(ToSend)), TPack.UInt32_To_BE(Length(Wanted)));
    for F in Wanted do
      List := Concat(List, HexToBytes(F.ID));
    for F in Files do
      List := Concat(List, HexToBytes(F.ID));
    Send(Stream, Concat(BytesOf('L'), SealWith(Link.FFromComputer, List, Concat(Link.FTranscript, BytesOf('list')))));
    Tally.Sending := True;
    Tally.Count := Length(ToSend);
    for F in ToSend do
      if FindFirst(FileOf(F.ID), faAnyFile, Found) = 0 then
      begin
        Inc(Tally.ToMove, Found.Size);
        FindClose(Found);
      end;
    Number := 0;
    for F in ToSend do
    begin
      Tally.Done := Number;
      Tally.Tell;
      Link.SendPart(Number, HexToBytes(F.ID), ReadFileBytes(FileOf(F.ID), MostFileBytes));
      Inc(Number);
      Inc(Sent);
    end;
    Tally.Sending := False;
    Tally.Count := Length(Wanted);
    Tally.Moved := 0;
    Tally.ToMove := 0;
    Number := 0;
    for F in Wanted do
    begin
      Tally.Done := Number;
      Tally.Tell;
      Data := Link.ReceivePart(Number, HexToBytes(F.ID));
      Inc(Number);
      if Data = nil then
        Continue;
      // only a file that opens with its key from the vault is kept
      try
        Plain := OpenBlob(Data, F.Key, F.ID);
        if SameBytes(Sha256(Plain), F.Sha256) then
        begin
          ForceDirectories(Dir);
          WriteFileSafely(FileOf(F.ID), Data);
          Inc(Got);
        end
        else
          Diag('Phone: a file from the phone did not match the vault.');
      except
        on EVaultError do
          Diag('Phone: a file from the phone did not open.');
      end;
      if Plain <> nil then
        FillChar(Plain[0], Length(Plain), 0);
      Plain := nil;
    end;
    if not Link.Confirmed then
      raise EPhone.Create('The phone did not store the files.');
  finally
    Link.Free;
    Tally.Free;
    Theirs.Free;
  end;
end;

function SendVault(Stream: TStream; const Phone: TPhone; const Vault, Merged: TBytes; out Theirs: TBytes; out AppVersion: string;
  out AsksApp: boolean; const Unread: TBytes = nil): TDelivery;
var
  Link: TDeliveryLink;
  TheirHash: TBytes;
  State: byte;
begin
  Theirs := nil;
  AppVersion := '';
  AsksApp := False;
  Link := TDeliveryLink.Create(Stream, Phone, 'V', 2, VaultText);
  try
    if Length(Link.FAnswer) < 1 + HashSize then
      raise EPhone.Create(Unexpected);
    AppVersion := CleanVersion(BytesToText(Copy(Link.FAnswer, 1 + HashSize, MaxInt)));
    if AppVersion = '' then
      AppVersion := '0';
    TheirHash := Copy(Link.FAnswer, 1, HashSize);
    // 0 not wanted, 1 wanted, 2 wanted and changed there; 4 on top asks for the app
    State := Link.FAnswer[0] and 3;
    AsksApp := Link.FAnswer[0] and 4 <> 0;
    if (Vault = nil) and ((State = 0) or SameBytes(TheirHash, BytesOf(StringOfChar(#0, HashSize)))) then
      raise EPhone.Create('There are no passwords on the phone yet.');
    if State = 0 then
      Exit(deNotWanted);
    if Length(Vault) > MostBytes then
      raise EPhone.Create('The vault is too big for the phone.');
    if SameBytes(Sha256(Vault), TheirHash) then
    begin
      if State = 2 then
      try
        Send(Stream, Concat(BytesOf('B'), SealWith(Link.FFromComputer, BytesOf('have'), Link.FTranscript)));
        Link.Confirmed;
      except
        on EStreamError do ;   // an app from before 0.7.10
      end;
      Exit(deSame);
    end;
    if (Unread <> nil) and SameBytes(TheirHash, Unread) then
      Exit(deUnread);
    // Changes of its own, or a copy this one does not follow: this file may
    // be an older one put back, so the two are merged before anything is sent.
    if (Vault = nil) or not (SameBytes(TheirHash, Merged) or SameBytes(TheirHash, BytesOf(StringOfChar(#0, HashSize)))) then
    begin
      Send(Stream, Concat(BytesOf('G'), SealWith(Link.FFromComputer, BytesOf('give'), Link.FTranscript)));
      Theirs := Link.ReceiveFile;
      Exit(deChanges);
    end;
    if IsNewer(FirstApp, AppVersion) then
      raise EPhone.Create('The app on the phone cannot open this vault yet. Update it under Phone in the menu, and the vault follows.');
    Link.SendFile(Vault);
    if not Link.Confirmed then
      raise EPhone.Create('The phone did not store the vault.');
    Result := deSent;
  finally
    Link.Free;
  end;
end;

function SendApp(Stream: TStream; const Phone: TPhone; const App: TBytes; const Version: string; Progress: TSendProgress; out AppVersion: string): boolean;
var
  Link: TDeliveryLink;
begin
  AppVersion := '';
  Link := TDeliveryLink.Create(Stream, Phone, 'A', 1, AppText);
  try
    AppVersion := CleanVersion(BytesToText(Link.FAnswer));
    if not IsNewer(Version, AppVersion) then
      Exit(False);
    Link.SendFile(App, Progress);
    if not Link.Confirmed then
      raise EPhone.Create('The phone did not install it. It already has this version or a newer one, or its app was installed from another source.');
    Result := True;
  finally
    Link.Free;
  end;
end;

{ The file }

{ TPhoneLine }

constructor TPhoneLine.Create(Stream: TStream; const Phone: TPhone);
begin
  inherited Create;
  FLink := TDeliveryLink.Create(Stream, Phone, 'H', 1, HoldText);
  if BytesToText(TDeliveryLink(FLink).FAnswer) <> 'here' then
    raise EPhone.Create(Unexpected);
end;

destructor TPhoneLine.Destroy;
begin
  FLink.Free;
  inherited Destroy;
end;

function TPhoneLine.News: string;
var
  Link: TDeliveryLink;
begin
  Link := TDeliveryLink(FLink);
  Result := BytesToText(OpenWith(Link.FFromPhone, ReceiveLetter(Link.FStream, 'n'), Concat(Link.FTranscript, TPack.UInt32_To_BE(FCount)), Changed));
  Inc(FCount);
end;

function LoadPhone(const FileName: string; out Phone: TPhone): boolean;
var
  Data: TJSONData;
begin
  Phone := Default(TPhone);
  Data := nil;
  try
    if FileExists(FileName) then
    try
      Data := GetJSON(BytesToText(ReadFileBytes(FileName)));
      Phone.ID := HexToBytes(TJSONObject(Data).Get('id', ''));
      Phone.ChannelKey := HexToBytes(TJSONObject(Data).Get('channel', ''));
      Phone.Name := CleanName(TJSONObject(Data).Get('name', ''));
      Phone.Address := TJSONObject(Data).Get('address', '');
    except
      // a damaged file is as good as none; the phone is set up again
      on Exception do Phone := Default(TPhone);
    end;
  finally
    Data.Free;
  end;
  Result := (Length(Phone.ID) = IDSize) and (Length(Phone.ChannelKey) = HashSize);
end;

procedure SavePhone(const FileName: string; const Phone: TPhone);
var
  Data: TJSONObject;
begin
  Data := TJSONObject.Create(['id', BytesToHex(Phone.ID), 'channel', BytesToHex(Phone.ChannelKey), 'name', Phone.Name, 'address', Phone.Address]);
  try
    WriteFileSafely(FileName, BytesOf(Data.AsJSON));
  finally
    Data.Free;
  end;
end;

end.
