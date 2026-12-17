unit codescan;

{$mode ObjFPC}{$H+}

// QR codes on the screen or in a picture.

interface

uses
  SysUtils, Types, Graphics;

// Looks at all of it when Area is empty.
function CodesOnScreen(const Area: TRect): TStringArray;
function CodesInPicture(Picture: TCustomBitmap; const Area: TRect): TStringArray;
// Empty when it is no picture.
function CodesInFile(const FileName: string): TStringArray;

implementation

uses
  LCLIntf, LCLType, IntfGraphics, qrread;

function CodesInPicture(Picture: TCustomBitmap; const Area: TRect): TStringArray;
var
  Part: TRect;
  Img: TLazIntfImage;
  Gray: TBytes;
  P: pbyte;
  X, Y, Step, At: integer;
begin
  Result := nil;
  Img := Picture.CreateIntfImage;
  try
    Part := Rect(0, 0, Img.Width, Img.Height);
    if not Area.IsEmpty then
      Part.Intersect(Area);
    if Part.IsEmpty then
      Exit;
    Gray := nil;
    SetLength(Gray, Part.Width * Part.Height);
    Step := Img.DataDescription.BitsPerPixel div 8;
    At := 0;
    for Y := Part.Top to Part.Bottom - 1 do
    begin
      P := pbyte(Img.GetDataLineStart(Y)) + Part.Left * Step;
      for X := Part.Left to Part.Right - 1 do
      begin
        // the order of the colors does not matter for this
        if Step >= 3 then
        begin
          Gray[At] := (P[0] + P[1] + P[2]) div 3;
          Inc(P, Step);
        end
        else
          Gray[At] := (Img.Colors[X, Y].Red + Img.Colors[X, Y].Green + Img.Colors[X, Y].Blue) div 3 shr 8;
        Inc(At);
      end;
    end;
    Result := ReadQRCodes(Gray, Part.Width, Part.Height);
  finally
    Img.Free;
  end;
end;

function CodesOnScreen(const Area: TRect): TStringArray;
var
  Shot: TBitmap;
  DC: HDC;
begin
  Shot := TBitmap.Create;
  DC := GetDC(0);
  try
    Shot.LoadFromDevice(DC);
    Result := CodesInPicture(Shot, Area);
  finally
    ReleaseDC(0, DC);
    Shot.Free;
  end;
end;

function CodesInFile(const FileName: string): TStringArray;
var
  Picture: TPicture;
  Plain: TBitmap;
begin
  Result := nil;
  Picture := TPicture.Create;
  Plain := TBitmap.Create;
  try
    try
      Picture.LoadFromFile(FileName);
    except
      on E: Exception do
        Exit;
    end;
    // what can be seen through is white
    Plain.SetSize(Picture.Width, Picture.Height);
    Plain.Canvas.Brush.Color := clWhite;
    Plain.Canvas.FillRect(0, 0, Plain.Width, Plain.Height);
    Plain.Canvas.Draw(0, 0, Picture.Graphic);
    Result := CodesInPicture(Plain, TRect.Empty);
  finally
    Plain.Free;
    Picture.Free;
  end;
end;

end.
