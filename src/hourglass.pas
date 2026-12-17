unit hourglass;

{$mode ObjFPC}{$H+}

// The time a one-time code has left, as sand that runs through a glass. It is
// turned over when the next code comes. HourglassView.kt draws the same one.

interface

uses
  Types, Graphics;

// Green at first, then amber, and red when little is left.
function SandColor(Rest, Period: double): TColor;
// In the middle of R. Moving has falling grains and turns over.
procedure DrawHourglass(C: TCanvas; const R: TRect; Rest, Period: double; Moving: boolean);
// The seconds in a round badge.
procedure DrawSeconds(C: TCanvas; const R: TRect; Rest, Period: double);

implementation

uses
  SysUtils, Math, ListStyle, InkDraw;

const
  Steps = 24;
  // one bulb goes from 0 at the neck to this at the cap; the glass is 2 high
  Bulb = 0.82;
  // of a bulb, when all the sand is in it
  Filled = 0.8;
  TurnTime = 0.7;

type
  TGlass = record
    C: TCanvas;
    X, Y, Size, Turn: double;
    // how much of a bulb is below each step, from 0 to 1
    Share: array[0..Steps] of double;
  end;

function HalfWidth(U: double): double;
begin
  Result := 0.05 + 0.47 * Power(Sin(Min(1, U * 1.2) * Pi / 2), 1.4);
end;

// A point of the glass on the canvas.
function At(const G: TGlass; X, Y: double): TPoint;
begin
  Result.X := Round(G.X + G.Size * (X * Cos(G.Turn) - Y * Sin(G.Turn)));
  Result.Y := Round(G.Y + G.Size * (X * Sin(G.Turn) + Y * Cos(G.Turn)));
end;

// Where a bulb is filled that far, counted from the neck.
function Level(const G: TGlass; AShare: double): double;
var
  I: integer;
begin
  for I := 1 to Steps do
    if G.Share[I] >= AShare then
      Exit((I - 1 + (AShare - G.Share[I - 1]) / (G.Share[I] - G.Share[I - 1])) / Steps);
  Result := 1;
end;

// A bulb between two levels; Side is -1 for the upper one. Bump raises the
// middle of the end that is nearer to the upper cap.
procedure Fill(const G: TGlass; Side, Low, High, Margin, Bump: double);
var
  P: array[0..2 * Steps + 2] of TPoint;
  I: integer;
  U, W: double;
begin
  if High - Low < 0.01 then
    Exit;
  for I := 0 to Steps do
  begin
    U := Low + (High - Low) * I / Steps;
    W := Max(0.02, HalfWidth(U) - Margin);
    P[I] := At(G, W, Side * U * Bulb);
    P[2 * Steps + 1 - I] := At(G, -W, Side * U * Bulb);
  end;
  // the upper end is the far one above and the near one below
  if Side < 0 then
  begin
    for I := 2 * Steps + 2 downto Steps + 2 do
      P[I] := P[I - 1];
    P[Steps + 1] := At(G, 0, Side * High * Bulb - Bump);
  end
  else
    P[2 * Steps + 2] := At(G, 0, Side * Low * Bulb - Bump);
  G.C.Polygon(P);
end;

function SandColor(Rest, Period: double): TColor;
const
  Green = TColor($4B9A3A);
  Amber = TColor($1478C8);
  Red = TColor($3A3AD2);
var
  Part: double;
begin
  Part := Rest / Period;
  if Part > 0.5 then
    Result := Green
  else if Part > 0.3 then
    Result := MixColor(Amber, Green, (Part - 0.3) / 0.2)
  else
    Result := MixColor(Red, Amber, EnsureRange((Part - 0.12) / 0.18, 0, 1));
end;

procedure DrawHourglass(C: TCanvas; const R: TRect; Rest, Period: double; Moving: boolean);
var
  G: TGlass;
  I: integer;
  Left, Down, Top, Phase, Empty: double;
  Sand, Frame: TColor;

  procedure Cap(Side: double);
  begin
    C.Polygon([At(G, -0.62, Side), At(G, 0.62, Side), At(G, 0.62, Side * 0.84), At(G, -0.62, Side * 0.84)]);
  end;

  procedure Grain(Y: double);
  begin
    C.Polygon([At(G, -0.035, Y - 0.05), At(G, 0.035, Y - 0.05), At(G, 0.035, Y + 0.05), At(G, -0.035, Y + 0.05)]);
  end;

begin
  G.C := C;
  G.X := (R.Left + R.Right) / 2;
  G.Y := (R.Top + R.Bottom) / 2;
  // it needs the room to turn
  G.Size := Min(R.Width / 1.9, R.Height / 2) - 1;
  G.Turn := 0;
  G.Share[0] := 0;
  for I := 1 to Steps do
    G.Share[I] := G.Share[I - 1] + HalfWidth((I - 0.5) / Steps);
  for I := 1 to Steps do
    G.Share[I] := G.Share[I] / G.Share[Steps];
  Sand := SandColor(Rest, Period);
  Frame := MixColor(Accent, clWindowText, IfThen(IsDark, 0.45, 0));
  C.AntialiasingMode := amOn;
  C.Pen.Style := psSolid;
  C.Pen.Width := 1;
  C.Brush.Style := bsSolid;

  Phase := Period - Rest;
  if Moving and (Phase < TurnTime) then
    G.Turn := Pi * (1 - Cos(Pi * Phase / TurnTime)) / 2;

  C.Pen.Color := MixColor(clWindow, clWindowText, 0.45);
  C.Brush.Color := MixColor(clWindow, clWindowText, 0.07);
  Fill(G, -1, 0, 1, 0, 0);
  Fill(G, 1, 0, 1, 0, 0);

  C.Pen.Color := Sand;
  C.Brush.Color := Sand;
  if G.Turn > 0 then
  begin
    // the lower bulb goes up, and its sand slides from the cap to the neck
    Empty := (1 - Filled) * (1 - G.Turn / Pi);
    Fill(G, 1, Level(G, Empty), Level(G, Empty + Filled), 0.07, 0);
  end
  else
  begin
    Left := EnsureRange(Rest / Period, 0, 1);
    Top := Level(G, Filled * Left);
    Down := Level(G, 1 - Filled * (1 - Left));
    // it sinks in the middle above, and piles up below
    Fill(G, -1, 0, Top, 0.07, -Min(0.14, Top * 0.3));
    Fill(G, 1, Down, 1, 0.07, Min(0.16, (1 - Down) * 0.8));
    if Left > 0.01 then
      if Moving then
        for I := 0 to 3 do
          Grain(Frac(Phase * 1.6 + I / 4) * Down * Bulb)
      else
        C.Line(At(G, 0, 0), At(G, 0, Down * Bulb));
  end;

  C.Pen.Color := Frame;
  C.Brush.Color := Frame;
  Cap(-1);
  Cap(1);
end;

procedure DrawSeconds(C: TCanvas; const R: TRect; Rest, Period: double);
var
  Text: string;
  Size: TSize;
begin
  Text := IntToStr(Ceil(Rest));
  C.AntialiasingMode := amOn;
  C.Pen.Style := psClear;
  C.Brush.Style := bsSolid;
  C.Brush.Color := SandColor(Rest, Period);
  C.RoundRect(R, R.Height, R.Height);
  C.Brush.Style := bsClear;
  C.Font.Color := clWhite;
  C.Font.Style := [fsBold];
  C.Font.Height := -R.Height * 5 div 8;
  Size := C.TextExtent(Text);
  C.TextOut((R.Left + R.Right - Size.cx) div 2, (R.Top + R.Bottom - Size.cy) div 2, Text);
end;

end.
