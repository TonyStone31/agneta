unit KindTexts;

{$mode ObjFPC}{$H+}

// How the fields of payment cards and people are called, written and read.

interface

uses
  VaultStore;

const
  // what the boxes are called, here and in lists of earlier values
  FieldNames: array[TEntryField] of string =
    ('Name', 'Website', 'User name', 'Password', 'Setup key', 'Notes', 'Folder', 'Name on the card', 'Card number', 'Good through',
    'Security code', 'PIN', 'First name', 'Middle name', 'Last name', 'Company', 'Birthday', 'Email', 'Phone', 'Street', 'Street, second line',
    'City', 'State or region', 'ZIP or postal code', 'Country', 'Passkey');

// By its name in the file.
function FieldNamed(const Key: string): TEntryField;
// A value as it is read by people: the number in groups, the month as on the card.
function ShownValue(Field: TEntryField; const Value: string): string;
// The reverse. What cannot be read stays as it was typed.
function KeptValue(Field: TEntryField; const Text: string): string;
// yyyy-mm-dd out of a date with a year of four digits, in the order of this
// computer when the year is last and both could be the month. '' when it is none.
function ReadBirthday(const Text: string; DayFirst: boolean): string;
// Whether this computer writes the day before the month.
function DayComesFirst: boolean;
// What an earlier value was of, with the value when it is no secret.
function EarlierText(const Old: TOldValue): string;
// The second line in a list.
function KindDetail(Entry: TVaultEntry): string;
function FullName(Entry: TVaultEntry): string;

implementation

uses
  SysUtils, StrUtils, PayCards;

// Free Pascal knows the order of a date only on Windows. Elsewhere the country
// tells; only the United States and a few others put the month first.
function DayComesFirst: boolean;
{$IFDEF UNIX}
var
  Place: string;
begin
  Place := GetEnvironmentVariable('LC_ALL');
  if Place = '' then
    Place := GetEnvironmentVariable('LC_TIME');
  if Place = '' then
    Place := GetEnvironmentVariable('LANG');
  Result := (Pos('_', Place) > 0) and (Pos('_US', Place) = 0) and (Pos('_PH', Place) = 0);
end;
  {$ELSE}
begin
  Result := LowerCase(Copy(DefaultFormatSettings.ShortDateFormat, 1, 1)) = 'd';
end;
{$ENDIF}

function ReadBirthday(const Text: string; DayFirst: boolean): string;
var
  Parts: TStringArray;
  N: array[0..2] of integer;
  I: integer;
  Day: TDateTime;
begin
  Result := '';
  Parts := Trim(Text).Split(['-', '/', '.']);
  if Length(Parts) <> 3 then
    Exit;
  for I := 0 to 2 do
    if not TryStrToInt(Trim(Parts[I]), N[I]) then
      Exit;
  if Length(Trim(Parts[0])) <> 4 then
  begin
    if Length(Trim(Parts[2])) <> 4 then
      Exit;
    // only one of them can be the month
    if N[0] > 12 then
      DayFirst := True
    else if N[1] > 12 then
      DayFirst := False;
    if DayFirst then
      Result := Format('%d-%d-%d', [N[2], N[1], N[0]])
    else
      Result := Format('%d-%d-%d', [N[2], N[0], N[1]]);
    Exit(ReadBirthday(Result, False));
  end;
  if TryEncodeDate(N[0], N[1], N[2], Day) then
    Result := FormatDateTime('yyyy"-"mm"-"dd', Day);
end;

function FieldNamed(const Key: string): TEntryField;
begin
  Result := High(TEntryField);
  while (Result > efName) and (FieldKeys[Result] <> Key) do
    Dec(Result);
end;

function ShownValue(Field: TEntryField; const Value: string): string;
begin
  case Field of
    efCardNumber: Result := CardGrouped(Value);
    efExpiry: Result := ExpiryText(Value);
    else
      Result := Value;
  end;
end;

function KeptValue(Field: TEntryField; const Text: string): string;
var
  Year, Month: integer;
begin
  Result := Trim(Text);
  case Field of
    efCardNumber: Result := CardDigits(Text);
    efExpiry: if ReadExpiry(Result, Year, Month) then
        Result := Format('%.4d-%.2d', [Year, Month]);
    efBirthday: if ReadBirthday(Result, DayComesFirst) <> '' then
        Result := ReadBirthday(Result, DayComesFirst);
  end;
end;

function EarlierText(const Old: TOldValue): string;
var
  Field: TEntryField;
begin
  Field := FieldNamed(Old.Field);
  Result := FieldNames[Field];
  if not (Field in SecretFields) then
    Result := Result + ' ' + ShownValue(Field, Old.Value);
end;

function FullName(Entry: TVaultEntry): string;
begin
  Result := Trim(DelSpace1(Entry[efFirstName] + ' ' + Entry[efMiddleName] + ' ' + Entry[efLastName]));
end;

function KindDetail(Entry: TVaultEntry): string;
begin
  Result := '';
  case Entry.Kind of
    ekCard:
    begin
      if Entry[efCardNumber] <> '' then
        Result := CardMasked(Entry[efCardNumber]);
      if CardExpired(Entry[efExpiry], Now) then
        Result := TrimLeft(Result + '  expired ' + ExpiryText(Entry[efExpiry]))
      else if Entry[efExpiry] <> '' then
        Result := TrimLeft(Result + '  ' + ExpiryText(Entry[efExpiry]));
    end;
    ekPerson:
    begin
      Result := FullName(Entry);
      if (Result = '') or (Result = Entry.Title) then
        Result := Entry[efEmail];
      if Result = '' then
        Result := Entry[efCity];
    end;
  end;
end;

end.
