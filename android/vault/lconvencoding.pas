unit LConvEncoding;

{$mode ObjFPC}{$H+}

// The one function of Lazarus' unit that the import asks for; the library for
// the phone is built without Lazarus.

interface

function CP1252ToUTF8(const S: string): string;

implementation

function CP1252ToUTF8(const S: string): string;
const
  // where Windows differs from Latin-1
  Special: array[#$80..#$9F] of word = ($20AC, $81, $201A, $0192, $201E, $2026, $2020, $2021, $02C6, $2030, $0160, $2039, $0152, $8D, $017D, $8F,
    $90, $2018, $2019, $201C, $201D, $2022, $2013, $2014, $02DC, $2122, $0161, $203A, $0153, $9D, $017E, $0178);
var
  C: char;
  Code: word;
begin
  Result := '';
  for C in S do
  begin
    if C in [#$80..#$9F] then
      Code := Special[C]
    else
      Code := Ord(C);
    if Code < $80 then
      Result := Result + C
    else if Code < $800 then
      Result := Result + Chr($C0 or (Code shr 6)) + Chr($80 or (Code and $3F))
    else
      Result := Result + Chr($E0 or (Code shr 12)) + Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F));
  end;
end;

end.
