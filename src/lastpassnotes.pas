unit LastPassNotes;

{$mode ObjFPC}{$H+}

// LastPass exports its payment cards and addresses as secure notes with a line
// for each field. This makes cards and people of them again.

interface

uses
  Classes, VaultStore;

// The kind of entry a note is meant to be, or ekNote when it is just a note.
function KindOfNote(const Text: string): TEntryKind;

// A new entry with all that is in the note, owned by the caller, or nil when
// it is just a note. The note itself stays as it is. What has no field of its
// own is in the notes of the new entry, line by line.
function EntryFromNote(Note: TVaultEntry): TVaultEntry;

// The other way round: the text of the note that says the same as a card or a
// person. EntryFromNote makes the same entry of it again.
function NoteFromEntry(Entry: TVaultEntry): string;

// How many notes of the vault are meant to be a card or a person. With Names,
// their names too.
function NotesToTurn(Vault: TVault; Names: TStrings = nil): integer;
// Adds the card or person for each of them, and the note goes to the trash.
// The caller saves.
function TurnNotes(Vault: TVault): integer;

implementation

uses
  SysUtils, StrUtils, VaultCrypt, fpjson, jsonparser;

const
  TypeKey = 'NoteType:';
  NotesKey = 'Notes';

type
  TNoteLine = record
    Key, Value: string;
  end;
  TNoteLines = array of TNoteLine;

  TKnown = record
    Key: string;
    Field: TEntryField;
  end;

const
  CardKeys: array[0..4] of TKnown = ((Key: 'Name on Card'; Field: efHolder), (Key: 'Number'; Field: efCardNumber), (Key: 'Security Code'; Field: efCardCode),
    (Key: 'Expiration Date'; Field: efExpiry),
    // not one of LastPass's, only of NoteFromEntry
    (Key: 'PIN'; Field: efPin));
  PersonKeys: array[0..15] of TKnown = ((Key: 'First Name'; Field: efFirstName), (Key: 'Middle Name'; Field: efMiddleName), (Key: 'Last Name'; Field: efLastName),
    (Key: 'Company'; Field: efCompany), (Key: 'Birthday'; Field: efBirthday), (Key: 'Email Address'; Field: efEmail), (Key: 'Phone'; Field: efPhone),
    (Key: 'Mobile Phone'; Field: efPhone), (Key: 'Evening Phone'; Field: efPhone), (Key: 'Address 1'; Field: efStreet), (Key: 'Address 2'; Field: efStreet2),
    (Key: 'City / Town'; Field: efCity), (Key: 'State'; Field: efRegion), (Key: 'Zip / Postal Code'; Field: efPostCode), (Key: 'Country'; Field: efCountry),
    (Key: 'Email'; Field: efEmail));
  // the other lines these notes have
  OtherKeys: array[0..9] of string = ('Language', 'Type', 'Start Date', 'Title', 'Username', 'Gender', 'Address 3', 'County', 'Timezone', 'Fax');
  MonthNames: array[1..12] of string = ('January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December');

function KindOfNote(const Text: string): TEntryKind;
var
  First: string;
begin
  Result := ekNote;
  First := TrimLeft(Text);
  if not StartsText(TypeKey, First) then
    Exit;
  case LowerCase(Trim(ExtractDelimited(1, Copy(First, Length(TypeKey) + 1), [#10, #13]))) of
    'credit card': Result := ekCard;
    'address': Result := ekPerson;
  end;
end;

function IsKey(const Key: string; Kind: TEntryKind): boolean;
var
  K: TKnown;
begin
  Result := AnsiMatchText(Key, OtherKeys) or SameText(Key, NotesKey);
  if Kind = ekCard then
  begin
    for K in CardKeys do
      Result := Result or SameText(K.Key, Key);
  end
  else
    for K in PersonKeys do
      Result := Result or SameText(K.Key, Key);
end;

// Everything from "Notes:" on is the user's own text, whatever it looks like.
// A line without a name goes on with the one before.
function ReadLines(const Text: string; Kind: TEntryKind; out Notes: string): TNoteLines;
var
  Rest, Line, Key: string;
  P, Colon: integer;
begin
  Result := nil;
  Notes := '';
  Rest := TrimLeft(StringReplace(Text, #13#10, #10, [rfReplaceAll]));
  P := Pos(#10, Rest);
  if P = 0 then
    Exit;
  Delete(Rest, 1, P);
  while Rest <> '' do
  begin
    P := Pos(#10, Rest);
    if P = 0 then
      P := Length(Rest) + 1;
    Line := Copy(Rest, 1, P - 1);
    Colon := Pos(':', Line);
    Key := Trim(Copy(Line, 1, Colon - 1));
    if (Colon > 0) and SameText(Key, NotesKey) then
    begin
      Notes := Copy(Rest, Colon + 1);
      Exit;
    end;
    if (Colon > 0) and IsKey(Key, Kind) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)].Key := Key;
      Result[High(Result)].Value := Copy(Line, Colon + 1);
    end
    else if (Colon = 0) and (Result <> nil) and (Trim(Line) <> '') then
      Result[High(Result)].Value := Result[High(Result)].Value + #10 + Line
    else if Trim(Line) <> '' then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)].Value := Line;
    end;
    Delete(Rest, 1, P);
  end;
end;

function MonthNumber(const Name: string): integer;
begin
  Result := IndexText(Trim(Name), MonthNames) + 1;
end;

// "January,2031", or with a day between them. '' when a part is missing.
function ReadDate(const Value: string; WithDay: boolean): string;
var
  Parts: TStringArray;
  Month, Year, Day: integer;
begin
  Result := '';
  Parts := Value.Split([',']);
  if Length(Parts) <> 2 + Ord(WithDay) then
    Exit;
  Month := MonthNumber(Parts[0]);
  if (Month = 0) or not TryStrToInt(Trim(Parts[High(Parts)]), Year) or (Year < 1000) or (Year > 9999) then
    Exit;
  Result := Format('%.4d-%.2d', [Year, Month]);
  if not WithDay then
    Exit;
  if TryStrToInt(Trim(Parts[1]), Day) and (Day >= 1) and (Day <= MonthDays[IsLeapYear(Year), Month]) then
    Result := Result + Format('-%.2d', [Day])
  else
    Result := '';
end;

// Phones are written as {"num":"13055550100","ext":"","cc3l":"USA"}, with the
// digits of the country in front. Extension is what has no place in the field.
// False for anything else; an empty one has no number.
function ReadPhone(const Value: string; out Number, Extension: string): boolean;
var
  Data: TJSONData;
  I: integer;
begin
  Result := False;
  Number := '';
  Extension := '';
  if not StartsStr('{', Trim(Value)) then
    Exit;
  Data := nil;
  try
    try
      Data := GetJSON(Trim(Value));
      if not (Data is TJSONObject) then
        Exit;
      for I := 0 to Data.Count - 1 do
        if TJSONObject(Data).Names[I] = 'num' then
          Number := Trim(Data.Items[I].AsString)
        else if TJSONObject(Data).Names[I] = 'ext' then
          Extension := Trim(Data.Items[I].AsString)
        else if TJSONObject(Data).Names[I] <> 'cc3l' then
          Exit;
      if (Number <> '') and (Number[1] in ['0'..'9']) and (Trim(TJSONObject(Data).Get('cc3l', '')) <> '') then
        Number := '+' + Number;
      Result := True;
    except
      on Exception do
        Result := False;
    end;
  finally
    Data.Free;
  end;
end;

// The value as the field wants it, or '' when that is not the same thing any more.
function ForField(Field: TEntryField; const Value: string): string;
var
  Extension: string;
  C: char;
begin
  Result := Trim(Value);
  if Pos(#10, Result) > 0 then
    Exit('');
  case Field of
    efCardNumber, efCardCode:
    begin
      Result := DelChars(DelChars(Result, ' '), '-');
      for C in Result do
        if not (C in ['0'..'9']) then
          Exit('');
    end;
    efExpiry: Result := ReadDate(Result, False);
    efBirthday: Result := ReadDate(Result, True);
    efPhone: if StartsStr('{', Result) and (not ReadPhone(Value, Result, Extension) or (Extension <> '')) then
        Result := '';
  end;
end;

// As LastPass writes a date, with or without a day.
function DateText(const Stored: string): string;
var
  Parts: TStringArray;
  Month: integer;
begin
  Result := Stored;
  Parts := Stored.Split(['-']);
  if (Length(Parts) < 2) or not TryStrToInt(Parts[1], Month) or (Month < 1) or (Month > 12) then
    Exit;
  Result := MonthNames[Month] + ',';
  if Length(Parts) > 2 then
    Result := Result + Parts[2] + ',';
  Result := Result + Parts[0];
end;

function NoteFromEntry(Entry: TVaultEntry): string;

  procedure Write(const Title: string; const Keys: array of TKnown);
  var
    K: TKnown;
    Value: string;
    Done: set of TEntryField;
  begin
    Result := TypeKey + Title + #10;
    Done := [];
    for K in Keys do
      if not (K.Field in Done) and (Entry[K.Field] <> '') then
      begin
        Value := Entry[K.Field];
        if K.Field in [efExpiry, efBirthday] then
          Value := DateText(Value);
        Result := Result + K.Key + ':' + Value + #10;
        Include(Done, K.Field);
      end;
    Result := Result + NotesKey + ':' + Entry[efNotes];
  end;

begin
  case Entry.Kind of
    ekCard: Write('Credit Card', CardKeys);
    ekPerson: Write('Address', PersonKeys);
    else
      Result := Entry[efNotes];
  end;
end;

function EntryFromNote(Note: TVaultEntry): TVaultEntry;
var
  Kind: TEntryKind;
  Lines: TNoteLines;
  Line: TNoteLine;
  Own, Left, Value, Number, Extension: string;
  Made: TVaultEntry;

  function Take(const Keys: array of TKnown): boolean;
  var
    K: TKnown;
  begin
    for K in Keys do
      if SameText(K.Key, Line.Key) then
      begin
        Value := ForField(K.Field, Line.Value);
        // of several phones the first gets the field
        Result := (Value <> '') and (Made[K.Field] = '');
        if Result then
          Made.Fill(K.Field, Value);
        Exit;
      end;
    Result := False;
  end;

  procedure Keep(const Key, Text: string);
  begin
    if Key = '' then
      Left := Left + Text + #10
    else
      Left := Left + Key + ': ' + Text + #10;
  end;

begin
  Kind := KindOfNote(Note[efNotes]);
  if Kind = ekNote then
    Exit(nil);
  Made := TVaultEntry.Create;
  Value := Made.ID;
  // its folder, attachments, earlier values and whatever else it has
  Made.CopyFrom(Note);
  Made.ID := Value;
  Made.Kind := Kind;
  Made.Deleted := '';
  Left := '';
  Lines := ReadLines(Note[efNotes], Kind, Own);
  for Line in Lines do
  begin
    // only commas are a date nobody entered
    if Trim(DelChars(Line.Value, ',')) = '' then
      Continue;
    if ((Kind = ekCard) and Take(CardKeys)) or ((Kind = ekPerson) and Take(PersonKeys)) then
      Continue;
    if ReadPhone(Line.Value, Number, Extension) then
    begin
      if Extension <> '' then
        Number := Trim(Number + ' ext. ' + Extension);
      if Number <> '' then
        Keep(Line.Key, Number);
      Continue;
    end;
    Keep(Line.Key, Trim(Line.Value));
  end;
  Own := TrimRight(Own);
  if (Left <> '') and (Trim(Own) <> '') then
    Left := Left + #10;
  Made.Fill(efNotes, TrimRight(Left + Own));
  Made.Touch('');
  Result := Made;
end;

function IsToTurn(Entry: TVaultEntry): boolean;
begin
  Result := (Entry.Kind = ekNote) and (Entry.Deleted = '') and (KindOfNote(Entry[efNotes]) <> ekNote);
end;

function NotesToTurn(Vault: TVault; Names: TStrings): integer;
var
  Entry: TVaultEntry;
begin
  Result := 0;
  for Entry in Vault.Entries do
    if IsToTurn(Entry) then
    begin
      Inc(Result);
      if Names <> nil then
        Names.Add(Entry[efName]);
    end;
end;

function TurnNotes(Vault: TVault): integer;
var
  I: integer;
  Note: TVaultEntry;
begin
  Result := 0;
  // those added meanwhile are no notes
  for I := 0 to Vault.Entries.Count - 1 do
  begin
    Note := Vault.Entries[I];
    if not IsToTurn(Note) then
      Continue;
    Vault.Add(EntryFromNote(Note));
    Vault.MoveToTrash(Note);
    Inc(Result);
  end;
end;

end.
