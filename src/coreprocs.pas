unit CoreProcs;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Math;

const
  // From this many bits on a password is good: the strength label says so, a
  // master password is taken without a warning, and the password check does
  // not list it as weak.
  GoodBits = 50;

// How many guesses a password stands up to, as a power of two. Words, runs
// like 1234 or qwerty, repeats and years count for little, as programs that
// guess try those first. It is an estimate, and rather too low than too high.
function GuessBits(const Password: string): extended;
// The same from 0 to 100, for the meter.
function CalculatePasswordStrength(const Password: string): extended;
// The word for a strength score: Useless, Very weak, ... Very strong.
function PasswordStrengthLabel(Score: extended): string;
// How long guessing takes on average, in words: 'about 12 years'.
function GuessTime(Bits, GuessesPerSecond: extended): string;

// The size of a file in words: '1 KB' for anything smaller, '3.2 MB'.
function FileSizeText(Size: int64): string;

// How long ago, in words: '5 minutes ago'. Both in the same time zone.
function TimeAgo(const ATime, ANow: TDateTime): string;

// The folder of the vault and settings for a program at ExeName: its own
// folder, or the one holding the bundle for a program in a Mac .app.
function DataFolderOf(const ExeName: string): string;

// A random password with at least one character of each chosen class.
// Every choice comes from the operating system's random source.
function CreateRandomPassword(const symbolSet: string; desiredLen: integer;
  const allowDuplicateCharacters, includeSymbols, includeNumbers, includeUpperCase, includeLowerCase, excludeSimilar: boolean): string;
// A number from Min to Max, both included, from the same source.
function GenerateSecureRandomNumber(Min, Max: int32): int32;
// The same characters in a new random order.
function ShuffleStringWithSecureRandom(const inputStr: string): string;

implementation

uses
  DateUtils, VaultCrypt;

const
  WordBits = 13;      // one word out of some 8000
  WordLetters = 8;    // a longer run of letters is taken for several words

// Whether letters in one case read like a word, not like random ones.
function LooksLikeWord(const S: string): boolean;
var
  I, Vowels, Consonants: integer;
begin
  Result := False;
  if Length(S) < 3 then
    Exit;
  Vowels := 0;
  Consonants := 0;
  for I := 1 to Length(S) do
    if S[I] in ['a', 'e', 'i', 'o', 'u', 'y'] then
    begin
      Inc(Vowels);
      Consonants := 0;
    end
    else
    begin
      Inc(Consonants);
      if (Consonants > 4) or ((S[I] = 'q') and (Copy(S, I + 1, 1) <> 'u')) then
        Exit;
    end;
  Result := (Vowels * 5 >= Length(S)) and (Vowels * 3 <= Length(S) * 2);
end;

function BitsOfWords(const S: string): extended;
begin
  Result := WordBits * ((Length(S) + WordLetters - 1) div WordLetters);
end;

// How many characters from Start on follow each other: abc, 4321, qwerty.
function RunLength(const S: string; Start: integer): integer;
const
  Rows: array[0..2] of string = ('qwertyuiop', 'asdfghjkl', 'zxcvbnm');
var
  Step, N, At: integer;
  Row: string;
begin
  Result := 1;
  for Step := -1 to 1 do
  begin
    N := 1;
    while (Start + N <= Length(S)) and (S[Start] in ['a'..'z', '0'..'9']) and (Ord(S[Start + N]) = Ord(S[Start + N - 1]) + Step) do
      Inc(N);
    Result := Max(Result, N);
  end;
  for Row in Rows do
  begin
    At := Pos(S[Start], Row);
    N := 1;
    while (At > 0) and (Start + N <= Length(S)) and (Copy(Row, At + N, 1) = S[Start + N]) do
      Inc(N);
    Result := Max(Result, N);
  end;
end;

function GuessBits(const Password: string): extended;
var
  Lower, word, Plain: string;
  I, N, Pool, Tail: integer;
  PerChar, AsWord: extended;
  C: char;
  HasUpper, HasLower, HasNumber, HasSymbol: boolean;
begin
  Result := 0;
  if Password = '' then
    Exit;
  HasUpper := False;
  HasLower := False;
  HasNumber := False;
  HasSymbol := False;
  for C in Password do
    case C of
      'A'..'Z': HasUpper := True;
      'a'..'z': HasLower := True;
      '0'..'9': HasNumber := True;
      else
        HasSymbol := True;
    end;
  Pool := 26 * Ord(HasUpper) + 26 * Ord(HasLower) + 10 * Ord(HasNumber) + 33 * Ord(HasSymbol);
  PerChar := Log2(Pool);
  Lower := LowerCase(Password);

  I := 1;
  while I <= Length(Password) do
  begin
    // a word: small letters, the first one perhaps a capital
    N := 0;
    if Password[I] in ['A'..'Z', 'a'..'z'] then
    begin
      N := 1;
      while (I + N <= Length(Password)) and (Password[I + N] in ['a'..'z']) do
        Inc(N);
      if (N = 1) and (Password[I] in ['A'..'Z']) then
        while (I + N <= Length(Password)) and (Password[I + N] in ['A'..'Z']) do
          Inc(N);
    end;
    word := Copy(Lower, I, N);
    if RunLength(Lower, I) >= 3 then
    begin
      N := RunLength(Lower, I);
      Result := Result + 5 + Log2(N);
    end
    else if LooksLikeWord(word) then
    begin
      Result := Result + Min(BitsOfWords(word), N * PerChar);
      if Password[I] in ['A'..'Z'] then
        Result := Result + 1;
    end
    else if (Pos(Copy(Password, I, 2), '19 20') > 0) and (I + 3 <= Length(Password)) and (Password[I] in ['1', '2']) and
      (Password[I + 1] in ['0', '9']) and (Password[I + 2] in ['0'..'9']) and (Password[I + 3] in ['0'..'9']) then
    begin
      N := 4;
      Result := Result + 7;
    end
    else if (I > 1) and (Password[I] in [' ', '-', '_', '.']) then
    begin
      // what stands between words
      N := 1;
      Result := Result + 1;
    end
    else
    begin
      // letters that are no word are taken one by one, as a run may start later
      N := 1;
      // the later bytes of one character beyond ASCII add nothing
      if not (Password[I] in [#128..#191]) then
        Result := Result + PerChar;
    end;
    Inc(I, N);
  end;

  // P@ssw0rd1! is a word as well: an ending, and signs that look like letters
  Tail := Length(Lower);
  while (Tail > 0) and not (Lower[Tail] in ['a'..'z']) do
    Dec(Tail);
  Plain := Copy(Password, 1, Tail);
  // letters in mixed case are chance, not a word
  if (Plain <> UpperCase(Plain)) and (Copy(Plain, 2, MaxInt) <> Copy(Lower, 2, Tail - 1)) then
    Exit;
  Plain := Copy(Lower, 1, Tail);
  for I := 1 to Length(Plain) do
    case Plain[I] of
      '@', '4': Plain[I] := 'a';
      '0': Plain[I] := 'o';
      '1', '!': Plain[I] := 'i';
      '3': Plain[I] := 'e';
      '5', '$': Plain[I] := 's';
      '7': Plain[I] := 't';
    end;
  for C in Plain do
    if not (C in ['a'..'z']) then
      Exit;
  if LooksLikeWord(Plain) then
  begin
    AsWord := BitsOfWords(Plain) + 3;
    if Tail < Length(Password) then
      AsWord := AsWord + GuessBits(Copy(Password, Tail + 1, MaxInt));
    Result := Min(Result, AsWord);
  end;
end;

function CalculatePasswordStrength(const Password: string): extended;
begin
  Result := Min(GuessBits(Password), 100);
end;

function PasswordStrengthLabel(Score: extended): string;
const
  Labels: array[0..6] of string = (
    'Useless', 'Very weak', 'Weak', 'Fair', 'Good', 'Strong', 'Very strong');
begin
  Result := Labels[EnsureRange(Round(Score / 14.28), 0, High(Labels))];
end;

function GuessTime(Bits, GuessesPerSecond: extended): string;
const
  Year = 365.25 * 86400;
  Units: array[0..7] of extended = (1, 60, 3600, 86400, Year, 1000 * Year, 1E6 * Year, 1E9 * Year);
  Names: array[0..7] of string = ('second', 'minute', 'hour', 'day', 'year', 'thousand year', 'million year', 'billion year');
var
  Seconds: extended;
  I: integer;
  N: int64;
begin
  // half of all guesses, on average
  Seconds := Power(2, Bits - 1) / GuessesPerSecond;
  if Seconds < 1 then
    Exit('less than a second');
  if Seconds >= 1.4E10 * Year then
    Exit('longer than the universe has existed');
  I := High(Units);
  while Seconds < Units[I] do
    Dec(I);
  N := Round(Seconds / Units[I]);
  Result := Format('about %d %s', [N, Names[I]]);
  if (N <> 1) or (I > 4) then
    Result := Result + 's';
end;

function FileSizeText(Size: int64): string;
const
  MB = 1024 * 1024;
begin
  if Size >= MB then
    Result := Format('%.1f MB', [Size / MB])
  else
    Result := Format('%.0n KB', [Max(1, Size / 1024)]);
end;

function GenerateSecureRandomNumber(Min, Max: int32): int32;
begin
  if Min > Max then
    raise Exception.Create('Min cannot be greater than Max');
  // Next(N) is 0 to N-1
  Result := Min + SecureRng.Next(Max - Min + 1);
end;

function ShuffleStringWithSecureRandom(const inputStr: string): string;
var
  I, J: integer;
  C: char;
begin
  Result := inputStr;
  UniqueString(Result);
  for I := Length(Result) downto 2 do
  begin
    J := GenerateSecureRandomNumber(1, I);
    C := Result[I];
    Result[I] := Result[J];
    Result[J] := C;
  end;
end;

function CreateRandomPassword(const symbolSet: string; desiredLen: integer;
  const allowDuplicateCharacters, includeSymbols, includeNumbers, includeUpperCase, includeLowerCase, excludeSimilar: boolean): string;
var
  upperSet, lowerSet, numberSet, pool, password: string;
  I: integer;

  procedure TakeOne(const FromSet: string);
  var
    C: char;
  begin
    if FromSet = '' then Exit;
    C := FromSet[GenerateSecureRandomNumber(1, Length(FromSet))];
    password := password + C;
    if not allowDuplicateCharacters then
      Delete(pool, Pos(C, pool), 1);
  end;

begin
  upperSet := 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  lowerSet := 'abcdefghijklmnopqrstuvwxyz';
  numberSet := '0123456789';
  if excludeSimilar then
    for I := 1 to Length('0Oo1ilI') do
    begin
      upperSet := StringReplace(upperSet, '0Oo1ilI'[I], '', [rfReplaceAll]);
      lowerSet := StringReplace(lowerSet, '0Oo1ilI'[I], '', [rfReplaceAll]);
      numberSet := StringReplace(numberSet, '0Oo1ilI'[I], '', [rfReplaceAll]);
    end;
  pool := '';
  if includeUpperCase then pool := pool + upperSet;
  if includeLowerCase then pool := pool + lowerSet;
  if includeNumbers then pool := pool + numberSet;
  if includeSymbols then pool := pool + symbolSet;

  // one of each chosen class first, then the rest from the whole pool
  password := '';
  if includeUpperCase then TakeOne(upperSet);
  if includeLowerCase then TakeOne(lowerSet);
  if includeNumbers then TakeOne(numberSet);
  if includeSymbols then TakeOne(symbolSet);
  while (Length(password) < desiredLen) and (pool <> '') do
  begin
    I := GenerateSecureRandomNumber(1, Length(pool));
    password := password + pool[I];
    if not allowDuplicateCharacters then
      Delete(pool, I, 1);
  end;
  Result := Copy(ShuffleStringWithSecureRandom(password), 1, Max(desiredLen, 1));
end;

function TimeAgo(const ATime, ANow: TDateTime): string;

  function Many(N: int64; const What: string): string;
  begin
    Result := Format('%d %s%s ago', [N, What, Copy('s', 1, Ord(N <> 1))]);
  end;

var
  Minutes: int64;
begin
  Minutes := MinutesBetween(ANow, ATime);
  if (Minutes < 1) or (ATime > ANow) then
    Result := 'just now'
  else if Minutes < 60 then
    Result := Many(Minutes, 'minute')
  else if Minutes < 24 * 60 then
    Result := Many(Minutes div 60, 'hour')
  else
    Result := Many(Minutes div (24 * 60), 'day');
end;

function DataFolderOf(const ExeName: string): string;
const
  BundleTail = '.app/Contents/MacOS/';
begin
  Result := ExtractFilePath(ExeName);
  // a new version of the bundle replaces it whole, with all that is inside
  if (Length(Result) > Length(BundleTail)) and SameText(Copy(Result, Length(Result) - Length(BundleTail) + 1, MaxInt), BundleTail) then
    Result := ExtractFilePath(Copy(Result, 1, Length(Result) - Length(BundleTail)));
end;

end.
