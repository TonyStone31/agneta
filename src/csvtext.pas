unit CsvText;

{$mode ObjFPC}{$H+}

// Reads CSV text with quoted fields that span lines. Every field keeps its
// exact text, line breaks included, and a check tells whether the fields
// account for every character of the source.

interface

uses
  Classes, SysUtils;

type
  TCsvField = record
    Text: string;
    Raw: string;      // as it stood in the source, quotes included
    Quoted: boolean;
  end;

  TCsvRow = record
    Line: integer;    // where the row starts, counted from 1
    Fields: array of TCsvField;
  end;

  TCsvRows = array of TCsvRow;

  ECsvError = class(Exception);

// Raises ECsvError when the text ends inside a quoted field.
function ParseCsv(const Source: string): TCsvRows;
// False when a field was quoted in a way that can be read more than one way.
function FieldIsClear(const Field: TCsvField): boolean;
function QuoteCsv(const Text: string): string;
// The text as UTF-8 without a byte order mark; other 8-bit text is taken as
// Windows-1252.
function CsvToUtf8(const Source: string): string;

implementation

uses
  LazUTF8, LConvEncoding;

function ParseCsv(const Source: string): TCsvRows;
var
  P, Start, Line, RowCount: integer;
  Row: TCsvRow;
  Field: TCsvField;
  InQuotes: boolean;

  procedure EndField;
  begin
    Field.Raw := Copy(Source, Start, P - Start);
    SetLength(Row.Fields, Length(Row.Fields) + 1);
    Row.Fields[High(Row.Fields)] := Field;
    Field.Text := '';
    Field.Quoted := False;
    Start := P + 1;
  end;

  procedure EndRow;
  begin
    // an empty line is no row
    if (Length(Row.Fields) > 1) or (Row.Fields[0].Raw <> '') then
    begin
      if RowCount = Length(Result) then
        SetLength(Result, RowCount * 2 + 64);
      Result[RowCount] := Row;
      Inc(RowCount);
    end;
    Row.Fields := nil;
  end;

begin
  Result := nil;
  RowCount := 0;
  Line := 1;
  Row := Default(TCsvRow);
  Row.Line := 1;
  Field := Default(TCsvField);
  InQuotes := False;
  P := 1;
  Start := 1;
  while P <= Length(Source) do
  begin
    if Source[P] = #10 then
      Inc(Line);
    if InQuotes then
    begin
      if Source[P] <> '"' then
        Field.Text := Field.Text + Source[P]
      else if (P < Length(Source)) and (Source[P + 1] = '"') then
      begin
        Field.Text := Field.Text + '"';
        Inc(P);
      end
      else
        InQuotes := False;
    end
    else
      case Source[P] of
        '"':
          if P = Start then
          begin
            InQuotes := True;
            Field.Quoted := True;
          end
          else
            Field.Text := Field.Text + '"';
        ',':
          EndField;
        #13, #10:
        begin
          EndField;
          EndRow;
          if (Source[P] = #13) and (P < Length(Source)) and (Source[P + 1] = #10) then
          begin
            Inc(P);
            Inc(Line);
          end;
          Start := P + 1;
          Row.Line := Line;
        end;
        else
          Field.Text := Field.Text + Source[P];
      end;
    Inc(P);
  end;
  if InQuotes then
    raise ECsvError.CreateFmt('The file ends inside a quoted field of the row on line %d. It may be cut short.', [Row.Line]);
  if (Start <= Length(Source)) or (Length(Row.Fields) > 0) then
  begin
    EndField;
    EndRow;
  end;
  SetLength(Result, RowCount);
end;

function FieldIsClear(const Field: TCsvField): boolean;
begin
  if Field.Quoted then
    Result := Field.Raw = QuoteCsv(Field.Text)
  else
    Result := (Field.Raw = Field.Text) and (Pos('"', Field.Text) = 0);
end;

function QuoteCsv(const Text: string): string;
begin
  Result := AnsiQuotedStr(Text, '"');
end;

function CsvToUtf8(const Source: string): string;
begin
  Result := Source;
  if Copy(Result, 1, 3) = #$EF#$BB#$BF then
    Delete(Result, 1, 3)
  else if (Copy(Result, 1, 2) = #$FF#$FE) or (Copy(Result, 1, 2) = #$FE#$FF) then
    raise ECsvError.Create('The file is UTF-16 text. Save it as UTF-8 and import it again.');
  if FindInvalidUTF8Codepoint(PChar(Result), Length(Result)) >= 0 then
    Result := CP1252ToUTF8(Result);
end;

end.
