unit CborData;

{$mode ObjFPC}{$H+}

// The part of CBOR (RFC 8949) that security keys speak: whole numbers, byte
// strings, text, lists, maps, true and false. Every length is written out, as
// CTAP2 demands, and an item is passed around in its encoded form.

interface

uses
  Classes, SysUtils;

type
  ECbor = class(Exception);
  TCborItems = array of TBytes;

// Writing: each gives one item.
function CborNumber(Value: int64): TBytes;
function CborBytes(const Value: TBytes): TBytes;
function CborText(const Value: string): TBytes;
function CborFlag(Value: boolean): TBytes;
function CborList(const Items: array of TBytes): TBytes;
// A key, its value, the next key, and so on. A security key wants the keys in
// order: numbers from zero up, then the negative ones from -1 down, then text,
// shorter before longer.
function CborMap(const KeysAndValues: array of TBytes): TBytes;

// Reading: these raise ECbor when Item is something else, or more than one.
function CborAsNumber(const Item: TBytes): int64;
function CborAsBytes(const Item: TBytes): TBytes;
function CborAsText(const Item: TBytes): string;
function CborAsFlag(const Item: TBytes): boolean;
function CborAsList(const Item: TBytes): TCborItems;
// The value under a key of a map, nil when the map does not have it.
function CborValue(const Map, Key: TBytes): TBytes;
// The item that starts at At, where more may follow it.
function CborFirst(const Data: TBytes; At: integer = 0): TBytes;

implementation

const
  Number = 0;
  Negative = 1;
  ByteString = 2;
  Text = 3;
  List = 4;
  Map = 5;
  Tag = 6;
  Simple = 7;
  SimpleFalse = 20;
  SimpleTrue = 21;
  Deepest = 16;
  CutShort = 'The data from the security key is cut short.';
  Unexpected = 'The security key gave an answer Agneta did not expect. Take it out, put it in again and try once more.';

function Head(Major: byte; Argument: qword): TBytes;
var
  Size, I: integer;
begin
  if Argument < 24 then
    Exit(TBytes.Create(Major shl 5 or byte(Argument)));
  Size := 1;
  while (Size < 8) and (Argument shr (8 * Size) <> 0) do
    Size := Size * 2;
  SetLength(Result, 1 + Size);
  // 24 stands for one byte, 25 for two, 26 for four, 27 for eight
  Result[0] := Major shl 5 or (24 + BsrDWord(Size));
  for I := 1 to Size do
    Result[I] := byte(Argument shr (8 * (Size - I)));
end;

// The major type and its number at At, and At moves behind them.
procedure ReadHead(const Data: TBytes; var At: integer; out Major: byte; out Argument: qword);
var
  Short, Size, I: integer;
begin
  if (At < 0) or (At >= Length(Data)) then
    raise ECbor.Create(CutShort);
  Major := Data[At] shr 5;
  Short := Data[At] and 31;
  Inc(At);
  Argument := Short;
  if Short < 24 then
    Exit;
  if Short > 27 then
    raise ECbor.Create(Unexpected);
  Size := 1 shl (Short - 24);
  if Size > Length(Data) - At then
    raise ECbor.Create(CutShort);
  Argument := 0;
  for I := 1 to Size do
  begin
    Argument := Argument shl 8 or Data[At];
    Inc(At);
  end;
end;

// Where the item at At ends.
function Behind(const Data: TBytes; At: integer; Depth: integer = 0): integer;
var
  Major: byte;
  Argument: qword;
  Left: integer;
begin
  if Depth > Deepest then
    raise ECbor.Create(Unexpected);
  ReadHead(Data, At, Major, Argument);
  // every item inside takes a byte at least
  if (Major in [ByteString, Text, List, Map]) and (Argument > qword(Length(Data) - At)) then
    raise ECbor.Create(CutShort);
  case Major of
    ByteString, Text: Inc(At, integer(Argument));
    List, Map, Tag:
    begin
      Left := 1;
      if Major <> Tag then
        Left := integer(Argument) * (Major - List + 1);
      for Left := Left downto 1 do
        At := Behind(Data, At, Depth + 1);
    end;
  end;
  Result := At;
end;

// The number of an item of this kind that is all of Item, and where its
// contents start.
function Whole(const Item: TBytes; Kind: byte; out At: integer): qword;
var
  Major: byte;
begin
  At := 0;
  if (Length(Item) = 0) or (Behind(Item, 0) <> Length(Item)) then
    raise ECbor.Create(Unexpected);
  ReadHead(Item, At, Major, Result);
  if Major <> Kind then
    raise ECbor.Create(Unexpected);
end;

function CborNumber(Value: int64): TBytes;
begin
  if Value >= 0 then
    Result := Head(Number, qword(Value))
  else
    Result := Head(Negative, qword(-(Value + 1)));
end;

function CborBytes(const Value: TBytes): TBytes;
begin
  Result := Concat(Head(ByteString, Length(Value)), Value);
end;

function CborText(const Value: string): TBytes;
begin
  Result := Head(Text, Length(Value));
  SetLength(Result, Length(Result) + Length(Value));
  if Length(Value) > 0 then
    Move(Value[1], Result[Length(Result) - Length(Value)], Length(Value));
end;

function CborFlag(Value: boolean): TBytes;
begin
  Result := Head(Simple, SimpleFalse + Ord(Value));
end;

function CborList(const Items: array of TBytes): TBytes;
var
  Item: TBytes;
begin
  Result := Head(List, Length(Items));
  for Item in Items do
    Result := Concat(Result, Item);
end;

function CborMap(const KeysAndValues: array of TBytes): TBytes;
var
  Item: TBytes;
begin
  if Odd(Length(KeysAndValues)) then
    raise ECbor.Create('A key without its value.');
  Result := Head(Map, Length(KeysAndValues) div 2);
  for Item in KeysAndValues do
    Result := Concat(Result, Item);
end;

function CborAsNumber(const Item: TBytes): int64;
var
  At: integer;
  Argument: qword;
begin
  if (Length(Item) > 0) and (Item[0] shr 5 = Negative) then
    Argument := Whole(Item, Negative, At)
  else
    Argument := Whole(Item, Number, At);
  if Argument > qword(High(int64)) then
    raise ECbor.Create(Unexpected);
  Result := int64(Argument);
  if Item[0] shr 5 = Negative then
    Result := -1 - Result;
end;

function CborAsBytes(const Item: TBytes): TBytes;
var
  At: integer;
begin
  Whole(Item, ByteString, At);
  Result := Copy(Item, At, MaxInt);
end;

function CborAsText(const Item: TBytes): string;
var
  At: integer;
begin
  Whole(Item, Text, At);
  Result := '';
  SetLength(Result, Length(Item) - At);
  if Length(Result) > 0 then
    Move(Item[At], Result[1], Length(Result));
end;

function CborAsFlag(const Item: TBytes): boolean;
var
  At: integer;
  Argument: qword;
begin
  Argument := Whole(Item, Simple, At);
  if (Argument <> SimpleFalse) and (Argument <> SimpleTrue) then
    raise ECbor.Create(Unexpected);
  Result := Argument = SimpleTrue;
end;

function CborAsList(const Item: TBytes): TCborItems;
var
  At, Next, I: integer;
begin
  SetLength(Result, Whole(Item, List, At));
  for I := 0 to High(Result) do
  begin
    Next := Behind(Item, At);
    Result[I] := Copy(Item, At, Next - At);
    At := Next;
  end;
end;

function CborValue(const Map, Key: TBytes): TBytes;
var
  At, Value, Next: integer;
  Left: qword;
begin
  Result := nil;
  for Left := Whole(Map, CborData.Map, At) downto 1 do
  begin
    Value := Behind(Map, At);
    Next := Behind(Map, Value);
    if (Value - At = Length(Key)) and CompareMem(@Map[At], @Key[0], Length(Key)) then
      Exit(Copy(Map, Value, Next - Value));
    At := Next;
  end;
end;

function CborFirst(const Data: TBytes; At: integer): TBytes;
begin
  Result := Copy(Data, At, Behind(Data, At) - At);
end;

end.
