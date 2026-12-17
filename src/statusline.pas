unit StatusLine;

{$mode ObjFPC}{$H+}

// What the status bar shows: the phone on the left, with a dot for how it is,
// and the vault on the right. When the bar is too narrow for both they take
// turns, and one flips into the other.

interface

uses
  Classes, Graphics, ComCtrls, ExtCtrls;

const
  // the dot
  DotNone = clNone;
  DotHere = TColor($4F9A3A);     // green
  DotBusy = TColor($D08A2E);     // blue
  DotAway = TColor($9A9A9A);     // gray
  DotOff = TColor($3A3AD2);      // red

type

  { TStatusLine }

  TStatusLine = class(TComponent)
  private
    FBar: TStatusBar;
    FDot: TColor;
    FPhone, FVault: string;
    FTurns: boolean;           // too narrow for both, so they take turns
    FTurn: integer;            // 0 the phone, 1 the vault, while they take turns
    FTurnSince: QWord;
    FFlipStart: QWord;         // 0 when nothing flips
    FFlipFrom: string;
    FFlipTimer: TTimer;
    function Part(Index: integer): string;
    procedure BarResize(Sender: TObject);
    procedure DrawPanel(StatusBar: TStatusBar; Panel: TStatusPanel; const Rect: TRect);
    procedure FlipTick(Sender: TObject);
  public
    // Draws all of the bar from now on.
    constructor Create(ABar: TStatusBar); reintroduce;
    // Called about every second, which the turns go by.
    procedure Update(Dot: TColor; const OnPhone, OnVault: string);
  end;

implementation

uses
  SysUtils, FlipLine;

const
  TurnTime = 4000;   // ms each message stays when they take turns
  FlipTime = 700;    // ms for the flip from one to the other

constructor TStatusLine.Create(ABar: TStatusBar);
begin
  inherited Create(ABar);
  FBar := ABar;
  FDot := DotNone;
  FBar.SimplePanel := False;
  FBar.Panels.Add.Style := psOwnerDraw;
  FBar.OnDrawPanel := @DrawPanel;
  FBar.OnResize := @BarResize;
  BarResize(nil);
  FFlipTimer := TTimer.Create(Self);
  FFlipTimer.Enabled := False;
  FFlipTimer.Interval := 30;
  FFlipTimer.OnTimer := @FlipTick;
end;

procedure TStatusLine.BarResize(Sender: TObject);
begin
  if FBar.Panels.Count > 0 then
    FBar.Panels[0].Width := FBar.ClientWidth;
end;

function TStatusLine.Part(Index: integer): string;
begin
  if Index = 0 then
    Result := FPhone
  else
    Result := FVault;
end;

procedure TStatusLine.Update(Dot: TColor; const OnPhone, OnVault: string);
begin
  if FTurns and (FFlipStart = 0) and (GetTickCount64 - FTurnSince >= TurnTime) then
  begin
    FFlipFrom := Part(FTurn);
    FTurn := 1 - FTurn;
    FTurnSince := GetTickCount64;
    FFlipStart := FTurnSince;
    FFlipTimer.Enabled := True;
  end;
  if (Dot = FDot) and (OnPhone = FPhone) and (OnVault = FVault) then
    Exit;
  FDot := Dot;
  FPhone := OnPhone;
  FVault := OnVault;
  if OnPhone = '' then
    FBar.Hint := OnVault + LineEnding + 'Click for the log'
  else
    FBar.Hint := OnPhone + LineEnding + OnVault + LineEnding + 'Click for the log';
  FBar.Invalidate;
end;

procedure TStatusLine.FlipTick(Sender: TObject);
begin
  if GetTickCount64 - FFlipStart >= FlipTime then
  begin
    FFlipStart := 0;
    FFlipTimer.Enabled := False;
  end;
  FBar.Invalidate;
end;

procedure TStatusLine.DrawPanel(StatusBar: TStatusBar; Panel: TStatusPanel; const Rect: TRect);
var
  C: TCanvas;
  X, Y, D, Gap, Edge: integer;
  Shown: string;
  Progress: double;
  WithDot: boolean;

  procedure DrawDot;
  begin
    C.Brush.Color := FDot;
    C.Pen.Color := FDot;
    C.Ellipse(X, (Rect.Top + Rect.Bottom - D) div 2, X + D, (Rect.Top + Rect.Bottom + D) div 2);
  end;

begin
  C := FBar.Canvas;
  C.Brush.Color := FBar.GetRGBColorResolvingParent;
  C.FillRect(Rect);
  C.Font := FBar.Font;
  C.Font.Color := clGrayText;
  C.Font.Height := -FBar.Scale96ToForm(12);
  Edge := FBar.Scale96ToForm(8);
  Y := (Rect.Top + Rect.Bottom - C.TextHeight('Hg')) div 2;
  X := Rect.Left + Edge;
  D := FBar.Scale96ToForm(8);
  Gap := FBar.Scale96ToForm(6);
  FTurns := (FPhone <> '') and (D + Gap + C.TextWidth(FPhone) + FBar.Scale96ToForm(16) + C.TextWidth(FVault) > Rect.Right - Edge - X);
  if not FTurns then
  begin
    FTurn := 0;
    FFlipStart := 0;
    if FPhone <> '' then
    begin
      if FDot <> DotNone then
      begin
        DrawDot;
        Inc(X, D + Gap);
      end;
      C.Brush.Style := bsClear;
      C.TextOut(X, Y, FPhone);
    end;
    C.Brush.Style := bsClear;
    C.TextOut(Rect.Right - Edge - C.TextWidth(FVault), Y, FVault);
    Exit;
  end;
  // one at a time, on the left
  Shown := Part(FTurn);
  WithDot := FTurn = 0;
  if FFlipStart > 0 then
  begin
    Progress := (GetTickCount64 - FFlipStart) / FlipTime;
    Shown := FlipText(FFlipFrom, Shown, Progress);
    // the dot of the one before stays for its half
    if Progress < 0.5 then
      WithDot := FTurn = 1;
  end;
  if WithDot and (FDot <> DotNone) then
    DrawDot;
  C.Brush.Style := bsClear;
  C.TextOut(X + D + Gap, Y, Shown);
end;

end.
