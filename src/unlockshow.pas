unit UnlockShow;

// Rows of scrambled bits, and a key that puts them in order as it passes,
// while the vault is being opened. UnlockView.kt draws the same one.

{$mode objfpc}{$H+}

interface

uses
  Classes, Controls, ExtCtrls, Graphics;

type
  TUnlockShow = class(TCustomControl)
  private
    FTimer: TTimer;
    FStart: QWord;
    FBits: array of boolean;
    FColumns: integer;
    procedure Tick(Sender: TObject);
    procedure DrawKey(X, Y, Row: integer);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Start;
    procedure Stop;
  end;

implementation

uses
  SysUtils, Math, InkDraw, ListStyle;

const
  Rows = 4;
  Pass = 1600;   // ms for the key to cross

function Digit(One: boolean): string;
begin
  if One then
    Result := '1'
  else
    Result := '0';
end;

constructor TUnlockShow.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 33;
  FTimer.OnTimer := @Tick;
end;

procedure TUnlockShow.Start;
begin
  FStart := GetTickCount64;
  FColumns := 0;
  FTimer.Enabled := True;
  Show;
  Invalidate;
end;

procedure TUnlockShow.Stop;
begin
  FTimer.Enabled := False;
  Hide;
end;

procedure TUnlockShow.Tick(Sender: TObject);
begin
  Invalidate;
end;

procedure TUnlockShow.Paint;
var
  Row, Cell, Count, Edge, KeyLength, KeyX, R, C, X, Y: integer;
  Phase: double;
  Back, Ink: TColor;
begin
  Back := GetRGBColorResolvingParent;
  Ink := ColorToRGB(clWindowText);
  Canvas.Brush.Color := Back;
  Canvas.FillRect(ClientRect);
  Row := Max(8, (Height - 8) div Rows);
  Canvas.Font.Name := {$IFDEF WINDOWS}'Consolas'{$ELSE}'Monospace'{$ENDIF};
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Height := -Round(Row * 0.8);
  Cell := Round(Canvas.TextWidth('0') * 1.35);
  Count := Max(1, Width div Cell);
  if Count <> FColumns then
  begin
    FColumns := Count;
    SetLength(FBits, Rows * Count);
    for R := 0 to High(FBits) do
      FBits[R] := Random(2) = 1;
  end;
  Edge := (Width - Count * Cell) div 2;
  // the key starts a little way in, so it shows at once
  Phase := ((GetTickCount64 - FStart + Pass * 3 div 10) mod Pass) / Pass;
  KeyLength := Round(Row * 3.4);
  KeyX := Round(-KeyLength + (Width + 2 * KeyLength) * Phase);
  Canvas.Brush.Style := bsClear;
  for R := 0 to Rows - 1 do
    for C := 0 to Count - 1 do
    begin
      X := Edge + C * Cell + Cell div 2;
      Y := 4 + R * Row;
      // the key's own place stays clear
      if (R in [1, 2]) and (X > KeyX - KeyLength - Cell div 2) and (X < KeyX + Cell div 2) then
        Continue;
      if X < KeyX - KeyLength then
      begin
        // in order: a quiet pattern in the wren's color
        Canvas.Font.Color := Accent;
        Canvas.TextOut(X - Canvas.TextWidth('0') div 2, Y, Digit((R + C) mod 3 = 0));
      end
      else
      begin
        if Random(100) < 18 then
          FBits[R * Count + C] := not FBits[R * Count + C];
        Canvas.Font.Color := MixColor(Back, Ink, (90 + 50 * ((R * 7 + C * 3) mod 5) / 4) / 255);
        Canvas.TextOut(X - Canvas.TextWidth('0') div 2, Y, Digit(FBits[R * Count + C]));
      end;
    end;
  DrawKey(KeyX, 4 + 2 * Row, Row);
end;

// Lying down, the bow behind and the bit in front, at X the tip.
procedure TUnlockShow.DrawKey(X, Y, Row: integer);
var
  Bow, Shaft, Thick: integer;
begin
  Bow := Round(Row * 0.62);
  Shaft := Round(Row * 2.1);
  Thick := Max(2, Round(Row * 0.2));
  Canvas.Pen.Color := Accent;
  Canvas.Pen.Width := Thick;
  Canvas.Pen.EndCap := pecRound;
  Canvas.Brush.Style := bsClear;
  Canvas.Ellipse(X - Shaft - 2 * Bow + Thick div 2, Y - Bow + Thick div 2, X - Shaft - Thick div 2, Y + Bow - Thick div 2);
  Canvas.Line(X - Shaft, Y, X, Y);
  Canvas.Line(X - Thick, Y, X - Thick, Y + Round(Row * 0.7));
  Canvas.Line(X - Round(Row * 0.65), Y, X - Round(Row * 0.65), Y + Round(Row * 0.5));
end;

end.
