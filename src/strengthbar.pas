unit strengthbar;

{$mode ObjFPC}{$H+}

// The strength of a password as a colored bar, with the words for it.

interface

uses
  ExtCtrls, Graphics;

// Call from the box's OnPaint.
procedure DrawStrength(Box: TPaintBox; const Password: string);
// "Strong, 15 characters", or nothing for an empty password.
function StrengthText(const Password: string): string;
// Numbers and symbols stand out, and ADefault is for the letters.
function CharColor(const AChar: string; ADefault: TColor): TColor;

implementation

uses
  SysUtils, LazUTF8, CoreProcs;

procedure DrawStrength(Box: TPaintBox; const Password: string);
var
  Score: extended;
  W: integer;
begin
  with Box.Canvas do
  begin
    Pen.Style := psClear;
    Brush.Style := bsSolid;
    Brush.Color := clBtnShadow;
    FillRect(0, 0, Box.Width, Box.Height);
    if Password = '' then
      Exit;
    Score := CalculatePasswordStrength(Password);
    // the steps of the words: weak and below, fair, good and better
    if Score < 36 then
      Brush.Color := $3535D0
    else if Score < GoodBits then
      Brush.Color := $1E96E6
    else
      Brush.Color := $4B9A3A;
    W := Round(Box.Width * Score / 100);
    if W < Box.Height then
      W := Box.Height;
    FillRect(0, 0, W, Box.Height);
  end;
end;

function StrengthText(const Password: string): string;
begin
  Result := '';
  if Password <> '' then
    Result := Format('%s, %d characters', [PasswordStrengthLabel(CalculatePasswordStrength(Password)), UTF8Length(Password)]);
end;

function CharColor(const AChar: string; ADefault: TColor): TColor;
begin
  Result := ADefault;
  if Length(AChar) <> 1 then
    Exit;
  if AChar[1] in ['0'..'9'] then
    Result := RGBToColor(46, 160, 90)
  else if not (AChar[1] in ['A'..'Z', 'a'..'z']) then
    Result := RGBToColor(80, 130, 255);
end;

end.
