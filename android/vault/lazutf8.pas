unit LazUTF8;

{$mode ObjFPC}{$H+}

// The one function of Lazarus' unit that the import asks for; the library for
// the phone is built without Lazarus.

interface

// Where the first byte is that is no UTF-8, counted from 0, or -1.
function FindInvalidUTF8Codepoint(P: PChar; Count: SizeInt): SizeInt;

implementation

function FindInvalidUTF8Codepoint(P: PChar; Count: SizeInt): SizeInt;
var
  I, More: integer;
  Code: longword;
begin
  Result := 0;
  while Result < Count do
  begin
    case Ord(P[Result]) of
      $00..$7F: More := 0;
      $C2..$DF: More := 1;
      $E0..$EF: More := 2;
      $F0..$F4: More := 3;
      else
        Exit;
    end;
    if Result + More >= Count then
      Exit;
    Code := Ord(P[Result]) and ($FF shr (More + 1));
    for I := 1 to More do
    begin
      if Ord(P[Result + I]) and $C0 <> $80 then
        Exit;
      Code := Code shl 6 or (Ord(P[Result + I]) and $3F);
    end;
    // written longer than needed, half of a pair, or beyond the last one
    if ((More = 2) and ((Code < $800) or ((Code >= $D800) and (Code <= $DFFF)))) or ((More = 3) and ((Code < $10000) or (Code > $10FFFF))) then
      Exit;
    Inc(Result, More + 1);
  end;
  Result := -1;
end;

end.
