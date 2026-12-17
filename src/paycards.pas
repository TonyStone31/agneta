unit PayCards;

{$mode ObjFPC}{$H+}

// What the number and the date of a payment card say: whose card it is, how it
// is written, whether it can be right. The desktop and the phone share it.

interface

// The digits alone.
function CardDigits(const S: string): string;
// The length is one that cards have, and the check digit fits. A number that
// fails this was nearly always mistyped, but a few real cards fail it too.
function CardNumberFits(const Digits: string): boolean;
// 'Visa', 'Mastercard', 'American Express', 'Discover', 'Diners Club', 'JCB',
// 'UnionPay', 'Maestro', or '' for another one. The first digits are enough.
function CardBrand(const Digits: string): string;
// As it stands on the card: 4242 4242 4242 4242.
function CardGrouped(const Digits: string): string;
// The last four digits, for lists.
function CardMasked(const Digits: string): string;
// Reads 2031-04, 04/31, 04/2031, 4/2031 and April,2031.
function ReadExpiry(const S: string; out Year, Month: integer): boolean;
// 04/31 for 2031-04. Anything else stays as it is.
function ExpiryText(const Stored: string): string;
// A card is good through the last day of its month.
function CardExpired(const Stored: string; const Today: TDateTime): boolean;

implementation

uses
  SysUtils;

const
  ShortestNumber = 12;
  LongestNumber = 19;
  Amex = 'American Express';

function CardDigits(const S: string): string;
var
  C: char;
begin
  Result := '';
  for C in S do
    if C in ['0'..'9'] then
      Result := Result + C;
end;

// The check digit of Hans Peter Luhn: every second digit from the right counts twice.
function CheckDigitFits(const Digits: string): boolean;
var
  I, N, Sum: integer;
begin
  Sum := 0;
  for I := Length(Digits) downto 1 do
  begin
    N := Ord(Digits[I]) - Ord('0');
    if Odd(Length(Digits) - I) then
      N := N * 2;
    Sum := Sum + N div 10 + N mod 10;
  end;
  Result := Sum mod 10 = 0;
end;

function CardNumberFits(const Digits: string): boolean;
var
  N: integer;
begin
  N := Length(Digits);
  if (N < ShortestNumber) or (N > LongestNumber) or (CardDigits(Digits) <> Digits) then
    Exit(False);
  case CardBrand(Digits) of
    Amex: Result := N = 15;
    'Mastercard': Result := N = 16;
    'Visa': Result := N in [13, 16, 19];
    else
      Result := True;
  end;
  Result := Result and CheckDigitFits(Digits);
end;

function CardBrand(const Digits: string): string;

  // The number begins with one from First to Last, which have as many digits.
  function Starts(First, Last: integer): boolean;
  var
    Size, Start: integer;
  begin
    Size := Length(IntToStr(First));
    Result := (Length(Digits) >= Size) and TryStrToInt(Copy(Digits, 1, Size), Start) and (Start >= First) and (Start <= Last);
  end;

begin
  if Starts(4, 4) then
    Result := 'Visa'
  else if Starts(51, 55) or Starts(2221, 2720) then
    Result := 'Mastercard'
  else if Starts(34, 34) or Starts(37, 37) then
    Result := Amex
  else if Starts(300, 305) or Starts(3095, 3095) or Starts(36, 36) or Starts(38, 39) then
    Result := 'Diners Club'
  else if Starts(3528, 3589) then
    Result := 'JCB'
  else if Starts(6011, 6011) or Starts(644, 649) or Starts(65, 65) then
    Result := 'Discover'
  else if Starts(62, 62) then
    Result := 'UnionPay'
  else if Starts(50, 50) or Starts(56, 58) or Starts(639, 639) or Starts(6304, 6304) or Starts(67, 67) then
    Result := 'Maestro'
  else
    Result := '';
end;

function CardGrouped(const Digits: string): string;
var
  I: integer;
  IsAmex: boolean;
begin
  Result := '';
  IsAmex := CardBrand(Digits) = Amex;
  for I := 1 to Length(Digits) do
  begin
    if IsAmex and (I in [5, 11]) or not IsAmex and (I > 1) and (I mod 4 = 1) then
      Result := Result + ' ';
    Result := Result + Digits[I];
  end;
end;

function CardMasked(const Digits: string): string;
begin
  Result := '';
  if Digits = '' then
    Exit;
  Result := '••••';
  // of a few digits the last four would be all there is
  if Length(Digits) > 4 then
    Result := Result + ' ' + Copy(Digits, Length(Digits) - 3, 4);
end;

// 1 to 12 for april or apr, or 0.
function MonthNamed(const Name: string): integer;
const
  Names: array[1..12] of string = ('january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december');
begin
  Result := High(Names);
  while (Result > 0) and (LowerCase(Name) <> Names[Result]) and (LowerCase(Name) <> Copy(Names[Result], 1, 3)) do
    Dec(Result);
end;

function ReadExpiry(const S: string; out Year, Month: integer): boolean;
var
  Parts: TStringArray;
  First, Second: string;
begin
  Year := 0;
  Month := 0;
  Result := False;
  Parts := S.Split(['-', '/', ',', '.', ' '], TStringSplitOptions.ExcludeEmpty);
  if Length(Parts) <> 2 then
    Exit;
  First := Parts[0];
  Second := Parts[1];
  // the year in front
  if Length(First) = 4 then
  begin
    First := Parts[1];
    Second := Parts[0];
  end;
  Month := MonthNamed(First);
  if (Month = 0) and (Length(First) <= 2) and (CardDigits(First) = First) then
    Month := StrToInt(First);
  if (Length(Second) in [2, 4]) and (CardDigits(Second) = Second) then
    Year := StrToInt(Second);
  if Length(Second) = 2 then
    Year := Year + 2000;
  Result := (Month in [1..12]) and (Year >= 2000) and (Year < 2100);
end;

function ExpiryText(const Stored: string): string;
var
  Year, Month: integer;
begin
  Result := Stored;
  if ReadExpiry(Stored, Year, Month) then
    Result := Format('%.2d/%.2d', [Month, Year mod 100]);
end;

function CardExpired(const Stored: string; const Today: TDateTime): boolean;
var
  Year, Month: integer;
begin
  Result := ReadExpiry(Stored, Year, Month) and (Today >= IncMonth(EncodeDate(Year, Month, 1)));
end;

end.
