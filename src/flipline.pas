unit FlipLine;

// One line of text turning into another: the letters flip to dots in a wave
// from the left, then the new ones flip in the same way. The status bar uses
// it when it takes turns with its messages; the phone's MainActivity.kt does
// the same.

{$mode objfpc}{$H+}

interface

// Part runs from 0 (all of From) to 1 (all of Into).
function FlipText(const From, Into: string; Part: double): string;

implementation

const
  Flap = widechar($00B7);   // a middle dot

function Wave(const Text: unicodestring; Part: double; Shown: boolean): unicodestring;
var
  I, N: integer;
  Turned: boolean;
begin
  Result := Text;
  N := Length(Text);
  for I := 1 to N do
  begin
    // a letter turns once the wave has passed it
    Turned := Part * (N + 3) > I;
    if (Text[I] <> ' ') and (Turned <> Shown) then
      Result[I] := Flap;
  end;
end;

function FlipText(const From, Into: string; Part: double): string;
begin
  if Part <= 0 then
    Exit(From);
  if Part >= 1 then
    Exit(Into);
  if Part < 0.5 then
    Result := UTF8Encode(Wave(UTF8Decode(From), Part * 2, False))
  else
    Result := UTF8Encode(Wave(UTF8Decode(Into), (Part - 0.5) * 2, True));
end;

end.
