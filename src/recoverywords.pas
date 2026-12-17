unit RecoveryWords;

{$mode ObjFPC}{$H+}

// Recovery words: a spare way into the vault for a forgotten master password.
// 256 random bits, written as 24 words of the BIP39 list the way Bitcoin
// wallets write them, the last word with a check in it. They open a sealed
// copy of the data key, like a security key does; nobody but the person who
// wrote them down has them, Agneta does not keep them.

// 256 random bits need no slow key derivation: there is nothing to guess.

interface

uses
  SysUtils, VaultCrypt;

const
  RecoveryWordCount = 24;

// 32 bytes from the random source of the operating system.
function NewRecoveryEntropy: TBytes;
function EntropyToWords(const Entropy: TBytes): TStringArray;
// Reads 24 words from free text: numbers and punctuation in between are
// ignored, and the first four letters of a word are enough. Problem says what
// is wrong, for the person typing them.
function ReadRecoveryWords(const Text: string; out Entropy: TBytes; out Problem: string): boolean;
// The word of the list for a word or its first four or more letters, or ''.
function CompleteWord(const AWord: string): string;

// Copies of a vault are merged by their keys, so words that were replaced or
// taken away elsewhere would come back. Only the newest words count, and
// taking them away puts in new ones that nobody ever saw.

// The place of the recovery words among the security keys, or -1.
function RecoveryKeyIndex(const Lock: TVaultLock): integer;
// When they were made, local time, or 0.
function RecoveryWordsMade(const Lock: TVaultLock): TDateTime;
// The lock has to be open for these. Earlier recovery words stop opening it.
procedure SetRecoveryWords(var Lock: TVaultLock; const Entropy: TBytes);
procedure RemoveRecoveryWords(var Lock: TVaultLock);
// Drops all but the newest, after a merge. True when one was dropped.
function KeepNewestWords(var Lock: TVaultLock): boolean;
// What opens the sealed copy.
function RecoverySecret(const Entropy: TBytes): TBytes;

implementation

uses
  DateUtils, StrUtils, ClpDigestUtilities, ClpMacUtilities, ClpKeyParameter, ClpIKeyParameter;

  {$I bip39english.inc}

const
  EntropySize = 32;
  // the credential is this and the time they were made, UTC
  CredentialStart = 'Agneta recovery words ';
  StampFormat = 'yyyy-mm-dd"T"hh":"nn":"ss"."zzz"Z"';
  StampLength = 24;   // 2026-12-15T02:16:50.123Z
  RemovedMark = ' none';

function NewRecoveryEntropy: TBytes;
begin
  Result := RandomBytes(EntropySize);
end;

function Sha256(const Data: TBytes): TBytes;
begin
  Result := TDigestUtilities.CalculateDigest('SHA-256', Data);
end;

function GetBit(const Bytes: TBytes; Index: integer): integer;
begin
  Result := (Bytes[Index div 8] shr (7 - Index mod 8)) and 1;
end;

function EntropyToWords(const Entropy: TBytes): TStringArray;
var
  Bits: TBytes;
  I, J, Index: integer;
begin
  if Length(Entropy) <> EntropySize then
    raise EVaultError.Create('Recovery words are made of 32 bytes.');
  // 256 bits and 8 of the hash as the check: 264 bits, 24 words of 11
  Result := nil;
  Bits := Concat(Entropy, TBytes.Create(Sha256(Entropy)[0]));
  SetLength(Result, RecoveryWordCount);
  for I := 0 to High(Result) do
  begin
    Index := 0;
    for J := 0 to 10 do
      Index := Index * 2 + GetBit(Bits, I * 11 + J);
    Result[I] := BIP39Words[Index];
  end;
end;

// BIP39 keeps the first four letters of each word unique.
function FindWord(const AWord: string): integer;
var
  I: integer;
begin
  for I := 0 to High(BIP39Words) do
    if (BIP39Words[I] = AWord) or ((Length(AWord) >= 4) and (Pos(AWord, BIP39Words[I]) = 1)) then
      Exit(I);
  Result := -1;
end;

function CompleteWord(const AWord: string): string;
var
  Index: integer;
begin
  Index := FindWord(LowerCase(Trim(AWord)));
  if Index < 0 then
    Result := ''
  else
    Result := BIP39Words[Index];
end;

function ReadRecoveryWords(const Text: string; out Entropy: TBytes; out Problem: string): boolean;
var
  S: string;
  Words: TStringArray;
  Bits: TBytes;
  I, J, Index: integer;
begin
  Result := False;
  Entropy := nil;
  S := LowerCase(Text);
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z']) then
      S[I] := ' ';
  Words := S.Split([' '], TStringSplitOptions.ExcludeEmpty);
  if Length(Words) <> RecoveryWordCount then
  begin
    Problem := Format('That is %d words. Recovery words are %d.', [Length(Words), RecoveryWordCount]);
    Exit;
  end;
  SetLength(Bits, 33);
  FillChar(Bits[0], Length(Bits), 0);
  for I := 0 to High(Words) do
  begin
    Index := FindWord(Words[I]);
    if Index < 0 then
    begin
      Problem := Format('Word %d, "%s", is not one of the words Agneta uses. Check the spelling.', [I + 1, Words[I]]);
      Exit;
    end;
    for J := 0 to 10 do
      if (Index shr (10 - J)) and 1 = 1 then
        Bits[(I * 11 + J) div 8] := Bits[(I * 11 + J) div 8] or (1 shl (7 - (I * 11 + J) mod 8));
  end;
  if Bits[32] <> Sha256(Copy(Bits, 0, 32))[0] then
  begin
    Bits := nil;
    Problem := 'The words do not fit together: one is wrong, or two are swapped.';
    Exit;
  end;
  Entropy := Copy(Bits, 0, 32);
  FillChar(Bits[0], Length(Bits), 0);
  Problem := '';
  Result := True;
end;

function RecoverySecret(const Entropy: TBytes): TBytes;
begin
  Result := TMacUtilities.CalculateMac('HMAC-SHA256', TKeyParameter.Create(Entropy) as IKeyParameter, BytesOf('Agneta recovery words 1'));
end;

function Credential(const Key: TSecurityKey): string;
begin
  Result := BytesToText(Key.Credential);
end;

// The newest of them, taken away or not, or -1.
function NewestWords(const Lock: TVaultLock): integer;
var
  I: integer;
begin
  Result := -1;
  // the stamps sort as text
  for I := 0 to High(Lock.Keys) do
    if (Lock.Keys[I].Kind = kkWords) and ((Result < 0) or (Credential(Lock.Keys[I]) > Credential(Lock.Keys[Result]))) then
      Result := I;
end;

function RecoveryKeyIndex(const Lock: TVaultLock): integer;
begin
  Result := NewestWords(Lock);
  if (Result >= 0) and EndsText(RemovedMark, Credential(Lock.Keys[Result])) then
    Result := -1;
end;

function RecoveryWordsMade(const Lock: TVaultLock): TDateTime;
var
  Index: integer;
begin
  Result := 0;
  Index := RecoveryKeyIndex(Lock);
  if (Index < 0) or not TryISO8601ToDate(Copy(Credential(Lock.Keys[Index]), Length(CredentialStart) + 1, StampLength), Result, True) then
    Exit(0);
  Result := UniversalTimeToLocal(Result);
end;

function KeepNewestWords(var Lock: TVaultLock): boolean;
var
  I, Newest: integer;
  Name: string;
begin
  Result := False;
  Newest := NewestWords(Lock);
  if Newest < 0 then
    Exit;
  Name := Credential(Lock.Keys[Newest]);
  // a copy of the lock made before keeps its own list
  Lock.Keys := Copy(Lock.Keys, 0, Length(Lock.Keys));
  for I := High(Lock.Keys) downto 0 do
    if (Lock.Keys[I].Kind = kkWords) and (Credential(Lock.Keys[I]) <> Name) then
    begin
      Delete(Lock.Keys, I, 1);
      Result := True;
    end;
end;

procedure PutWords(var Lock: TVaultLock; const Secret: TBytes; const Mark: string);
var
  Kept: TVaultLock;
  I: integer;
begin
  Kept := Lock;
  Lock.Keys := Copy(Lock.Keys, 0, Length(Lock.Keys));
  for I := High(Lock.Keys) downto 0 do
    if Lock.Keys[I].Kind = kkWords then
      Delete(Lock.Keys, I, 1);
  try
    AddSecurityKey(Lock, BytesOf(CredentialStart + FormatDateTime(StampFormat, LocalTimeToUniversal(Now)) + Mark), Secret, kkWords);
  except
    Lock := Kept;
    raise;
  end;
end;

procedure SetRecoveryWords(var Lock: TVaultLock; const Entropy: TBytes);
begin
  if Length(Entropy) <> EntropySize then
    raise EVaultError.Create('Recovery words are made of 32 bytes.');
  PutWords(Lock, RecoverySecret(Entropy), '');
end;

procedure RemoveRecoveryWords(var Lock: TVaultLock);
begin
  PutWords(Lock, RandomBytes(EntropySize), RemovedMark);
end;

end.
