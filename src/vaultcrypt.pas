unit VaultCrypt;

{$mode ObjFPC}{$H+}

// The encrypted containers Agneta writes, and replacing a file safely.

// Vault file:      'AGNETA' 4 | password part | salt for security keys(32) |
//                  number of security keys(1) | their parts | sealed entries
// Password part:   passes(4) memory KB(4) lanes(1) | salt(16) | length(1) and
//                  sealed data key
// Security key:    kind(1) | length(2) and credential | length(1) and sealed
//                  data key
// Sealed:          nonce(12) | ChaCha20-Poly1305 around a nonce(12) |
//                  AES-256-GCM. Each has its own key and a 16-byte tag.
// Before that:     'AGNETA' 3 is the same without the lengths and with AES
//                  alone. A data key that was sealed then, with a secret that
//                  was not there since, stays like that, 60 bytes and not 88.
// And before:      'AGNETA' 2 | passes memory lanes salt | nonce | ciphertext,
//                  encrypted with the password's key itself
// Attachment file: 'AGNATT' 2 | sealed. With 1 it is AES alone.

// Everything in front of the ciphertext is authenticated with it, so a wrong
// password or a changed byte anywhere is refused.

// The entries are encrypted with a random data key. The master password and
// every security key open a sealed copy of it, so each is a way in by itself.
// A new master password means a new data key and no security keys: otherwise
// an old backup and the old password would still open the new vault.

interface

uses
  Classes, SysUtils, ClpISecureRandom;

type
  EVaultError = class(Exception);
  // The password does not open the file, or the file is damaged.
  EVaultLocked = class(EVaultError);

const
  // what one guess at the master password costs
  KdfPasses = 6;
  KdfMemoryKB = 262144;
  KdfLanes = 4;

// How long this computer takes to turn a password into the key.
function KeyMilliseconds: integer;

type
  // A security key that wants a touch, one that wants its PIN too, a phone,
  // or recovery words written on paper.
  TKeyKind = (kkTouch, kkPin, kkPhone, kkWords);

  TSecurityKey = record
    Credential: TBytes;   // what the key needs to find its secret again
    Kind: TKeyKind;
    Sealed: TBytes;       // nonce and data key
  end;

  // All ways into one vault.
  TVaultLock = record
    DataKey: TBytes;      // empty while the vault is locked
    Password: TBytes;     // the password part as it is in the file
    KeySalt: TBytes;      // the security keys make their secrets from this
    Keys: array of TSecurityKey;
  end;

function IsSealedVault(const Data: TBytes): boolean;
// Made by a later version of this program, in a format it does not know.
function IsNewerVault(const Data: TBytes): boolean;
// The format before security keys, which only a password opens.
function IsPasswordVault(const Data: TBytes): boolean;
function OpenPasswordVault(const Data: TBytes; const Password: string): TBytes;
// The very first one: salt(16) IV(16) and AES-256-CBC ciphertext, without a
// check on damage.
function OpenFirstVault(const Data: TBytes; const Password: string): TBytes;

function NewLock(const Password: string): TVaultLock;
// The ways into a file, still locked.
function ReadLock(const Data: TBytes): TVaultLock;
// These fill in DataKey, or raise EVaultLocked.
procedure UnlockWithPassword(var Lock: TVaultLock; const Password: string);
// For an open lock from when a guess cost less than now, or with AES alone.
// False when it is up to date. The key to the entries stays, and so do the
// other ways in.
function Strengthen(var Lock: TVaultLock; const Password: string): boolean;
// True when the lock was one with AES alone, and is stronger now.
function UnlockWithKey(var Lock: TVaultLock; Index: integer; const Secret: TBytes): boolean;
// The entries are sealed with AES alone.
function IsSingleVault(const Data: TBytes): boolean;
// Lock has to be open. One with the same credential is replaced.
procedure AddSecurityKey(var Lock: TVaultLock; const Credential, Secret: TBytes; Kind: TKeyKind);
// Only this file is without it then: whoever knows the data key still does,
// and a copy from before brings it back when it is merged.
procedure RemoveSecurityKey(var Lock: TVaultLock; const Credential: TBytes);
function SealVault(const Plain: TBytes; const Lock: TVaultLock): TBytes;
function OpenVault(const Data: TBytes; const Lock: TVaultLock): TBytes;

// Attachments have a random 32-byte key each, kept in the vault. Name is
// authenticated too, so one attachment file cannot pass for another.
function SealBlob(const Plain, Key: TBytes; const Name: string): TBytes;
function OpenBlob(const Data, Key: TBytes; const Name: string): TBytes;
function IsSingleBlob(const Data: TBytes): boolean;

// Nonce and AES-256-GCM ciphertext; Bound is authenticated with them. OpenWith
// raises EVaultLocked with the text of Problem.
function SealWith(const Key, Plain, Bound: TBytes): TBytes;
function OpenWith(const Key, Sealed, Bound: TBytes; const Problem: string): TBytes;
// With ChaCha20-Poly1305 around it. Should one of the two ever be broken, the
// other still holds: neither key says anything about the other.
function SealTwice(const Key, Plain, Bound: TBytes): TBytes;
function OpenTwice(const Key, Sealed, Bound: TBytes; const Problem: string): TBytes;

// The random source of the operating system.
function SecureRng: ISecureRandom;
function RandomBytes(Count: integer): TBytes;
// Argon2id.
function DeriveKey(const Password: string; const Salt: TBytes; Passes, MemoryKB, Lanes: integer): TBytes;
function RandomID: string;
function BytesToHex(const B: TBytes): string;
function HexToBytes(const S: string): TBytes;
function Sha256Hex(const B: TBytes): string;
function SameBytes(const A, B: TBytes): boolean;
function BytesToText(const B: TBytes): string;

// Raises when the file is larger than Limit, if there is one.
function ReadFileBytes(const FileName: string; Limit: int64 = 0): TBytes;
// Writes a temporary file beside FileName, forces it to disk, reads it back,
// and only then puts it in the place of FileName. Raises on any failure, and
// FileName then still has its old contents.
procedure WriteFileSafely(const FileName: string; const Data: TBytes);

const
  // ways in besides the master password, the most a vault file holds
  MaxKeys = 32;

implementation

uses
  {$IFDEF UNIX} BaseUnix, {$ENDIF}
  {$IFDEF WINDOWS} Windows, {$ENDIF}
  Math, ClpSecureRandom, ClpIBufferedCipher, ClpCipherUtilities,
  ClpIKeyParameter, ClpKeyParameter, ClpAeadParameters, ClpParametersWithIV, ClpCryptoLibTypes, ClpEncoders, ClpPack,
  ClpDigestUtilities, ClpMacUtilities, ClpArgon2ParametersGenerator,
  ClpIArgon2ParametersGenerator;

const
  // the number at the end is the version
  Magic = 'AGNETA';
  VaultMagic = Magic + #4;
  SingleVaultMagic = Magic + #3;
  PasswordVaultMagic = Magic + #2;
  BlobMagic = 'AGNATT'#2;
  SingleBlobMagic = 'AGNATT'#1;
  SaltSize = 16;
  NonceSize = 12;
  TagSize = 16;
  DataKeySize = 32;
  SealedKeySize = NonceSize + DataKeySize + TagSize;
  TwiceKeySize = SealedKeySize + NonceSize + TagSize;
  KdfSize = 9 + SaltSize;
  MaxCredential = 1024;
  PasswordVaultHeaderSize = 7 + KdfSize + NonceSize;
  BlobHeaderSize = 7 + NonceSize;
  // More than this in a file is damage or an attempt to use up the memory.
  MaxPasses = 64;
  MaxMemoryKB = 1024 * 1024;

var
  Rng: ISecureRandom;
  KeyTime: integer = 0;

function SecureRng: ISecureRandom;
begin
  if Rng = nil then
    Rng := TSecureRandom.Create;
  Result := Rng;
end;

function RandomBytes(Count: integer): TBytes;
begin
  Result := TSecureRandom.GetNextBytes(SecureRng, Count);
end;

function RandomID: string;
begin
  Result := BytesToHex(RandomBytes(16));
end;

function BytesToHex(const B: TBytes): string;
begin
  Result := THexEncoder.Encode(B, False);
end;

function HexToBytes(const S: string): TBytes;
begin
  Result := THexEncoder.Decode(S);
end;

function Sha256Hex(const B: TBytes): string;
begin
  Result := BytesToHex(TDigestUtilities.CalculateDigest('SHA-256', B));
end;

function SameBytes(const A, B: TBytes): boolean;
begin
  Result := (Length(A) = Length(B)) and ((Length(A) = 0) or CompareMem(@A[0], @B[0], Length(A)));
end;

function BytesToText(const B: TBytes): string;
begin
  Result := '';
  SetLength(Result, Length(B));
  if Length(B) > 0 then
    Move(B[0], Result[1], Length(B));
  SetCodePage(rawbytestring(Result), CP_UTF8, False);
end;

function StartsWith(const Data: TBytes; const Start: string): boolean;
begin
  Result := (Length(Data) >= Length(Start)) and CompareMem(@Data[0], @Start[1], Length(Start));
end;

function IsSealedVault(const Data: TBytes): boolean;
begin
  Result := StartsWith(Data, VaultMagic) or IsSingleVault(Data) or IsPasswordVault(Data);
end;

function IsSingleVault(const Data: TBytes): boolean;
begin
  Result := StartsWith(Data, SingleVaultMagic);
end;

function IsPasswordVault(const Data: TBytes): boolean;
begin
  Result := StartsWith(Data, PasswordVaultMagic);
end;

function IsNewerVault(const Data: TBytes): boolean;
begin
  Result := StartsWith(Data, Magic) and (Length(Data) > Length(Magic)) and (Data[Length(Magic)] in [5..31]);
end;

function DeriveKey(const Password: string; const Salt: TBytes; Passes, MemoryKB, Lanes: integer): TBytes;
var
  Gen: IArgon2ParametersGenerator;
  Start: QWord;
begin
  Start := GetTickCount64;
  Gen := TArgon2ParametersGenerator.Create();
  Gen.Init(TCryptoLibArgon2Type.Argon2ID,
    TCryptoLibArgon2Version.Argon2Version13, BytesOf(Password), Salt,
    nil, nil, Passes, MemoryKB, Lanes, TCryptoLibArgon2MemoryCostType.MemoryAsKB);
  Result := (Gen.GenerateDerivedMacParameters(256) as IKeyParameter).GetKey();
  KeyTime := Max(1, integer(GetTickCount64 - Start));
end;

function KeyMilliseconds: integer;
begin
  if KeyTime = 0 then
    DeriveKey('x', RandomBytes(SaltSize), KdfPasses, KdfMemoryKB, KdfLanes);
  Result := KeyTime;
end;

const
  Aes = 'AES/GCM/NOPADDING';
  ChaCha = 'CHACHA20-POLY1305';

function Crypt(const Name: string; Encrypt: boolean; const Input, Key, Nonce, Header: TBytes): TBytes;
var
  Cipher: IBufferedCipher;
begin
  Cipher := TCipherUtilities.GetCipher(Name);
  Cipher.Init(Encrypt, TAeadParameters.Create(TKeyParameter.Create(Key) as IKeyParameter, TagSize * 8, Nonce, Header));
  Result := Cipher.DoFinal(Input);
end;

// Kdf is passes, memory, lanes and salt as they are in a file.
function KeyFromPassword(const Password: string; const Kdf: TBytes): TBytes;
var
  Passes, MemoryKB: longword;
  Lanes: byte;
begin
  Passes := TPack.LE_To_UInt32(Kdf);
  MemoryKB := TPack.LE_To_UInt32(Kdf, 4);
  Lanes := Kdf[8];
  if (Passes < 1) or (Passes > MaxPasses) or (Lanes < 1) or (Lanes > 64) or (MemoryKB < 8 * longword(Lanes)) or (MemoryKB > MaxMemoryKB) then
    raise EVaultLocked.Create('The vault file is damaged.');
  Result := DeriveKey(Password, Copy(Kdf, 9, SaltSize), Passes, MemoryKB, Lanes);
end;

function SealWith(const Key, Plain, Bound: TBytes): TBytes;
var
  Nonce: TBytes;
begin
  Nonce := RandomBytes(NonceSize);
  Result := Concat(Nonce, Crypt(Aes, True, Plain, Key, Nonce, Bound));
end;

// The first half is for AES, the second one for ChaCha20.
function TwoKeys(const Key: TBytes): TBytes;
begin
  Result := TMacUtilities.CalculateMac('HMAC-SHA512', TKeyParameter.Create(Key) as IKeyParameter, BytesOf('Agneta two ciphers 1'));
end;

function SealTwice(const Key, Plain, Bound: TBytes): TBytes;
var
  Nonce, Both: TBytes;
begin
  Both := TwoKeys(Key);
  Nonce := RandomBytes(NonceSize);
  Result := Concat(Nonce, Crypt(ChaCha, True, SealWith(Copy(Both, 0, DataKeySize), Plain, Bound), Copy(Both, DataKeySize, DataKeySize), Nonce, Bound));
end;

function OpenTwice(const Key, Sealed, Bound: TBytes; const Problem: string): TBytes;
var
  Both: TBytes;
begin
  Both := TwoKeys(Key);
  try
    Result := Crypt(ChaCha, False, Copy(Sealed, NonceSize, MaxInt), Copy(Both, DataKeySize, DataKeySize), Copy(Sealed, 0, NonceSize), Bound);
  except
    on Exception do
      raise EVaultLocked.Create(Problem);
  end;
  Result := OpenWith(Copy(Both, 0, DataKeySize), Result, Bound, Problem);
end;

// A data key, sealed with one cipher or with both.
function OpenDataKey(const Key, Sealed, Bound: TBytes; const Problem: string): TBytes;
begin
  if Length(Sealed) = SealedKeySize then
    Result := OpenWith(Key, Sealed, Bound, Problem)
  else
    Result := OpenTwice(Key, Sealed, Bound, Problem);
end;

function OpenWith(const Key, Sealed, Bound: TBytes; const Problem: string): TBytes;
begin
  try
    Result := Crypt(Aes, False, Copy(Sealed, NonceSize, MaxInt), Key, Copy(Sealed, 0, NonceSize), Bound);
  except
    on Exception do
      raise EVaultLocked.Create(Problem);
  end;
end;

function OpenPasswordVault(const Data: TBytes; const Password: string): TBytes;
begin
  if not IsPasswordVault(Data) or (Length(Data) < PasswordVaultHeaderSize + TagSize) then
    raise EVaultLocked.Create('This is not an Agneta vault, or it is cut short.');
  Result := OpenWith(KeyFromPassword(Password, Copy(Data, 7, KdfSize)), Copy(Data, 7 + KdfSize, MaxInt), Copy(Data, 0, PasswordVaultHeaderSize),
    'Wrong password, or the vault file is damaged.');
end;

function OpenFirstVault(const Data: TBytes; const Password: string): TBytes;
var
  Cipher: IBufferedCipher;
begin
  Result := nil;
  try
    if Length(Data) < 32 then
      raise EVaultLocked.Create('');
    Cipher := TCipherUtilities.GetCipher('AES/CBC/PKCS7PADDING');
    Cipher.Init(False, TParametersWithIV.Create(TKeyParameter.Create(DeriveKey(Password, Copy(Data, 0, 16), 3, 65536, 4)) as IKeyParameter, Copy(Data, 16, 16)));
    // a wrong password shows up as bad padding here
    Result := Cipher.DoFinal(Copy(Data, 32, MaxInt));
  except
    on Exception do
      raise EVaultLocked.Create('Wrong password, or the vault file is damaged.');
  end;
end;

function PasswordPart(const Password: string; const DataKey: TBytes): TBytes;
var
  Kdf: TBytes;
begin
  Kdf := Concat(TPack.UInt32_To_LE(KdfPasses), TPack.UInt32_To_LE(KdfMemoryKB), TBytes.Create(KdfLanes), RandomBytes(SaltSize));
  Result := Concat(Kdf, SealTwice(KeyFromPassword(Password, Kdf), DataKey, Kdf));
end;

function NewLock(const Password: string): TVaultLock;
begin
  if Password = '' then
    raise EVaultError.Create('The vault needs a master password.');
  Result.DataKey := RandomBytes(DataKeySize);
  Result.KeySalt := RandomBytes(DataKeySize);
  Result.Keys := nil;
  Result.Password := PasswordPart(Password, Result.DataKey);
end;

// Reads the lock and says where the sealed entries start.
function ParseLock(const Data: TBytes; out Lock: TVaultLock): integer;
var
  At: integer;

  function Take(Count: integer): TBytes;
  begin
    if Count > Length(Data) - At then
      raise EVaultLocked.Create('The vault file is cut short.');
    Result := Copy(Data, At, Count);
    Inc(At, Count);
  end;

  function TakeSealedKey: TBytes;
  var
    Size: integer;
  begin
    Size := SealedKeySize;
    if not IsSingleVault(Data) then
      Size := Take(1)[0];
    if (Size <> SealedKeySize) and (Size <> TwiceKeySize) then
      raise EVaultLocked.Create('The vault file is damaged.');
    Result := Take(Size);
  end;

var
  I, Size: integer;
  Part: TBytes;
begin
  Lock := Default(TVaultLock);
  if not StartsWith(Data, VaultMagic) and not IsSingleVault(Data) then
    raise EVaultLocked.Create('This is not an Agneta vault.');
  At := Length(VaultMagic);
  Part := Take(KdfSize);
  Lock.Password := Concat(Part, TakeSealedKey);
  Lock.KeySalt := Take(DataKeySize);
  Size := Take(1)[0];
  if Size > MaxKeys then
    raise EVaultLocked.Create('The vault file is damaged.');
  SetLength(Lock.Keys, Size);
  for I := 0 to High(Lock.Keys) do
  begin
    Part := Take(3);
    Size := Part[1] + Part[2] shl 8;
    if (Part[0] > Ord(High(TKeyKind))) or (Size = 0) or (Size > MaxCredential) then
      raise EVaultLocked.Create('The vault file is damaged.');
    Lock.Keys[I].Kind := TKeyKind(Part[0]);
    Lock.Keys[I].Credential := Take(Size);
    Lock.Keys[I].Sealed := TakeSealedKey;
  end;
  Result := At;
  Take(NonceSize + TagSize);
end;

function ReadLock(const Data: TBytes): TVaultLock;
begin
  ParseLock(Data, Result);
end;

procedure UnlockWithPassword(var Lock: TVaultLock; const Password: string);
var
  Kdf: TBytes;
begin
  Kdf := Copy(Lock.Password, 0, KdfSize);
  Lock.DataKey := OpenDataKey(KeyFromPassword(Password, Kdf), Copy(Lock.Password, KdfSize, MaxInt), Kdf, 'Wrong password, or the vault file is damaged.');
end;

function Strengthen(var Lock: TVaultLock; const Password: string): boolean;
begin
  Result := (Length(Lock.Password) <> KdfSize + TwiceKeySize) or (int64(TPack.LE_To_UInt32(Lock.Password)) * TPack.LE_To_UInt32(Lock.Password, 4) <
    int64(KdfPasses) * KdfMemoryKB);
  if Result then
    Lock.Password := PasswordPart(Password, Lock.DataKey);
end;

function UnlockWithKey(var Lock: TVaultLock; Index: integer; const Secret: TBytes): boolean;
begin
  Lock.DataKey := OpenDataKey(Secret, Lock.Keys[Index].Sealed, Lock.Keys[Index].Credential, 'The security key does not open this vault.');
  Result := Length(Lock.Keys[Index].Sealed) = SealedKeySize;
  if Result then
  begin
    // a copy of the lock made before keeps its own list
    Lock.Keys := Copy(Lock.Keys, 0, Length(Lock.Keys));
    Lock.Keys[Index].Sealed := SealTwice(Secret, Lock.DataKey, Lock.Keys[Index].Credential);
  end;
end;

procedure AddSecurityKey(var Lock: TVaultLock; const Credential, Secret: TBytes; Kind: TKeyKind);
var
  Key: TSecurityKey;
  I: integer;
begin
  if Length(Lock.DataKey) <> DataKeySize then
    raise EVaultError.Create('The vault is locked.');
  // a copy of the lock made before keeps its own list
  Lock.Keys := Copy(Lock.Keys, 0, Length(Lock.Keys));
  for I := High(Lock.Keys) downto 0 do
    if SameBytes(Lock.Keys[I].Credential, Credential) then
      Delete(Lock.Keys, I, 1);
  if Length(Lock.Keys) >= MaxKeys then
    raise EVaultError.CreateFmt('A vault has at most %d security keys.', [MaxKeys]);
  if (Length(Credential) = 0) or (Length(Credential) > MaxCredential) or (Length(Secret) <> DataKeySize) then
    raise EVaultError.Create('The security key gave an answer Agneta cannot use.');
  Key.Credential := Credential;
  Key.Kind := Kind;
  Key.Sealed := SealTwice(Secret, Lock.DataKey, Credential);
  SetLength(Lock.Keys, Length(Lock.Keys) + 1);
  Lock.Keys[High(Lock.Keys)] := Key;
end;

procedure RemoveSecurityKey(var Lock: TVaultLock; const Credential: TBytes);
var
  I: integer;
begin
  Lock.Keys := Copy(Lock.Keys, 0, Length(Lock.Keys));
  for I := High(Lock.Keys) downto 0 do
    if SameBytes(Lock.Keys[I].Credential, Credential) then
      Delete(Lock.Keys, I, 1);
end;

function SealVault(const Plain: TBytes; const Lock: TVaultLock): TBytes;
var
  Header: TBytes;
  Key: TSecurityKey;
  Size: integer;
begin
  if Length(Lock.DataKey) <> DataKeySize then
    raise EVaultError.Create('The vault has no master password.');
  // never a file that the reader turns away
  if Length(Lock.Keys) > MaxKeys then
    raise EVaultError.CreateFmt('A vault has at most %d security keys.', [MaxKeys]);
  Header := Concat(BytesOf(VaultMagic), Copy(Lock.Password, 0, KdfSize), TBytes.Create(Length(Lock.Password) - KdfSize),
    Copy(Lock.Password, KdfSize, MaxInt), Lock.KeySalt, TBytes.Create(Length(Lock.Keys)));
  for Key in Lock.Keys do
  begin
    Size := Length(Key.Credential);
    Header := Concat(Header, TBytes.Create(Ord(Key.Kind), Size and 255, Size shr 8), Key.Credential, TBytes.Create(Length(Key.Sealed)), Key.Sealed);
  end;
  Result := Concat(Header, SealTwice(Lock.DataKey, Plain, Header));
end;

function OpenVault(const Data: TBytes; const Lock: TVaultLock): TBytes;
const
  Problem = 'The vault file is damaged, or its master password was changed.';
var
  InFile: TVaultLock;
  At: integer;
begin
  At := ParseLock(Data, InFile);
  if IsSingleVault(Data) then
    Result := OpenWith(Lock.DataKey, Copy(Data, At, MaxInt), Copy(Data, 0, At + NonceSize), Problem)
  else
    Result := OpenTwice(Lock.DataKey, Copy(Data, At, MaxInt), Copy(Data, 0, At), Problem);
end;

function SealBlob(const Plain, Key: TBytes; const Name: string): TBytes;
begin
  Result := Concat(BytesOf(BlobMagic), SealTwice(Key, Plain, BytesOf(BlobMagic + Name)));
end;

function IsSingleBlob(const Data: TBytes): boolean;
begin
  Result := StartsWith(Data, SingleBlobMagic);
end;

function OpenBlob(const Data, Key: TBytes; const Name: string): TBytes;
const
  Damaged = 'The attachment file is damaged.';
begin
  if StartsWith(Data, BlobMagic) then
    Exit(OpenTwice(Key, Copy(Data, Length(BlobMagic), MaxInt), BytesOf(BlobMagic + Name), Damaged));
  if not IsSingleBlob(Data) or (Length(Data) < BlobHeaderSize + TagSize) then
    raise EVaultError.Create(Damaged);
  Result := OpenWith(Key, Copy(Data, Length(BlobMagic), MaxInt), Concat(Copy(Data, 0, BlobHeaderSize), BytesOf(Name)), Damaged);
end;

function ReadFileBytes(const FileName: string; Limit: int64): TBytes;
var
  F: TFileStream;
begin
  Result := nil;
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    if (Limit > 0) and (F.Size > Limit) then
      raise EVaultError.CreateFmt('%s is larger than %d MB.', [ExtractFileName(FileName), Limit div (1024 * 1024)]);
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

procedure ReplaceWith(const TempName, FileName: string);
{$IFDEF UNIX}
var
  Dir: cint;
begin
  if not RenameFile(TempName, FileName) then
    raise EVaultError.CreateFmt('%s could not be replaced.', [FileName]);
  // the rename itself has to reach the disk too
  Dir := FpOpen(ExtractFilePath(ExpandFileName(FileName)), O_RDONLY);
  if Dir >= 0 then
  begin
    FileFlush(Dir);
    FpClose(Dir);
  end;
end;
{$ELSE}
var
  Attempt: integer;
begin
  // a virus scanner or the search indexer may hold the file for a moment
  for Attempt := 1 to 30 do
  begin
    if MoveFileExW(pwidechar(UTF8Decode(TempName)), pwidechar(UTF8Decode(FileName)), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
      Exit;
    if not (GetLastError in [ERROR_ACCESS_DENIED, ERROR_SHARING_VIOLATION, ERROR_LOCK_VIOLATION]) then
      Break;
    Sleep(100);
  end;
  raise EVaultError.CreateFmt('%s could not be replaced.', [FileName]);
end;
{$ENDIF}

procedure WriteFileSafely(const FileName: string; const Data: TBytes);
var
  TempName: string;
  F: TFileStream;
begin
  TempName := FileName + '.' + Copy(RandomID, 1, 8) + '.tmp';
  try
    F := TFileStream.Create(TempName, fmCreate, &600);
    try
      if Length(Data) > 0 then
        F.WriteBuffer(Data[0], Length(Data));
      if not FileFlush(F.Handle) then
        raise EVaultError.Create('The disk did not confirm the write.');
    finally
      F.Free;
    end;
    if not SameBytes(ReadFileBytes(TempName), Data) then
      raise EVaultError.Create('The file did not read back as it was written.');
    ReplaceWith(TempName, FileName);
  except
    SysUtils.DeleteFile(TempName);
    raise;
  end;
end;

end.
